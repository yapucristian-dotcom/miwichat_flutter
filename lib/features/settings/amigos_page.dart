import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/notifications/notifications_inbox_controller.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:provider/provider.dart';

class AmigosPage extends StatefulWidget {
  const AmigosPage({super.key});

  @override
  State<AmigosPage> createState() => _AmigosPageState();
}

class _AmigosPageState extends State<AmigosPage> {
  bool _cargando = true;
  String? _error;
  List<Amistad> _amigos = [];
  List<Amistad> _solicitudes = [];
  NotificationsInboxController? _avisos;
  int _ultimoAvisoId = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final avisos = context.read<NotificationsInboxController>();
      _avisos = avisos;
      _ultimoAvisoId = avisos.items.isEmpty ? 0 : avisos.items.first.id;
      avisos.addListener(_onAviso);
    });
  }

  @override
  void dispose() {
    _avisos?.removeListener(_onAviso);
    super.dispose();
  }

  void _onAviso() {
    final avisos = _avisos;
    if (avisos == null || avisos.items.isEmpty) {
      return;
    }
    final primero = avisos.items.first;
    if (primero.id == _ultimoAvisoId) {
      return;
    }
    _ultimoAvisoId = primero.id;
    if (primero.tipo == 'solicitud_amistad' ||
        primero.tipo == 'solicitud_aceptada') {
      _cargar(silencioso: true);
    }
  }

  Future<void> _cargar({bool silencioso = false}) async {
    if (!silencioso) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }
    final api = context.read<SessionController>().api;
    try {
      final amigos = await api.amistades();
      final solicitudes = await api.solicitudesAmistad();
      if (!mounted) {
        return;
      }
      setState(() {
        _amigos = amigos;
        _solicitudes = solicitudes;
        _cargando = false;
        _error = null;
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

  Future<void> _aceptar(Amistad solicitud) async {
    try {
      await context.read<SessionController>().api.aceptarAmistad(solicitud.id);
      await _cargar();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _rechazar(Amistad solicitud) async {
    try {
      await context.read<SessionController>().api.rechazarAmistad(solicitud.id);
      await _cargar();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Amigos')),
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
    if (_amigos.isEmpty && _solicitudes.isEmpty) {
      return RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 80),
            EstadoVacio(
              titulo: 'Aún no tienes amigos',
              detalle: 'Envía solicitudes desde el perfil de otras personas.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(Espacio.md),
        children: [
          if (_solicitudes.isNotEmpty) ...[
            Text(
              'Solicitudes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: Espacio.sm),
            for (final solicitud in _solicitudes) ...[
              Cristal(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: UserAvatar(usuario: solicitud.usuario, radio: 20),
                  title: Text(solicitud.usuario?.nombreVisible ?? 'Usuario'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Aceptar',
                        icon: const Icon(Icons.check_rounded),
                        onPressed: () => _aceptar(solicitud),
                      ),
                      IconButton(
                        tooltip: 'Rechazar',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _rechazar(solicitud),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Espacio.sm),
            ],
            const SizedBox(height: Espacio.sm),
          ],
          if (_amigos.isEmpty)
            const EstadoVacio(
              titulo: 'Aún no tienes amigos',
              detalle: 'Envía solicitudes desde el perfil de otras personas.',
            )
          else ...[
            Text('Tus amigos', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: Espacio.sm),
            for (final amigo in _amigos) ...[
              Cristal(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: UserAvatar(usuario: amigo.usuario, radio: 20),
                  title: Text(amigo.usuario?.nombreVisible ?? 'Amigo'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    final id = amigo.usuario?.id;
                    if (id != null) {
                      context.push('/usuario/$id');
                    }
                  },
                ),
              ),
              const SizedBox(height: Espacio.sm),
            ],
          ],
        ],
      ),
    );
  }
}
