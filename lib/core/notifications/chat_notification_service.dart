import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/chat/chat_inbox_controller.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/notifications/notifications_inbox_controller.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/router/app_router.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:permission_handler/permission_handler.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage mensaje) async {}

class ChatNotificationService with WidgetsBindingObserver {
  ChatNotificationService._();

  static final ChatNotificationService instance = ChatNotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  final _reverb = ReverbService();
  SessionController? _sesion;
  ChatInboxController? _inbox;
  NotificationsInboxController? _avisos;
  AppLifecycleState _ciclo = AppLifecycleState.resumed;
  int? conversacionAbierta;
  var pantallaAvisosAbierta = false;
  int? _usuarioId;
  String? _tokenFcm;
  var _usaFcm = false;
  var _listo = false;
  String? _pendienteRuta;

  Future<void> preparar() async {
    if (_listo) {
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(
        settings: const InitializationSettings(android: android, iOS: darwin, macOS: darwin),
        onDidReceiveNotificationResponse: _alTocar,
      );
      await Permission.notification.request();
    } catch (_) {}

    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      FirebaseMessaging.onMessage.listen(_onPushPrimerPlano);
      FirebaseMessaging.onMessageOpenedApp.listen(_onPushAbierta);
      final inicial = await FirebaseMessaging.instance.getInitialMessage();
      if (inicial != null) {
        _guardarPendiente(inicial.data);
      }
    } catch (_) {}

    _listo = true;
  }

  void vincular(
    SessionController sesion, {
    ChatInboxController? inbox,
    NotificationsInboxController? avisos,
  }) {
    _inbox = inbox ?? _inbox;
    _avisos = avisos ?? _avisos;
    if (identical(_sesion, sesion)) {
      return;
    }
    _sesion?.removeListener(_onCambioSesion);
    _sesion = sesion;
    sesion.addListener(_onCambioSesion);
    _onCambioSesion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _ciclo = state;
  }

  Future<void> detener() async {
    final token = _tokenFcm;
    final api = _sesion?.api;
    _usuarioId = null;
    _usaFcm = false;
    _inbox?.vaciar();
    _avisos?.vaciar();
    await _reverb.cerrar();
    if (token != null && api != null) {
      try {
        await api.desactivarDispositivo(token);
      } catch (_) {}
    }
    _tokenFcm = null;
  }

  void _onCambioSesion() {
    final sesion = _sesion;
    if (sesion == null || !sesion.autenticado || sesion.usuario == null || sesion.token == null) {
      unawaited(detener());
      return;
    }
    if (_usuarioId == sesion.usuario!.id) {
      _abrirPendiente();
      return;
    }
    unawaited(_activar(sesion));
  }

  Future<void> _activar(SessionController sesion) async {
    final usuario = sesion.usuario;
    final token = sesion.token;
    if (usuario == null || token == null) {
      return;
    }
    _usuarioId = usuario.id;
    await _registrarFcm(sesion);
    await _escucharUsuario(token, usuario.id);
    unawaited(_inbox?.cargar(silencioso: true));
    unawaited(_avisos?.cargar(silencioso: true));
    _abrirPendiente();
  }

  Future<void> _registrarFcm(SessionController sesion) async {
    try {
      await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.length < 20) {
        return;
      }
      await sesion.api.registrarDispositivo(
        token: token,
        plataforma: Platform.isIOS ? 'ios' : 'android',
        versionApp: '1.0.0',
      );
      _tokenFcm = token;
      _usaFcm = true;
    } catch (_) {
      _usaFcm = false;
    }
  }

  Future<void> _escucharUsuario(String token, int usuarioId) async {
    await _reverb.escucharUsuario(
      token: token,
      tokenActual: () async => _sesion?.token ?? token,
      usuarioId: usuarioId,
      onMensaje: (mensaje, titulo) {
        _inbox?.aplicarMensaje(mensaje, tituloAutor: titulo);
        if (_usaFcm) {
          return;
        }
        if (mensaje.usuarioId == _usuarioId) {
          return;
        }
        unawaited(
          mostrar(
            titulo: titulo,
            cuerpo: mensaje.vistaPrevia,
            conversacionId: mensaje.conversacionId,
          ),
        );
      },
      onNotificacion: (aviso) {
        _avisos?.aplicar(aviso);
        if (_usaFcm || pantallaAvisosAbierta) {
          return;
        }
        unawaited(
          mostrarAviso(
            id: aviso.id,
            titulo: aviso.titulo,
            cuerpo: aviso.cuerpo ?? aviso.titulo,
            ruta: aviso.ruta,
          ),
        );
      },
    );
  }

  Future<void> mostrar({
    required String titulo,
    required String cuerpo,
    required int conversacionId,
  }) async {
    if (_omitir(conversacionId)) {
      return;
    }
    try {
      await _plugin.show(
        id: conversacionId,
        title: titulo,
        body: cuerpo,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'mensajes',
            'Mensajes',
            channelDescription: 'Nuevos mensajes de chat',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
        payload: '/chat/$conversacionId',
      );
    } catch (_) {}
  }

  Future<void> mostrarAviso({
    required int id,
    required String titulo,
    required String cuerpo,
    required String ruta,
  }) async {
    if (pantallaAvisosAbierta) {
      return;
    }
    try {
      await _plugin.show(
        id: 1000000 + id,
        title: titulo,
        body: cuerpo,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'avisos',
            'Avisos',
            channelDescription: 'Solicitudes de amistad y avisos',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
        payload: ruta,
      );
    } catch (_) {}
  }

  bool _omitir(int conversacionId) {
    return _ciclo == AppLifecycleState.resumed && conversacionAbierta == conversacionId;
  }

  void _onPushPrimerPlano(RemoteMessage mensaje) {
    unawaited(_inbox?.cargar(silencioso: true));
    unawaited(_avisos?.cargar(silencioso: true));
    final tipo = asString(mensaje.data['tipo']);
    if (tipo == 'solicitud_amistad' || tipo == 'solicitud_aceptada' || tipo == 'invitacion_sala') {
      unawaited(
        mostrarAviso(
          id: asInt(mensaje.data['amistad_id']) ??
              asInt(mensaje.data['sala_id']) ??
              DateTime.now().millisecondsSinceEpoch,
          titulo: mensaje.notification?.title ??
              (tipo == 'invitacion_sala'
                  ? 'Invitación a sala'
                  : tipo == 'solicitud_amistad'
                      ? 'Nueva solicitud de amistad'
                      : 'Solicitud aceptada'),
          cuerpo: mensaje.notification?.body ??
              (tipo == 'invitacion_sala'
                  ? 'Te invitaron a una sala de minijuegos.'
                  : tipo == 'solicitud_amistad'
                      ? 'Alguien quiere ser tu amigo.'
                      : 'Aceptaron tu solicitud de amistad.'),
          ruta: _rutaDeAviso(mensaje.data),
        ),
      );
      return;
    }
    final conversacionId = asInt(mensaje.data['conversacion_id']);
    if (conversacionId == null) {
      return;
    }
    unawaited(
      mostrar(
        titulo: mensaje.notification?.title ?? 'Nuevo mensaje',
        cuerpo: mensaje.notification?.body ?? 'Tienes un mensaje nuevo',
        conversacionId: conversacionId,
      ),
    );
  }

  void _onPushAbierta(RemoteMessage mensaje) {
    _guardarPendiente(mensaje.data);
    _abrirPendiente();
  }

  void _alTocar(NotificationResponse respuesta) {
    final payload = respuesta.payload ?? '';
    if (payload.startsWith('/')) {
      _pendienteRuta = payload;
      _abrirPendiente();
      return;
    }
    final id = int.tryParse(payload);
    if (id != null) {
      _pendienteRuta = '/chat/$id';
      _abrirPendiente();
    }
  }

  String _rutaDeAviso(Map<String, dynamic> datos) {
    return NotificacionApp(
      id: 0,
      titulo: '',
      tipo: asString(datos['tipo']),
      datos: datos,
    ).ruta;
  }

  void _guardarPendiente(Map<String, dynamic> datos) {
    final tipo = asString(datos['tipo']);
    if (tipo != null && tipo.isNotEmpty) {
      _pendienteRuta = _rutaDeAviso(datos);
      return;
    }
    final chat = asInt(datos['conversacion_id']);
    if (chat != null) {
      _pendienteRuta = '/chat/$chat';
    }
  }

  void _abrirPendiente() {
    final ruta = _pendienteRuta;
    final ctx = appNavigatorKey.currentContext;
    if (ruta == null || ctx == null || !ctx.mounted) {
      return;
    }
    if (_sesion?.autenticado != true) {
      return;
    }
    _pendienteRuta = null;
    ctx.push(ruta);
  }
}
