import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/discovery/descubrir_page.dart';
import 'package:miwichat_flutter/features/profile/perfil_page.dart';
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
          biografia: 'Me gusta conversar y jugar.',
        ),
        idiomas: [
          IdiomaUsuario(id: 1, nombre: 'Español', nivel: 'nativo', esPrincipal: true),
        ],
        intereses: [Interes(id: 2, nombre: 'Música', emoji: '🎵')],
      );
  }

  Future<void> tamano(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
  }

  testWidgets('Descubrir conserva acciones, filtros y estados', (tester) async {
    await tamano(tester, const Size(320, 568));
    final sesion = sesionLista();
    addTearDown(sesion.dispose);
    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Descubrir'), findsWidgets);
    expect(find.byTooltip('Chat aleatorio'), findsOneWidget);
    expect(find.byTooltip('Sugeridos'), findsOneWidget);
    expect(find.byTooltip('Mapa'), findsOneWidget);
    expect(find.byTooltip('Notificaciones'), findsOneWidget);
    expect(find.byTooltip('Filtros'), findsOneWidget);

    await tester.tap(find.byTooltip('Filtros'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Aplicar'), findsOneWidget);
    expect(find.text('Solo en línea'), findsOneWidget);
    await tester.ensureVisible(find.text('Aplicar'));
    await tester.pump();
    await tester.tap(find.text('Aplicar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Aplicar'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Perfil muestra datos de solo lectura y abre el editor', (
    tester,
  ) async {
    await tamano(tester, const Size(360, 800));
    final sesion = sesionLista();
    addTearDown(sesion.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sesion),
        ],
        child: MaterialApp(
          theme: AppTheme.claro,
          builder: (context, child) => AeroFondo(child: child!),
          home: const PerfilPage(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('@ana'), findsOneWidget);
    expect(find.text('Me gusta conversar y jugar.'), findsOneWidget);
    expect(find.textContaining('Español'), findsOneWidget);
    expect(find.textContaining('Música'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sesion),
        ],
        child: MaterialApp(
          theme: AppTheme.claro,
          home: const EditarPerfilPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Nombre a mostrar'), findsOneWidget);
    expect(find.text('Biografía'), findsOneWidget);
    expect(find.text('Añadir foto'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
  });

  testWidgets('Chats y perfil caben en la barra principal', (tester) async {
    await tamano(tester, const Size(412, 915));
    final sesion = sesionLista();
    addTearDown(sesion.dispose);
    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Chats'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Chats'), findsWidgets);

    await tester.tap(find.text('Perfil'));
    await tester.pump();
    expect(find.text('Tu perfil'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('El perfil público muestra carga o error con reintento', (
    tester,
  ) async {
    await tamano(tester, const Size(320, 568));
    final sesion = sesionLista();
    addTearDown(sesion.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: sesion),
        ],
        child: const MaterialApp(home: UsuarioPublicoPage(usuarioId: 9)),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Reintentar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
