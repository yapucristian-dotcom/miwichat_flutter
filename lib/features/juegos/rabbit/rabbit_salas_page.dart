import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/juegos/boton_crear_sala.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_models.dart';
import 'package:provider/provider.dart';

class RabbitSalasPage extends StatefulWidget {
  const RabbitSalasPage({super.key});

  @override
  State<RabbitSalasPage> createState() => _RabbitSalasPageState();
}

class _RabbitSalasPageState extends State<RabbitSalasPage> {
  final _reverb = ReverbService();
  bool _cargando = true;
  String? _error;
  List<SalaRabbit> _salas = [];

  @override
  void initState() {
    super.initState();
    _cargar();
    _escuchar();
  }

  @override
  void dispose() {
    _reverb.cerrar();
    super.dispose();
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
      canal: 'private-rabbit.salas',
      eventos: {
        'rabbit.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaRabbit.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          setState(() {
            _salas = [
              ..._salas.where((item) => item.id != sala.id),
              if (sala.esperando || (sala.enJuego && sala.estoyDentro)) sala,
            ]..sort((a, b) => b.id.compareTo(a.id));
          });
        },
      },
    );
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final salas = await context.read<SessionController>().api.salasRabbit();
      if (!mounted) {
        return;
      }
      setState(() {
        _salas = salas;
        _cargando = false;
      });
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

  Future<void> _crear() async {
    final nombre = await pedirNombreSala(
      context,
      hint: 'Sala Rabbit Panic',
    );
    if (nombre == null || !mounted) {
      return;
    }
    try {
      final sala = await context.read<SessionController>().api.crearSalaRabbit(nombre);
      if (!mounted) {
        return;
      }
      context.push('/juegos/rabbit/${sala.id}');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _entrar(SalaRabbit sala) async {
    if (sala.enJuego && !sala.estoyDentro) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'La partida ya empezó. Solo pueden entrar quienes ya están jugando.',
            ),
          ),
        );
      }
      return;
    }
    try {
      final api = context.read<SessionController>().api;
      final actual = sala.estoyDentro ? sala : await api.unirseSalaRabbit(sala.id);
      if (!mounted) {
        return;
      }
      context.push('/juegos/rabbit/${actual.id}');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Rabbit Panic')),
      bottomNavigationBar: BotonCrearSala(onPressed: _crear),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) {
      return const EstadoCarga(mensaje: 'Buscando salas...');
    }
    if (_error != null) {
      return EstadoError(mensaje: _error!, onReintentar: _cargar);
    }

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          Espacio.base,
          Espacio.sm,
          Espacio.base,
          Espacio.base,
        ),
        children: [
          Text(
            'Hasta 4 conejitos. El anfitrión elige cooperativo o competitivo. Traza y revela el picnic antes de que se acabe el tiempo.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
          ),
          const SizedBox(height: Espacio.md),
          OutlinedButton.icon(
            onPressed: () => context.push('/juegos/rabbit/local'),
            icon: const Icon(Icons.smartphone),
            label: const Text('Jugar en este celular (1 a 4)'),
          ),
          const SizedBox(height: Espacio.lg),
          Text('Salas abiertas', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Espacio.md),
          if (_salas.isEmpty) const SalasVacias(),
          for (final sala in _salas) ...[
            TarjetaSalaJuego(
              nombre: sala.nombre,
              detalle: sala.enJuego
                  ? 'En partida · ${sala.jugadores}/4 · ${sala.etiquetaModo}'
                  : 'Esperando · ${sala.jugadores}/4 · ${sala.etiquetaModo}',
              accion: sala.enJuego ? 'Reanudar' : 'Entrar',
              icono: sala.enJuego ? Icons.cruelty_free_rounded : Icons.meeting_room,
              onTap: () => _entrar(sala),
            ),
            const SizedBox(height: Espacio.md),
          ],
        ],
      ),
    );
  }
}
