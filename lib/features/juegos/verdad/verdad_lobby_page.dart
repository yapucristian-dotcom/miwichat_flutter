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
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_models.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_partida_page.dart';
import 'package:provider/provider.dart';

class VerdadLobbyPage extends StatefulWidget {
  const VerdadLobbyPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<VerdadLobbyPage> createState() => _VerdadLobbyPageState();
}

class _VerdadLobbyPageState extends State<VerdadLobbyPage> {
  static const _opciones = [
    ('personales', 'Personales'),
    ('intimas', 'Íntimas'),
    ('trabajo', 'Trabajo'),
    ('divertidas', 'Divertidas'),
    ('eroticas', 'Eróticas +18'),
  ];

  final _reverb = ReverbService();
  Timer? _pulso;
  PartidaVerdad? _partida;
  bool _cargando = true;
  bool _abriendo = false;
  bool _saliendo = false;
  bool _guardando = false;
  String? _error;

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

  Future<void> _cargar({bool unirse = true}) async {
    try {
      final api = context.read<SessionController>().api;
      var sala = await api.salaVerdad(widget.salaId);
      if (unirse && !sala.estoyDentro && sala.esperando) {
        sala = await api.unirseSalaVerdad(widget.salaId);
      }
      final partida = await api.partidaVerdad(widget.salaId);
      if (!mounted || _saliendo) return;
      setState(() {
        _partida = partida;
        _cargando = false;
        _error = null;
      });
      await _escuchar();
      await _refrescar();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _refrescar() async {
    if (_saliendo || _abriendo) return;
    try {
      final partida = await context.read<SessionController>().api.partidaVerdad(widget.salaId);
      if (!mounted || _saliendo || _abriendo) return;
      setState(() => _partida = partida);
      _talVezJugar(partida);
    } on ApiException {
      // El siguiente aviso de la sala vuelve a pedir el estado.
    }
  }

  Future<void> _escuchar() async {
    final sesion = context.read<SessionController>();
    final token = sesion.token;
    if (token == null) return;
    await _reverb.escucharPrivado(
      token: token,
      tokenActual: () async => sesion.token ?? token,
      canal: 'private-verdad.${widget.salaId}',
      eventos: {
        'verdad.sala': (data) {
          final crudo = data['sala'];
          if (crudo is Map && mounted) {
            final sala = SalaVerdad.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
            if (sala.terminada && !_saliendo) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La sala se cerró.')));
              context.pop();
              return;
            }
          }
          _refrescar();
        },
        'verdad.estado': (data) {
          if (!mounted || _saliendo) return;
          final partida = PartidaVerdad.fromJson(asMap(data), yoId: sesion.usuario?.id);
          if (partida.sala.id == 0) {
            _refrescar();
            return;
          }
          setState(() => _partida = partida);
          _talVezJugar(partida);
        },
      },
    );
  }

  void _talVezJugar(PartidaVerdad partida) => _talVezJugarSala(partida.sala);

  void _talVezJugarSala(SalaVerdad sala) {
    if (!sala.enJuego || !sala.estoyDentro || _abriendo || !mounted) return;
    _abriendo = true;
    _reverb.cerrar();
    Navigator.of(context)
        .push<String>(MaterialPageRoute<String>(builder: (_) => VerdadPartidaPage(salaId: widget.salaId)))
        .then((resultado) async {
      _abriendo = false;
      if (!mounted) return;
      if (resultado == 'salio') {
        context.pop();
        return;
      }
      await _cargar(unirse: false);
    });
  }

  Future<void> _guardar(List<String> categorias, int rondas) async {
    if (_guardando) return;
    _guardando = true;
    try {
      final partida = await context.read<SessionController>().api.categoriasVerdad(widget.salaId, categorias, rondas);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      _guardando = false;
    }
  }

  Future<void> _consentir() async {
    try {
      final partida = await context.read<SessionController>().api.consentimientoVerdad(widget.salaId);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _iniciar() async {
    try {
      await context.read<SessionController>().api.iniciarVerdad(widget.salaId);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _salir() async {
    if (_saliendo) return;
    _saliendo = true;
    try {
      await context.read<SessionController>().api.salirSalaVerdad(widget.salaId);
    } on ApiException {
      // La pantalla se cierra aunque el servidor ya haya sacado a la persona.
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final yo = context.read<SessionController>().usuario?.id;
    final partida = _partida;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _saliendo) return;
        _salir();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(partida?.sala.nombre ?? 'Verdad o reto'),
          actions: [TextButton(onPressed: _salir, child: const Text('Salir'))],
        ),
        body: _cuerpo(partida, yo),
      ),
    );
  }

  Widget _cuerpo(PartidaVerdad? partida, int? yo) {
    if (_cargando && partida == null) return const EstadoCarga(mensaje: 'Entrando a la sala...');
    if (partida == null) {
      return EstadoVacio(titulo: 'No se pudo abrir la sala', detalle: _error, accion: () => context.pop(), textoAccion: 'Volver');
    }
    final sala = partida.sala;
    final puedeIniciar = sala.soyAnfitrion && sala.esperando && sala.jugadores >= 2;
    final consintio = yo != null && partida.consentidos.contains(yo);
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${sala.jugadores}/8 jugadores',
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
        Text('Categorías', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Espacio.sm),
        Wrap(
          spacing: Espacio.sm,
          runSpacing: Espacio.sm,
          children: [
            for (final opcion in _opciones)
              FilterChip(
                label: Text(opcion.$2),
                selected: partida.categorias.contains(opcion.$1),
                onSelected: !sala.soyAnfitrion || !sala.esperando
                    ? null
                    : (marca) {
                        final siguientes = [...partida.categorias];
                        if (marca) {
                          siguientes.add(opcion.$1);
                        } else {
                          siguientes.remove(opcion.$1);
                        }
                        _guardar(siguientes, partida.rondas);
                      },
              ),
          ],
        ),
        if (partida.categorias.contains('eroticas')) ...[
          const SizedBox(height: Espacio.sm),
          Text(
            'Eróticas es solo para mayores de 18 años, con la fecha de nacimiento en el perfil y con aceptación de cada persona. Las cartas son de conversación: se puede rechazar un reto y reportarlo.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
          ),
          const SizedBox(height: Espacio.sm),
          if (!consintio)
            OutlinedButton(onPressed: sala.esperando ? _consentir : null, child: const Text('Acepto la categoría +18')),
        ],
        const SizedBox(height: Espacio.base),
        Text('Vueltas', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Espacio.sm),
        Wrap(
          spacing: Espacio.sm,
          children: [
            for (var n = 1; n <= 3; n++)
              ChoiceChip(
                label: Text('$n'),
                selected: partida.rondas == n,
                onSelected: sala.soyAnfitrion && sala.esperando ? (_) => _guardar(partida.categorias, n) : null,
              ),
          ],
        ),
        const SizedBox(height: Espacio.md),
        if (sala.soyAnfitrion)
          FilledButton(onPressed: puedeIniciar ? _iniciar : null, child: const Text('Iniciar partida'))
        else
          Text(
            'Espera a que quien creó la sala inicie la partida.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
          ),
      ],
    );
  }
}
