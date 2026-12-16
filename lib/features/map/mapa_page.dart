import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:provider/provider.dart';

class MapaPage extends StatefulWidget {
  const MapaPage({super.key});

  @override
  State<MapaPage> createState() => _MapaPageState();
}

class _MapaPageState extends State<MapaPage> {
  bool _cargando = true;
  String? _error;
  List<PaisMapa> _paises = [];
  PaisMapa? _pais;
  List<Usuario> _usuarios = [];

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
      final paises = await context.read<SessionController>().api.mapaPaises();
      if (!mounted) {
        return;
      }
      setState(() {
        _paises = paises;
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

  Future<void> _abrirPais(PaisMapa pais) async {
    setState(() {
      _pais = pais;
      _cargando = true;
      _error = null;
    });
    try {
      final usuarios = await context.read<SessionController>().api.mapaPais(
        pais.id,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _usuarios = usuarios;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_pais == null ? 'Mapa mundial' : _pais!.nombre),
        leading: _pais == null
            ? null
            : IconButton(
                tooltip: 'Volver a países',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => setState(() {
                  _pais = null;
                  _usuarios = [];
                }),
              ),
      ),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) {
      return const EstadoCarga();
    }
    if (_error != null) {
      return EstadoError(
        mensaje: _error!,
        onReintentar: _pais == null ? _cargar : () => _abrirPais(_pais!),
      );
    }
    if (_pais == null) {
      if (_paises.isEmpty) {
        return const EstadoVacio(
          titulo: 'Sin datos en el mapa',
          detalle: 'Cuando haya perfiles visibles, aparecerán por país.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(Espacio.md),
        itemCount: _paises.length,
        separatorBuilder: (context, index) =>
            const SizedBox(height: Espacio.sm),
        itemBuilder: (context, index) {
          final pais = _paises[index];
          return Cristal(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Text(
                pais.emoji ?? '',
                style: const TextStyle(fontSize: 24),
              ),
              title: Text(pais.nombre),
              subtitle: Text(
                '${pais.total} personas · ${pais.enLinea} en línea',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _abrirPais(pais),
            ),
          );
        },
      );
    }
    if (_usuarios.isEmpty) {
      return const EstadoVacio(titulo: 'Nadie visible en este país');
    }
    return ListView.separated(
      padding: const EdgeInsets.all(Espacio.md),
      itemCount: _usuarios.length,
      separatorBuilder: (context, index) => const SizedBox(height: Espacio.sm),
      itemBuilder: (context, index) {
        final usuario = _usuarios[index];
        return Cristal(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: UserAvatar(usuario: usuario, radio: 22),
            title: Text(usuario.nombreVisible),
            subtitle: Text(
              usuario.perfil.ciudad?.nombre ??
                  usuario.perfil.pais?.nombre ??
                  '',
            ),
            onTap: () => context.push('/usuario/${usuario.id}'),
          ),
        );
      },
    );
  }
}
