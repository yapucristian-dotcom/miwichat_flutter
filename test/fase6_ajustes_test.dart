import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/features/settings/ajustes_page.dart';
import 'package:miwichat_flutter/features/settings/amigos_page.dart';
import 'package:miwichat_flutter/features/settings/notificaciones_page.dart';
import 'package:miwichat_flutter/core/notifications/notifications_inbox_controller.dart';
import 'package:miwichat_flutter/main.dart';
import 'package:provider/provider.dart';

void main() {
  SessionController sesionLista() {
    return SessionController(api: ApiClient(), store: SessionStore())
      ..listo = true
      ..token = 'prueba'
      ..usuario = const Usuario(
        id: 1,
        nombreUsuario: 'ana',
        perfil: Perfil(
          onboardingCompleto: true,
          nombreMostrar: 'Ana Pérez',
          fechaNacimiento: '2000-04-12',
        ),
      );
  }

  Future<void> tamano(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
  }

  Future<void> ver(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
  }

  Widget marcoAjustes({
    required Preferencias prefs,
    List<Bloqueo> bloqueos = const [],
    bool guardando = false,
    VoidCallback? onAmigos,
    VoidCallback? onNotificaciones,
    VoidCallback? onCerrarSesion,
    ValueChanged<Bloqueo>? onDesbloquear,
    ValueChanged<Preferencias>? onGuardar,
  }) {
    return MaterialApp(
      theme: AppTheme.claro,
      builder: (context, child) => AeroFondo(child: child!),
      home: Scaffold(
        body: CuerpoAjustes(
          prefs: prefs,
          bloqueos: bloqueos,
          nacimiento: '2000-04-12',
          guardando: guardando,
          onNacimiento: () {},
          onGuardar: onGuardar ?? (_) {},
          onDesbloquear: onDesbloquear ?? (_) {},
          onAmigos: onAmigos ?? () {},
          onNotificaciones: onNotificaciones ?? () {},
          onCerrarSesion: onCerrarSesion ?? () {},
        ),
      ),
    );
  }

  for (final size in [
    const Size(320, 568),
    const Size(360, 800),
    const Size(412, 915),
    const Size(640, 320),
  ]) {
    testWidgets('Ajustes agrupa las secciones existentes en $size', (
      tester,
    ) async {
      await tamano(tester, size);
      await tester.pumpWidget(marcoAjustes(prefs: const Preferencias()));
      await tester.pump();

      expect(find.text('Cuenta'), findsOneWidget);
      expect(find.text('Fecha de nacimiento'), findsOneWidget);
      expect(find.text('Visibilidad'), findsOneWidget);
      await ver(tester, find.text('Privacidad multimedia'));
      await ver(tester, find.text('Usuarios bloqueados'));
      expect(find.text('Nadie bloqueado.'), findsOneWidget);
      await ver(tester, find.text('Amigos'));
      await ver(tester, find.text('Notificaciones'));
      await ver(tester, find.text('Cerrar sesión'));
      expect(find.text('Apariencia'), findsNothing);
      expect(find.text('Ayuda'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Los interruptores y el desbloqueo siguen activos', (tester) async {
    await tamano(tester, const Size(360, 800));
    Preferencias? guardadas;
    Bloqueo? desbloqueado;
    var amigos = 0;
    var avisos = 0;
    var salidas = 0;
    const bloqueo = Bloqueo(
      id: 4,
      usuario: Usuario(id: 8, nombreUsuario: 'bloqueado'),
    );

    await tester.pumpWidget(
      marcoAjustes(
        prefs: const Preferencias(),
        bloqueos: const [bloqueo],
        onGuardar: (prefs) => guardadas = prefs,
        onDesbloquear: (item) => desbloqueado = item,
        onAmigos: () => amigos++,
        onNotificaciones: () => avisos++,
        onCerrarSesion: () => salidas++,
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Mostrarme en Descubrir'));
    await tester.pump();
    expect(guardadas?.mostrarEnDescubrimiento, isFalse);

    await ver(tester, find.text('Desbloquear'));
    await tester.tap(find.text('Desbloquear'));
    expect(desbloqueado?.usuario.id, 8);

    await ver(tester, find.text('Amigos'));
    await tester.tap(find.text('Amigos'));
    await ver(tester, find.text('Notificaciones'));
    await tester.tap(find.text('Notificaciones'));
    await ver(tester, find.text('Cerrar sesión'));
    await tester.tap(find.text('Cerrar sesión'));
    expect(amigos, 1);
    expect(avisos, 1);
    expect(salidas, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ajustes muestra carga y error con reintento', (tester) async {
    await tamano(tester, const Size(320, 568));
    final sesion = sesionLista();
    addTearDown(sesion.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sesion),
        ],
        child: MaterialApp(
          theme: AppTheme.claro,
          home: const AjustesPage(),
        ),
      ),
    );
    expect(find.byType(EstadoCarga), findsOneWidget);
    expect(find.text('Cargando ajustes...'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.byType(EstadoError), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(find.byType(EstadoCarga), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Reintentar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La pestaña Ajustes abre la pantalla y sus rutas', (tester) async {
    await tamano(tester, const Size(360, 800));
    final sesion = sesionLista();
    final avisos = NotificationsInboxController(api: sesion.api);
    addTearDown(sesion.dispose);
    addTearDown(avisos.dispose);
    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Ajustes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AjustesPage), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Reintentar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Amigos y notificaciones conservan carga o error', (tester) async {
    await tamano(tester, const Size(360, 800));
    final sesion = sesionLista();
    final avisos = NotificationsInboxController(api: sesion.api);
    addTearDown(sesion.dispose);
    addTearDown(avisos.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sesion),
          ChangeNotifierProvider<NotificationsInboxController>.value(
            value: avisos,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.claro,
          home: const AmigosPage(),
        ),
      ),
    );
    expect(find.byType(EstadoCarga), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Reintentar'), findsOneWidget);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sesion),
          ChangeNotifierProvider<NotificationsInboxController>.value(
            value: avisos,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.claro,
          home: const NotificacionesPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    expect(
      find.text('Reintentar').evaluate().isNotEmpty ||
          find.text('Sin notificaciones').evaluate().isNotEmpty,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
