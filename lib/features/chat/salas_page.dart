import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:provider/provider.dart';

class SalasPage extends StatefulWidget {
  const SalasPage({super.key});

  @override
  State<SalasPage> createState() => _SalasPageState();
}

class _SalasPageState extends State<SalasPage> {
  bool _cargando = true;
  String? _error;
  List<Sala> _salas = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final salas = await context.read<SessionController>().api.salas();
      if (!mounted) {
        return;
      }
      setState(() {
        _salas = salas;
        _cargando = false;
      });
    } on ApiException catch (error) {
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _entrar(Sala sala) async {
    try {
      var actual = sala;
      if (!sala.soyMiembro || sala.conversacionId == null) {
        actual = await context.read<SessionController>().api.unirseSala(sala.id);
      }
      final chatId = actual.conversacionId;
      if (!mounted) {
        return;
      }
      if (chatId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir la sala.')),
        );
        return;
      }
      context.push('/chat/$chatId');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Salas')),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) {
      return const EstadoCarga();
    }
    if (_error != null) {
      return EstadoError(mensaje: _error!, onReintentar: _cargar);
    }
    if (_salas.isEmpty) {
      return EstadoVacio(
        titulo: 'No hay salas todavía',
        detalle: 'Cuando alguien cree una sala pública, aparecerá aquí.',
        accion: _cargar,
        textoAccion: 'Actualizar',
      );
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        itemCount: _salas.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final sala = _salas[index];
          return Cristal(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Aero.naranjaSuave,
                child: Icon(Icons.forum_outlined, color: Aero.tinta),
              ),
              title: Text(sala.nombre),
              subtitle: Text(
                [
                  if (sala.pais != null) sala.pais!.nombre,
                  if (sala.interes != null) sala.interes!.nombre,
                  '${sala.miembros} miembros',
                ].join(' · '),
              ),
              trailing: Text(
                sala.soyMiembro ? 'Entrar' : 'Unirse',
                style: const TextStyle(
                  color: Aero.acento,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onTap: () => _entrar(sala),
            ),
          );
        },
      ),
    );
  }
}
