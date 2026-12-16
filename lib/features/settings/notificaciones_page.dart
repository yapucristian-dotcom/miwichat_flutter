import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/notifications/chat_notification_service.dart';
import 'package:miwichat_flutter/core/notifications/notifications_inbox_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:provider/provider.dart';

class NotificacionesPage extends StatefulWidget {
  const NotificacionesPage({super.key});

  @override
  State<NotificacionesPage> createState() => _NotificacionesPageState();
}

class _NotificacionesPageState extends State<NotificacionesPage> {
  final _scroll = ScrollController();
  NotificationsInboxController? _avisos;
  var _anteriores = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_alBajar);
    ChatNotificationService.instance.pantallaAvisosAbierta = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final avisos = context.read<NotificationsInboxController>();
      _avisos = avisos;
      avisos.alAbrirBandeja();
    });
  }

  @override
  void dispose() {
    _scroll.removeListener(_alBajar);
    _scroll.dispose();
    ChatNotificationService.instance.pantallaAvisosAbierta = false;
    _avisos?.alCerrarBandeja();
    super.dispose();
  }

  void _alBajar() {
    if (!_anteriores || !_scroll.hasClients) {
      return;
    }
    final aviso = _avisos;
    if (aviso == null || aviso.cargandoMas || !aviso.hayMas) {
      return;
    }
    final posicion = _scroll.position;
    if (posicion.pixels >= posicion.maxScrollExtent - 180) {
      aviso.cargarMas();
    }
  }

  Future<void> _cargar() async {
    setState(() => _anteriores = false);
    await context.read<NotificationsInboxController>().cargar();
  }

  Future<void> _verAnteriores() async {
    await context.read<NotificationsInboxController>().cargarMas();
    if (mounted) {
      setState(() => _anteriores = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final avisos = context.watch<NotificationsInboxController>();
    _avisos = avisos;
    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: _cuerpo(avisos),
    );
  }

  Widget _cuerpo(NotificationsInboxController avisos) {
    if (avisos.cargando && avisos.items.isEmpty) {
      return const EstadoCarga();
    }
    if (avisos.error != null && avisos.items.isEmpty) {
      return EstadoError(mensaje: avisos.error!, onReintentar: _cargar);
    }
    if (avisos.items.isEmpty) {
      return const EstadoVacio(
        titulo: 'Sin notificaciones',
        detalle: 'Aquí verás solicitudes de amistad y avisos.',
      );
    }
    final pie = avisos.hayMas || avisos.cargandoMas;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(Espacio.md),
        itemCount: avisos.items.length + (pie ? 1 : 0),
        separatorBuilder: (context, index) =>
            const SizedBox(height: Espacio.sm),
        itemBuilder: (context, index) {
          if (index >= avisos.items.length) {
            return _pie(avisos);
          }
          return _aviso(avisos, avisos.items[index]);
        },
      ),
    );
  }

  Widget _aviso(NotificationsInboxController avisos, NotificacionApp item) {
    return Cristal(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: item.dePersona
            ? UserAvatar(
                url: item.fotoPerfilUrl,
                nombre: item.nombreAvatar,
                radio: 18,
                online: false,
              )
            : CircleAvatar(
                backgroundColor: item.leida ? Aero.reposo : Aero.durazno,
                child: Icon(
                  item.leida
                      ? Icons.notifications_none_rounded
                      : Icons.notifications_rounded,
                  color: Aero.tinta,
                ),
              ),
        title: Text(
          item.titulo,
          style: TextStyle(
            fontWeight: item.leida ? FontWeight.w600 : FontWeight.w800,
          ),
        ),
        subtitle: item.cuerpo == null || item.cuerpo!.isEmpty
            ? null
            : Text(item.cuerpo!),
        trailing: item.leida
            ? null
            : const Icon(Icons.circle, size: 10, color: Aero.acento),
        onTap: () async {
          await avisos.marcarLeida(item.id);
          if (!mounted) {
            return;
          }
          final ruta = item.ruta;
          if (ruta == '/notificaciones') {
            return;
          }
          context.push(ruta);
        },
      ),
    );
  }

  Widget _pie(NotificationsInboxController avisos) {
    if (!_anteriores) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          Espacio.xs,
          Espacio.sm,
          Espacio.xs,
          Espacio.lg,
        ),
        child: OutlinedButton(
          onPressed: avisos.cargandoMas ? null : _verAnteriores,
          child: avisos.cargandoMas
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Ver notificaciones anteriores'),
        ),
      );
    }
    if (!avisos.cargandoMas) {
      return const SizedBox(height: Espacio.lg);
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: Espacio.base),
      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}
