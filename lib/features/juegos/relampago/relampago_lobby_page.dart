import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_partida_page.dart';
import 'package:provider/provider.dart';

class RelampagoLobbyPage extends StatefulWidget {
  const RelampagoLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<RelampagoLobbyPage> createState() => _RelampagoLobbyPageState();
}

class _RelampagoLobbyPageState extends State<RelampagoLobbyPage> {
  final _reverb = ReverbService();
  Timer? _pulso;
  SalaRelampago? _sala;
  String? _error;
  bool _cargando = true;
  bool _abriendo = false;
  bool _saliendo = false;
  List<CatalogoItem> _idiomas = [];
  List<CatalogoItem> _paises = [];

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
      final catalogos = await Future.wait([
        api.idiomas(),
        api.paises(),
        api.salaRelampago(widget.salaId),
      ]);
      var sala = catalogos[2] as SalaRelampago;
      if (!sala.estoyDentro && sala.esperando) {
        sala = await api.unirseSalaRelampago(widget.salaId);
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
        _idiomas = catalogos[0] as List<CatalogoItem>;
        _paises = catalogos[1] as List<CatalogoItem>;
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
      final sala = await context.read<SessionController>().api.salaRelampago(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      if (sala.terminada) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerró.')));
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
      canal: 'private-relampago.${widget.salaId}',
      eventos: {
        'relampago.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaRelampago.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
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

  void _talVezJugar(SalaRelampago sala) {
    if (!sala.enJuego || !sala.estoyDentro || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    _reverb.cerrar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => RelampagoPartidaPage(sala: sala),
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
      final sala = await context.read<SessionController>().api.salaRelampago(widget.salaId);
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

  Future<void> _configurar({
    required String modo,
    int? idiomaId,
    int? paisId,
  }) async {
    try {
      final sala = await context.read<SessionController>().api.configurarSalaRelampago(
            widget.salaId,
            modo: modo,
            idiomaId: idiomaId,
            paisId: paisId,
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

  Future<void> _elegirIdioma() async {
    final sala = _sala;
    if (sala == null || _idiomas.isEmpty) {
      return;
    }
    final elegido = await elegirDeLista<CatalogoItem>(
      context: context,
      titulo: 'Idioma de las preguntas',
      opciones: _idiomas,
      etiqueta: (item) => item.nombre,
      actual: sala.idioma,
      igual: (a, b) => a.id == b.id,
      conBusqueda: true,
    );
    if (elegido == null || !mounted) {
      return;
    }
    await _configurar(modo: 'idioma', idiomaId: elegido.id);
  }

  Future<void> _elegirPais() async {
    final sala = _sala;
    if (sala == null || _paises.isEmpty) {
      return;
    }
    final elegido = await elegirDeLista<CatalogoItem>(
      context: context,
      titulo: 'País de las preguntas',
      opciones: _paises,
      etiqueta: (item) => '${item.emoji ?? ''} ${item.nombre}'.trim(),
      actual: sala.pais,
      igual: (a, b) => a.id == b.id,
      conBusqueda: true,
    );
    if (elegido == null || !mounted) {
      return;
    }
    await _configurar(modo: 'pais', paisId: elegido.id);
  }

  Future<void> _invitar() async {
    final sala = _sala;
    if (sala == null || !sala.soyAnfitrion || !sala.esperando) {
      return;
    }
    await invitarAmigosASala(
      context: context,
      juego: 'relampago',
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
      final actual = await context.read<SessionController>().api.iniciarSalaRelampago(
            widget.salaId,
            modo: sala.modo,
            idiomaId: sala.idioma?.id,
            paisId: sala.pais?.id,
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
      await context.read<SessionController>().api.salirSalaRelampago(widget.salaId);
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
        title: Text(_sala?.nombre ?? 'Sala relámpago'),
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
    final perfil = context.read<SessionController>().usuario;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.lg,
      ),
      children: [
        Cristal(
          child: Column(
            children: [
              Text(
                sala.nombre,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: Espacio.xs),
              Text(
                'Sala #${sala.id} · ${sala.jugadores} jugadores',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
              ),
              if (sala.esperando) ...[
                const SizedBox(height: Espacio.sm),
                Text(
                  'Esperando a más jugadores...',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Espacio.base),
        Text('Modo de preguntas', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Espacio.sm),
        Text(
          sala.soyAnfitrion
              ? 'Elige antes de iniciar: generales, de un idioma o del país del perfil.'
              : 'El anfitrión elige el tipo de preguntas.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
        ),
        const SizedBox(height: Espacio.sm),
        Wrap(
          spacing: Espacio.sm,
          runSpacing: Espacio.sm,
          children: [
            ChoiceChip(
              label: const Text('General'),
              selected: sala.modo == 'general',
              onSelected: sala.soyAnfitrion && sala.esperando
                  ? (_) => _configurar(modo: 'general')
                  : null,
            ),
            ChoiceChip(
              label: const Text('Idioma'),
              selected: sala.modo == 'idioma',
              onSelected: sala.soyAnfitrion && sala.esperando
                  ? (_) => _configurar(
                        modo: 'idioma',
                        idiomaId: sala.idioma?.id ??
                            perfil?.idiomas.where((item) => item.esPrincipal).firstOrNull?.id ??
                            perfil?.idiomas.firstOrNull?.id,
                      )
                  : null,
            ),
            ChoiceChip(
              label: const Text('País'),
              selected: sala.modo == 'pais',
              onSelected: sala.soyAnfitrion && sala.esperando
                  ? (_) => _configurar(
                        modo: 'pais',
                        paisId: sala.pais?.id ?? perfil?.perfil.pais?.id,
                      )
                  : null,
            ),
          ],
        ),
        if (sala.modo == 'idioma') ...[
          const SizedBox(height: Espacio.sm),
          OutlinedButton.icon(
            onPressed: sala.soyAnfitrion && sala.esperando ? _elegirIdioma : null,
            icon: const Icon(Icons.language),
            label: Text(sala.idioma?.nombre ?? 'Elegir idioma'),
          ),
        ],
        if (sala.modo == 'pais') ...[
          const SizedBox(height: Espacio.sm),
          OutlinedButton.icon(
            onPressed: sala.soyAnfitrion && sala.esperando ? _elegirPais : null,
            icon: const Icon(Icons.public),
            label: Text(
              sala.pais == null
                  ? 'Elegir país'
                  : '${sala.pais!.emoji ?? ''} ${sala.pais!.nombre}'.trim(),
            ),
          ),
        ],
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
            FilledButton.icon(
              onPressed: _invitar,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Invitar amigos'),
            ),
            const SizedBox(height: Espacio.sm),
            puedeIniciar
                ? FilledButton(
                    onPressed: _iniciar,
                    child: const Text('Iniciar partida'),
                  )
                : OutlinedButton(
                    onPressed: null,
                    child: const Text('Iniciar partida'),
                  ),
            const SizedBox(height: Espacio.sm),
            Text(
              puedeIniciar
                  ? 'Se jugarán 10 preguntas. El primero que acierte se lleva el punto.'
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
