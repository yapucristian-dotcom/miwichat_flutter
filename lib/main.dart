import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/chat/chat_inbox_controller.dart';
import 'package:miwichat_flutter/core/notifications/chat_notification_service.dart';
import 'package:miwichat_flutter/core/notifications/notifications_inbox_controller.dart';
import 'package:miwichat_flutter/core/router/app_router.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:provider/provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final licencia = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Inter'], licencia);
  });
  await ChatNotificationService.instance.preparar();
  runApp(const MiwiChatApp());
}

class MiwiChatApp extends StatefulWidget {
  const MiwiChatApp({super.key, this.session});

  final SessionController? session;

  @override
  State<MiwiChatApp> createState() => _MiwiChatAppState();
}

class _MiwiChatAppState extends State<MiwiChatApp> {
  late final SessionController _sesion;
  late final ChatInboxController _inbox;
  late final NotificationsInboxController _avisos;
  late final GoRouter _router;
  var _propia = false;

  @override
  void initState() {
    super.initState();
    if (widget.session != null) {
      _sesion = widget.session!;
    } else {
      late final SessionController creada;
      final api = ApiClient(
        tokenProvider: () => creada.token,
      )..usuarioIdProvider = () => creada.usuario?.id;
      creada = SessionController(api: api, store: SessionStore());
      _sesion = creada;
      _propia = true;
      creada.iniciar().then((_) {
        ChatNotificationService.instance.vincular(creada, inbox: _inbox, avisos: _avisos);
        if (creada.autenticado) {
          _inbox.cargar(silencioso: true);
          _avisos.cargar(silencioso: true);
        }
      });
    }
    _inbox = ChatInboxController(
      api: _sesion.api,
      yoId: () => _sesion.usuario?.id,
    );
    _avisos = NotificationsInboxController(api: _sesion.api);
    _router = crearRouter(_sesion);
  }

  @override
  void dispose() {
    _router.dispose();
    _inbox.dispose();
    _avisos.dispose();
    if (_propia) {
      _sesion.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionController>.value(value: _sesion),
        ChangeNotifierProvider<ChatInboxController>.value(value: _inbox),
        ChangeNotifierProvider<NotificationsInboxController>.value(value: _avisos),
      ],
      child: MaterialApp.router(
        title: 'MiwiChat',
        theme: AppTheme.claro,
        builder: (context, child) => AeroFondo(child: child ?? const SizedBox.shrink()),
        routerConfig: _router,
      ),
    );
  }
}
