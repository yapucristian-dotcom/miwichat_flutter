import 'dart:async';

import 'package:crazy_game/game/audio/bgm_controller.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_models.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_partida_page.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
import 'package:provider/provider.dart';

class CrazycatLobbyPage extends StatefulWidget {
  const CrazycatLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<CrazycatLobbyPage> createState() => _CrazycatLobbyPageState();
}

class _CrazycatLobbyPageState extends State<CrazycatLobbyPage> {
  final _reverb = ReverbService();
  Timer? _pulso;
  SalaCrazycat? _sala;
  String? _error;
  bool _cargando = true;
  bool _saliendo = false;
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    BgmController.warmUp();
    _cargar();
    _pulso = Timer.periodic(const Duration(seconds: 2), (_) => _refrescarJugadores());
  }

  @override
  void dispose() {
    _pulso?.cancel();
    _reverb.cerrar();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final api = context.read<SessionController>().api;
      var sala = await api.salaCrazycat(widget.salaId);
      if (sala.miSlot == null && sala.esperando) {
        sala = await api.unirseSalaCrazycat(widget.salaId);
      }
      if (!mounted) {
        return;
      }
      if (sala.terminada) {
        setState(() {
          _error = 'Esta sala ya no existe.';
          _cargando = false;
        });
        return;
      }
      if (sala.enJuego && sala.miSlot == null) {
        setState(() {
          _error = 'La partida ya empezó. Ya no puedes entrar.';
          _cargando = false;
        });
        return;
      }
      setState(() {
        _sala = sala;
        _error = null;
        _cargando = false;
      });
      await _escuchar();
      await _refrescarJugadores();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _refrescarJugadores() async {
    if (_saliendo || _abriendo) return;
    try {
      final sala = await context.read<SessionController>().api.salaCrazycat(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      if (sala.terminada) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerro.')));
        context.pop();
        return;
      }
      setState(() => _sala = sala);
      _talVezJugar(sala);
    } on ApiException {
      // El aviso de la sala vuelve a pedir la lista.
    }
  }

  Future<void> _escuchar() async {
    final sesion = context.read<SessionController>();
    final token = sesion.token;
    if (token == null) {
      return;
    }
    await _reverb.escucharPrivado(
      token: token,
      tokenActual: () async => sesion.token ?? token,
      canal: 'private-crazycat.${widget.salaId}',
      eventos: {
        'crazycat.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaCrazycat.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          setState(() => _sala = sala);
          if (sala.terminada) {
            if (_saliendo) {
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('La sala se cerro.')),
            );
            context.pop();
            return;
          }
          _talVezJugar(sala);
        },
      },
    );
  }

  void _talVezJugar(SalaCrazycat sala) {
    if (!sala.enJuego || sala.miSlot == null || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    // El lobby y la partida usan el mismo canal. Si el socket del lobby
    // sigue abierto, el invitado parsea 20 snapshots por segundo dos veces
    // y la segunda ronda se siente lenta.
    _reverb.cerrar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => CrazycatPartidaPage(sala: sala),
          ),
        )
        .then((_) async {
          _abriendo = false;
          if (!mounted) {
            return;
          }
          final actual = _sala;
          if (actual != null && actual.enJuego) {
            setState(() {
              _sala = actual.copiar(estado: 'esperando');
              _error = null;
            });
          }
          await _escuchar();
          if (!mounted) {
            return;
          }
          await _recargarTrasPartida();
        });
  }

  Future<void> _recargarTrasPartida() async {
    try {
      final sala = await context.read<SessionController>().api.salaCrazycat(widget.salaId);
      if (!mounted) {
        return;
      }
      if (sala.terminada) {
        if (_saliendo) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La sala se cerro.')),
        );
        context.pop();
        return;
      }
      setState(() {
        _sala = sala;
        _error = null;
        _cargando = false;
      });
      _talVezJugar(sala);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      // Un 429 al recargar no puede tapar la sala: el jugador acaba de
      // terminar una partida y tiene que poder iniciar la siguiente.
      if (_sala != null) {
        if (!error.limiteExcedido) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.detalle)),
          );
        }
        return;
      }
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _equipo(int equipo) async {
    try {
      final sala = await context
          .read<SessionController>()
          .api
          .equipoSalaCrazycat(widget.salaId, equipo);
      if (mounted) {
        setState(() => _sala = sala);
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _invitar() async {
    final sala = _sala;
    if (sala == null || !sala.soyAnfitrion || !sala.esperando) {
      return;
    }
    await invitarAmigosASala(
      context: context,
      juego: 'crazycat',
      salaId: sala.id,
      yaDentro: {for (final p in sala.participantes) p.usuarioId},
    );
  }

  Future<void> _iniciar() async {
    try {
      final sala = await context.read<SessionController>().api.iniciarSalaCrazycat(widget.salaId);
      if (mounted) {
        setState(() => _sala = sala);
        _talVezJugar(sala);
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _salir() async {
    if (_saliendo) {
      return;
    }
    _saliendo = true;
    try {
      await context.read<SessionController>().api.salirSalaCrazycat(widget.salaId);
    } on ApiException {
      // Si ya cerro, igual volvemos.
    }
    if (mounted) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _saliendo) {
          return;
        }
        _salir();
      },
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(_sala?.nombre ?? 'Sala CRAZYCAT'),
        actions: [
          if (_sala != null && _sala!.soyAnfitrion && _sala!.esperando)
            IconButton(
              tooltip: 'Invitar amigos',
              onPressed: _invitar,
              icon: const Icon(Icons.person_add_alt_1_outlined),
            ),
          TextButton(onPressed: _salir, child: const Text('Salir')),
        ],
      ),
      body: _cuerpo(),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando && _sala == null) {
      return const EstadoCarga(mensaje: 'Entrando a la sala...');
    }
    if (_sala == null) {
      return EstadoVacio(
        titulo: 'No se pudo abrir la sala',
        detalle: _error,
        accion: () => context.pop(),
        textoAccion: 'Volver',
      );
    }

    final sala = _sala!;
    final azules = sala.delEquipo(0);
    final rosas = sala.delEquipo(1);
    final puedeIniciar =
        sala.soyAnfitrion && sala.esperando && sala.jugadores >= 2 && sala.hayAmbosEquipos;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.lg,
      ),
      children: [
        Cristal(
          child: Text(
            '${sala.jugadores}/8 jugadores  ·  ${sala.esperando ? 'Esperando rivales' : sala.estado}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: Espacio.base),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _ColumnaEquipo(titulo: 'Azul', color: const Color(0xFF3D7EEA), miembros: azules)),
            const SizedBox(width: Espacio.md),
            Expanded(child: _ColumnaEquipo(titulo: 'Rosa', color: const Color(0xFFE85A9A), miembros: rosas)),
          ],
        ),
        const SizedBox(height: Espacio.lg),
        if (sala.esperando) ...[
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: sala.miEquipo == 0 ? null : () => _equipo(0),
                  child: const Text('Unirme al azul', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: Espacio.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: sala.miEquipo == 1 ? null : () => _equipo(1),
                  child: const Text('Unirme al rosa', textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espacio.md),
          if (sala.soyAnfitrion) ...[
            OutlinedButton.icon(
              onPressed: _invitar,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Invitar amigos'),
            ),
            const SizedBox(height: Espacio.sm),
            FilledButton(
              onPressed: puedeIniciar ? _iniciar : null,
              child: const Text('Iniciar partida'),
            ),
            const SizedBox(height: Espacio.sm),
            Text(
              _avisoInicio(sala: sala, puedeIniciar: puedeIniciar),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
            ),
          ] else
            Text(
              'Espera a que quien creo la sala inicie la partida.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
            ),
        ],
      ],
    );
  }

  String _avisoInicio({
    required SalaCrazycat sala,
    required bool puedeIniciar,
  }) {
    if (puedeIniciar) {
      return 'Eres el anfitrion. Con rivales en azul y rosa puedes empezar.';
    }
    if (sala.jugadores < 2) {
      return 'Falta al menos otro jugador para iniciar.';
    }
    return 'Tiene que haber al menos un jugador en azul y uno en rosa.';
  }
}

class _ColumnaEquipo extends StatelessWidget {
  const _ColumnaEquipo({
    required this.titulo,
    required this.color,
    required this.miembros,
  });

  final String titulo;
  final Color color;
  final List<ParticipanteCrazycat> miembros;

  @override
  Widget build(BuildContext context) {
    return Cristal(
      padding: const EdgeInsets.all(Espacio.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$titulo (${miembros.length}/4)',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color),
          ),
          const SizedBox(height: Espacio.sm),
          if (miembros.isEmpty)
            Text(
              'Vacio',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
            ),
          for (final miembro in miembros)
            FilaJugadorSala(
              nombre: miembro.nombreUsuario,
              fotoUrl: miembro.fotoPerfilUrl,
              insignia: miembro.insignia,
              esAnfitrion: miembro.esAnfitrion,
            ),
        ],
      ),
    );
  }
}
