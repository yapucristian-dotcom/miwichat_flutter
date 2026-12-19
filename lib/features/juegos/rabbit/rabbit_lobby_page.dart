import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/invitar_amigos_sala.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_models.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_partida_page.dart';
import 'package:provider/provider.dart';

class RabbitLobbyPage extends StatefulWidget {
  const RabbitLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<RabbitLobbyPage> createState() => _RabbitLobbyPageState();
}

class _RabbitLobbyPageState extends State<RabbitLobbyPage> {
  final _reverb = ReverbService();
  Timer? _pulso;
  SalaRabbit? _sala;
  String? _error;
  bool _cargando = true;
  bool _saliendo = false;
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
    _pulso = Timer.periodic(const Duration(seconds: 2), (_) => _refrescar());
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
      var sala = await api.salaRabbit(widget.salaId);
      if (!sala.estoyDentro && sala.esperando) {
        sala = await api.unirseSalaRabbit(widget.salaId);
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
      await _refrescar();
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

  Future<void> _refrescar() async {
    if (_saliendo || _abriendo) return;
    try {
      final sala = await context.read<SessionController>().api.salaRabbit(widget.salaId);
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
      canal: 'private-rabbit.${widget.salaId}',
      eventos: {
        'rabbit.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaRabbit.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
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

  void _talVezJugar(SalaRabbit sala) {
    if (!sala.enJuego || !sala.estoyDentro || _abriendo || !mounted) {
      return;
    }
    _abriendo = true;
    _reverb.cerrar();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => RabbitPartidaPage(sala: sala),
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
      final sala = await context.read<SessionController>().api.salaRabbit(widget.salaId);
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

  Future<void> _configurar(String modo) async {
    try {
      final sala = await context.read<SessionController>().api.configurarSalaRabbit(
            widget.salaId,
            modo: modo,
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
      juego: 'rabbit',
      salaId: sala.id,
      yaDentro: {for (final p in sala.participantes) p.usuarioId},
    );
  }

  Future<void> _iniciar() async {
    try {
      final actual = await context.read<SessionController>().api.iniciarSalaRabbit(widget.salaId);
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
      await context.read<SessionController>().api.salirSalaRabbit(widget.salaId);
    } on ApiException {
      // Si la sala ya no existe, igual volvemos al listado.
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
        body: SafeArea(child: _cuerpo()),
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
    final puedeConfigurar = sala.soyAnfitrion && sala.esperando;
    return RabbitLobbyVista(
      sala: sala,
      onSalir: _salir,
      onModo: puedeConfigurar ? _configurar : null,
      onInvitar: puedeConfigurar ? _invitar : null,
      onIniciar: puedeConfigurar ? _iniciar : null,
    );
  }
}

class RabbitLobbyVista extends StatelessWidget {
  const RabbitLobbyVista({
    super.key,
    required this.sala,
    required this.onSalir,
    this.onModo,
    this.onInvitar,
    this.onIniciar,
  });

  final SalaRabbit sala;
  final VoidCallback onSalir;
  final ValueChanged<String>? onModo;
  final VoidCallback? onInvitar;
  final VoidCallback? onIniciar;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          child: Row(
            children: [
              IconButton(
                onPressed: onSalir,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Text(
                  sala.nombre,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            children: [
              Text(
                '${sala.jugadores}/4 jugadores  ·  ${sala.esperando ? 'Esperando...' : 'En partida'}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
              ),
              const SizedBox(height: 16),
              Text('Modo', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Cooperativo'),
                    selected: !sala.competitivo,
                    onSelected: onModo == null ? null : (_) => onModo!('cooperativo'),
                  ),
                  ChoiceChip(
                    label: const Text('Competitivo'),
                    selected: sala.competitivo,
                    onSelected: onModo == null ? null : (_) => onModo!('competitivo'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Jugadores', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final miembro in sala.participantes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: UserAvatar(
                    url: miembro.fotoPerfilUrl,
                    nombre: miembro.nombreUsuario,
                    radio: 20,
                  ),
                  title: Text(miembro.nombreUsuario),
                  subtitle: Text(
                    miembro.esAnfitrion
                        ? 'Anfitrión · conejo ${miembro.slot + 1}'
                        : 'Conejo ${miembro.slot + 1}',
                  ),
                ),
              if (sala.esperando) ...[
                const SizedBox(height: 12),
                if (sala.soyAnfitrion) ...[
                  FilledButton.icon(
                    onPressed: onInvitar,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Invitar amigos'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: onIniciar,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Iniciar partida'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    sala.competitivo
                        ? 'Cada conejo revela su propio territorio. Gana quien más descubra.'
                        : 'Todos revelan el mismo picnic. Hay que llegar al 80%.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
                  ),
                ] else
                  Text(
                    'Espera a que quien creó la sala inicie la partida.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
