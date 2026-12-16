import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/auth/login_page.dart';
import 'package:miwichat_flutter/features/auth/recuperar_page.dart';
import 'package:miwichat_flutter/features/auth/registro_page.dart';
import 'package:miwichat_flutter/features/profile/onboarding_page.dart';
import 'package:miwichat_flutter/main.dart';

void main() {
  Widget marco(Widget pagina, {double escala = 1}) {
    return MaterialApp(
      theme: AppTheme.claro,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
        child: AeroFondo(child: child!),
      ),
      home: pagina,
    );
  }

  Future<void> pantalla(
    WidgetTester tester,
    Size tamano, {
    double densidad = 2,
  }) async {
    tester.view.devicePixelRatio = densidad;
    tester.view.physicalSize = tamano * densidad;
    addTearDown(tester.view.reset);
  }

  for (final tamano in [
    const Size(320, 568),
    const Size(360, 800),
    const Size(412, 915),
    const Size(640, 320),
  ]) {
    testWidgets('Acceso, registro y recuperación caben en $tamano', (
      tester,
    ) async {
      await pantalla(tester, tamano);
      for (final pagina in [
        const LoginPage(),
        const RegistroPage(),
        const RecuperarPage(),
        const RestablecerPage(correoInicial: 'hola@miwi.test'),
      ]) {
        await tester.pumpWidget(marco(pagina, escala: tamano.height < 400 ? 1.3 : 1));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final boton = find.byType(FilledButton);
        await tester.ensureVisible(boton);
        await tester.pumpAndSettle();
        expect(tester.getSize(boton).height, greaterThanOrEqualTo(48));
      }
    });
  }

  testWidgets('La contraseña se puede mostrar y el aviso de Google sigue visible', (
    tester,
  ) async {
    await pantalla(tester, const Size(360, 800));
    await tester.pumpWidget(marco(const LoginPage()));
    await tester.pumpAndSettle();

    expect(find.text('Continuar con Google'), findsOneWidget);
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'secreto');
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
    final campo = tester.widget<TextField>(find.byType(TextField).at(1));
    expect(campo.obscureText, isFalse);
  });

  testWidgets('Restablecer conserva el correo y pide el código de 6 dígitos', (
    tester,
  ) async {
    await pantalla(tester, const Size(360, 800));
    await tester.pumpWidget(
      marco(const RestablecerPage(correoInicial: 'hola@miwi.test')),
    );
    await tester.pumpAndSettle();

    expect(find.text('hola@miwi.test'), findsOneWidget);
    expect(find.text('Código de 6 dígitos'), findsOneWidget);
    expect(find.text('Guardar'), findsOneWidget);
    expect(find.text('Tu contraseña debe:'), findsNothing);

    await tester.tap(find.widgetWithText(TextField, 'Nueva contraseña'));
    await tester.pump();
    expect(find.text('Tu contraseña debe:'), findsOneWidget);
  });

  testWidgets('Las pestañas principales siguen las cinco secciones', (
    tester,
  ) async {
    await pantalla(tester, const Size(320, 568));
    final sesion = SessionController(api: ApiClient(), store: SessionStore())
      ..listo = true
      ..token = 'prueba'
      ..usuario = const Usuario(
        id: 1,
        nombreUsuario: 'ana',
        perfil: Perfil(onboardingCompleto: true, nombreMostrar: 'Ana'),
      );
    addTearDown(sesion.dispose);

    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    for (final etiqueta in [
      'Descubrir',
      'Chats',
      'Juegos',
      'Perfil',
      'Ajustes',
    ]) {
      expect(find.text(etiqueta), findsWidgets);
    }

    await tester.tap(find.text('Chats'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Chats'), findsWidgets);

    await tester.tap(find.text('Juegos'));
    await tester.pump();
    expect(find.text('Juegos'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sin perfil completo la app abre el alta inicial', (tester) async {
    await pantalla(tester, const Size(360, 800));
    final sesion = SessionController(api: ApiClient(), store: SessionStore())
      ..listo = true
      ..token = 'prueba'
      ..usuario = const Usuario(
        id: 2,
        nombreUsuario: 'leo',
        perfil: Perfil(onboardingCompleto: false),
      );
    addTearDown(sesion.dispose);

    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsNothing);
  });
}
