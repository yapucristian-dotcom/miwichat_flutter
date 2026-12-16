import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_partida_page.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
import 'package:provider/provider.dart';

class DibujoLobbyPage extends StatefulWidget {
  const DibujoLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<DibujoLobbyPage> createState() => _DibujoLobbyPageState();
}

class _DibujoLobbyPageState extends State<DibujoLobbyPage> {
  static const _opcionesRondas = [3, 5, 6, 8, 10, 12];

  final _reverb = ReverbService();
  Timer? _pulso;
  SalaDibujo? _sala;
  String? _error;
  bool _cargando = true;
  bool _saliendo = false;
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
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
      var sala = await api.salaDibujo(widget.salaId);
      if (!sala.estoyDentro && sala.esperando) {
        sala = await api.unirseSalaDibujo(widget.salaId);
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
      if (sala.enJuego && !sala.estoyDentro) {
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
      final sala = await context.read<SessionController>().api.salaDibujo(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      if (sala.terminada) {
        if (!_saliendo) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerró.')));
          context.pop();
        }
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
      canal: 'private-dibujo.${widget.salaId}',
      eventos: {
        'dibujo.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaDibujo.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          setState(() => _sala = sala);
          if (sala.terminada) {
            if (_saliendo) {
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('La sala se cerró.')),
            );
            context.pop();
            return;
          }
          _talVezJugar(sala);
        },
      },
    );
  }

  void _talVezJugar(SalaDibujo sala) {
    if (!sala.enJuego || !sala.estoyDentro || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    _reverb.cerrar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => DibujoPartidaPage(sala: sala),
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
      final sala = await context.read<SessionController>().api.salaDibujo(widget.salaId);
      if (!mounted) {
        return;
      }
      if (sala.terminada) {
        if (_saliendo) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La sala se cerró.')),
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

  Future<void> _configurar(int rondas) async {
    try {
      final sala = await context.read<SessionController>().api.configurarSalaDibujo(
            widget.salaId,
            rondas: rondas,
          );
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
      juego: 'dibujo',
      salaId: sala.id,
      yaDentro: {for (final p in sala.participantes) p.usuarioId},
    );
  }

  Future<void> _iniciar() async {
    final sala = _sala;
    if (sala == null) {
      return;
    }
    try {
      final actual = await context.read<SessionController>().api.iniciarSalaDibujo(
            widget.salaId,
            rondas: sala.rondas,
          );
      if (mounted) {
        setState(() => _sala = actual);
        _talVezJugar(actual);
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
      await context.read<SessionController>().api.salirSalaDibujo(widget.salaId);
    } on ApiException {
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
        title: Text(_sala?.nombre ?? 'Sala de dibujo'),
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
    final puedeIniciar = sala.soyAnfitrion && sala.esperando && sala.jugadores >= 2;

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
            '${sala.jugadores}/8 jugadores  ·  ${sala.esperando ? 'Esperando' : sala.estado}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: Espacio.base),
        Text('Rondas', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Espacio.sm),
        Text(
          sala.soyAnfitrion
              ? 'Elige cuántas rondas se jugarán antes de iniciar.'
              : 'El anfitrión elige cuántas rondas se juegan.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
        ),
        const SizedBox(height: Espacio.sm),
        Wrap(
          spacing: Espacio.sm,
          runSpacing: Espacio.sm,
          children: [
            for (final n in _opcionesRondas)
              ChoiceChip(
                label: Text('$n'),
                selected: sala.rondas == n,
                onSelected: sala.soyAnfitrion && sala.esperando
                    ? (_) => _configurar(n)
                    : null,
              ),
          ],
        ),
        const SizedBox(height: Espacio.lg),
        Cristal(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Jugadores (${sala.participantes.length}/8)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: Espacio.sm),
              for (final miembro in sala.participantes)
                FilaJugadorSala(
                  nombre: miembro.nombreUsuario,
                  fotoUrl: miembro.fotoPerfilUrl,
                  insignia: miembro.insignia,
                  esAnfitrion: miembro.esAnfitrion,
                ),
            ],
          ),
        ),
        const SizedBox(height: Espacio.lg),
        if (sala.esperando) ...[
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
              puedeIniciar
                  ? 'Uno dibuja y el resto adivina. El primero que acierta cierra la ronda.'
                  : 'Falta al menos otra persona para iniciar.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
            ),
          ] else
            Text(
              'Espera a que quien creó la sala inicie la partida.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
            ),
        ],
      ],
    );
  }
}
