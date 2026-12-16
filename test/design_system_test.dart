import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/boton_crear_sala.dart';
import 'package:miwichat_flutter/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final fuente = FontLoader(Aero.fuente)
      ..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'));
    await fuente.load();
  });

  Widget pantalla(
    Widget contenido, {
    double escala = 1,
    bool sinMovimiento = false,
  }) {
    return MaterialApp(
      theme: AppTheme.claro,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(escala),
          disableAnimations: sinMovimiento,
        ),
        child: AeroFondo(child: child!),
      ),
      home: Scaffold(body: contenido),
    );
  }

  test('Inter y contraste de texto en las superficies principales', () {
    final tema = AppTheme.claro;
    expect(tema.textTheme.bodyLarge?.fontFamily, 'Inter');
    expect(tema.navigationBarTheme.indicatorColor, Aero.naranjaRico);
    for (final fondo in [
      Aero.naranja,
      Aero.naranjaRico,
      Aero.cielo,
      Aero.durazno,
    ]) {
      final contraste =
          (fondo.computeLuminance() + 0.05) /
          (Aero.tinta.computeLuminance() + 0.05);
      expect(contraste, greaterThanOrEqualTo(4.5));
    }
  });

  for (final (tamano, densidad, escala) in [
    (const Size(320, 568), 2.0, 2.0),
    (const Size(360, 800), 3.0, 1.3),
    (const Size(412, 915), 2.5, 1.0),
    (const Size(640, 320), 2.0, 2.0),
  ]) {
    testWidgets('Carga, vacío y reintento en $tamano con texto ×$escala', (
      tester,
    ) async {
      tester.view.devicePixelRatio = densidad;
      tester.view.physicalSize = tamano * densidad;
      addTearDown(tester.view.reset);
      var acciones = 0;
      await tester.pumpWidget(pantalla(const EstadoCarga(), escala: escala));
      await tester.pump(Aero.transicion);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final estado in [
        EstadoVacio(
          titulo: 'Nadie en línea',
          detalle: 'Puedes volver a buscar o iniciar una conversación.',
          textoAccion: 'Chat aleatorio',
          accion: () => acciones++,
        ),
        EstadoError(
          mensaje:
              'No pudimos cargar los datos. Comprueba tu conexión a Internet.',
          onReintentar: () => acciones++,
        ),
      ]) {
        await tester.pumpWidget(pantalla(estado, escala: escala));
        await tester.pumpAndSettle();
        final boton = find.byType(FilledButton);
        await tester.ensureVisible(boton);
        await tester.pumpAndSettle();
        expect(tester.getSize(boton).height, greaterThanOrEqualTo(48));
        await tester.tap(boton);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(acciones, 2);
    });
  }

  testWidgets(
    'El botón bloquea envíos al cargar y respeta movimiento reducido',
    (tester) async {
      var envios = 0;
      Widget boton(bool cargando) => pantalla(
        Center(
          child: BotonCarga(
            texto: 'Continuar',
            cargando: cargando,
            onPressed: () => envios++,
          ),
        ),
        sinMovimiento: true,
      );
      await tester.pumpWidget(boton(false));
      await tester.tap(find.text('Continuar'));
      await tester.pumpWidget(boton(true));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<AnimatedSwitcher>(
              find.descendant(
                of: find.byType(BotonCarga),
                matching: find.byType(AnimatedSwitcher),
              ),
            )
            .duration,
        Duration.zero,
      );
      await tester.tap(find.byType(FilledButton));
      expect(envios, 1);
      await tester.pumpWidget(boton(false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      expect(envios, 2);
    },
  );

  testWidgets('El avatar conserva la inicial completa y anuncia la presencia', (
    tester,
  ) async {
    await tester.pumpWidget(
      pantalla(
        const Center(
          child: UserAvatar(nombre: 'Ángela', online: true, radio: 14),
        ),
        escala: 2,
      ),
    );
    expect(find.text('Á'), findsOneWidget);
    expect(find.bySemanticsLabel('Ángela, En línea'), findsOneWidget);
    await tester.pumpWidget(
      pantalla(const Center(child: UserAvatar(nombre: '👩🏽‍💻 Ana'))),
    );
    expect(find.text('👩🏽‍💻'), findsOneWidget);
  });

  testWidgets(
    'Selector con teclado y poco alto mantiene búsqueda y selección',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(640, 320);
      addTearDown(tester.view.reset);
      String? elegida;
      await tester.pumpWidget(
        pantalla(
          Builder(
            builder: (context) => AppSelectorCampo(
              etiqueta: 'Ciudad',
              texto: null,
              onTap: () async {
                elegida = await elegirDeLista<String>(
                  context: context,
                  titulo: 'Elige una ciudad',
                  opciones: const ['Bogotá', 'Lima'],
                  etiqueta: (opcion) => opcion,
                  conBusqueda: true,
                );
              },
            ),
          ),
          escala: 1.3,
        ),
      );
      await tester.tap(find.text('Toca para elegir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'bogota');
      tester.view.viewInsets = const FakeViewPadding(bottom: 160);
      await tester.pumpAndSettle();
      expect(find.text('Lima'), findsNothing);
      await tester.ensureVisible(find.text('Bogotá'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bogotá'));
      await tester.pumpAndSettle();
      expect(elegida, 'Bogotá');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Crear sala respeta el área segura y conserva su acción', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.padding = const FakeViewPadding(bottom: 36);
    addTearDown(tester.view.reset);
    var pulsaciones = 0;
    await tester.pumpWidget(
      pantalla(
        Align(
          alignment: Alignment.bottomCenter,
          child: BotonCrearSala(onPressed: () => pulsaciones++),
        ),
        escala: 2,
      ),
    );
    expect(
      tester.getBottomLeft(find.byType(FilledButton)).dy,
      lessThanOrEqualTo(532),
    );
    await tester.tap(find.text('Crear sala'));
    expect(pulsaciones, 1);
  });

  testWidgets('La app conserva las rutas públicas con el nuevo tema', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(640, 1136);
    addTearDown(tester.view.reset);
    final sesion = SessionController(api: ApiClient(), store: SessionStore())
      ..listo = true;
    addTearDown(sesion.dispose);
    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pumpAndSettle();
    for (final (enlace, destino) in [
      ('Olvidé mi contraseña', 'Enviar código'),
      ('Regístrate', 'Registrarme'),
    ]) {
      await tester.ensureVisible(find.text(enlace));
      await tester.pumpAndSettle();
      await tester.tap(find.text(enlace));
      await tester.pumpAndSettle();
      expect(find.text(destino), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
