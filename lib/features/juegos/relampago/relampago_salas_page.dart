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
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';
import 'package:provider/provider.dart';

class RelampagoSalasPage extends StatefulWidget {
  const RelampagoSalasPage({super.key});

  @override
  State<RelampagoSalasPage> createState() => _RelampagoSalasPageState();
}

class _RelampagoSalasPageState extends State<RelampagoSalasPage> {
  final _reverb = ReverbService();
  bool _cargando = true;
  String? _error;
  List<SalaRelampago> _salas = [];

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
      canal: 'private-relampago.salas',
      eventos: {
        'relampago.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaRelampago.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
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
      final salas = await context.read<SessionController>().api.salasRelampago();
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
      hint: 'Sala relámpago',
    );
    if (nombre == null || !mounted) {
      return;
    }
    try {
      final sala = await context.read<SessionController>().api.crearSalaRelampago(nombre);
      if (!mounted) {
        return;
      }
      context.push('/juegos/relampago/${sala.id}');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _entrar(SalaRelampago sala) async {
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
      final actual = sala.estoyDentro ? sala : await api.unirseSalaRelampago(sala.id);
      if (!mounted) {
        return;
      }
      context.push('/juegos/relampago/${actual.id}');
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
      appBar: AppBar(title: const Text('Preguntas relámpago')),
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
            'Hasta 8 personas, todas contra todas. El anfitrión elige si las preguntas son generales, de un idioma o de un país. El primero que acierta se lleva el punto.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
          ),
          const SizedBox(height: Espacio.lg),
          Text('Salas abiertas', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Espacio.md),
          if (_salas.isEmpty) const SalasVacias(),
          for (final sala in _salas) ...[
            _TarjetaSala(sala: sala, onTap: () => _entrar(sala)),
            const SizedBox(height: Espacio.md),
          ],
        ],
      ),
    );
  }
}

class _TarjetaSala extends StatelessWidget {
  const _TarjetaSala({required this.sala, required this.onTap});

  final SalaRelampago sala;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TarjetaSalaJuego(
      nombre: sala.nombre,
      detalle: sala.enJuego
          ? 'En partida · ${sala.jugadores}/8 · ${sala.etiquetaModo}'
          : 'Esperando · ${sala.jugadores}/8 · ${sala.etiquetaModo}',
      accion: sala.enJuego ? 'Reanudar' : 'Entrar',
      icono: sala.enJuego ? Icons.quiz : Icons.meeting_room,
      onTap: onTap,
    );
  }
}
