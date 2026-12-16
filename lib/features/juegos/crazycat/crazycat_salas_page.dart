import 'package:crazy_game/app.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/juegos/boton_crear_sala.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_models.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
import 'package:provider/provider.dart';

class CrazycatSalasPage extends StatefulWidget {
  const CrazycatSalasPage({super.key});

  @override
  State<CrazycatSalasPage> createState() => _CrazycatSalasPageState();
}

class _CrazycatSalasPageState extends State<CrazycatSalasPage> {
  final _reverb = ReverbService();
  bool _cargando = true;
  String? _error;
  List<SalaCrazycat> _salas = [];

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
      canal: 'private-crazycat.salas',
      eventos: {
        'crazycat.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaCrazycat.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          setState(() {
            _salas = [
              ..._salas.where((item) => item.id != sala.id),
              if (sala.esperando || (sala.enJuego && sala.miSlot != null)) sala,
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
      final salas = await context.read<SessionController>().api.salasCrazycat();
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
      hint: 'Sala de gatos',
    );
    if (nombre == null || !mounted) {
      return;
    }
    try {
      final sala = await context.read<SessionController>().api.crearSalaCrazycat(nombre);
      if (!mounted) {
        return;
      }
      context.push('/juegos/crazycat/${sala.id}');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _entrar(SalaCrazycat sala) async {
    if (sala.enJuego && sala.miSlot == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'La partida ya empezo. Solo pueden entrar quienes ya estan jugando.',
            ),
          ),
        );
      }
      return;
    }
    try {
      final api = context.read<SessionController>().api;
      final actual = sala.miSlot != null ? sala : await api.unirseSalaCrazycat(sala.id);
      if (!mounted) {
        return;
      }
      context.push('/juegos/crazycat/${actual.id}');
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
      appBar: AppBar(title: const Text('CRAZYCAT')),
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
            'Hasta 8 jugadores, 4 vs 4. Crea una sala o entra a una que este esperando. Si una partida ya empezo, solo entran quienes ya estan dentro.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
          ),
          const SizedBox(height: Espacio.md),
          OutlinedButton.icon(
            onPressed: () => context.push('/juegos/crazycat/local'),
            icon: const Icon(Icons.smartphone),
            label: const Text('Jugar en este celular (2 jugadores)'),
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

  final SalaCrazycat sala;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final azules = sala.delEquipo(0).length;
    final rosas = sala.delEquipo(1).length;
    return TarjetaSalaJuego(
      nombre: sala.nombre,
      detalle: sala.enJuego
          ? 'En partida · ${sala.jugadores}/8'
          : 'Esperando · ${sala.jugadores}/8  ·  azul $azules  rosa $rosas',
      accion: sala.enJuego ? 'Reanudar' : 'Entrar',
      icono: sala.enJuego ? Icons.sports_esports : Icons.meeting_room,
      onTap: onTap,
    );
  }
}

class CrazycatLocalPage extends StatelessWidget {
  const CrazycatLocalPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const CrazyCatShell();
  }
}
