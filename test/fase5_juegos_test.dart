import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/features/juegos/mini_juegos_page.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
import 'package:miwichat_flutter/main.dart';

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
        ),
      );
  }

  Future<void> ver(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
  }

  Future<void> tamano(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    addTearDown(tester.view.reset);
  }

  Future<void> abrirCatalogo(WidgetTester tester, Size size) async {
    await tamano(tester, size);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const MiniJuegosPage()),
        GoRoute(
          path: '/juegos/crazycat',
          builder: (_, _) => const Scaffold(body: Text('salas crazycat')),
        ),
        GoRoute(
          path: '/juegos/relampago',
          builder: (_, _) => const Scaffold(body: Text('salas relampago')),
        ),
        GoRoute(
          path: '/juegos/dibujo',
          builder: (_, _) => const Scaffold(body: Text('salas dibujo')),
        ),
        GoRoute(
          path: '/juegos/verdad',
          builder: (_, _) => const Scaffold(body: Text('salas verdad')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.claro, routerConfig: router),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('El catálogo muestra los cuatro juegos y Palabra oculta', (
    tester,
  ) async {
    await abrirCatalogo(tester, const Size(320, 568));
    expect(find.text('Mini juegos'), findsOneWidget);
    expect(find.text('CRAZYCAT'), findsOneWidget);
    await ver(tester, find.text('Preguntas relámpago'));
    await ver(tester, find.text('Dibujo rápido'));
    await ver(tester, find.text('Verdad o reto'));
    await ver(tester, find.text('Palabra oculta'));
    await ver(tester, find.text('Jugar').first);
    expect(find.text('Jugar'), findsWidgets);
    expect(tester.takeException(), isNull);

    await ver(tester, find.text('Disponible').first);
    expect(find.text('Disponible'), findsWidgets);
    await ver(tester, find.text('Próximamente').last);
    await tester.tap(find.text('Próximamente').last);
    await tester.pump();
    expect(find.text('Palabra oculta estará disponible pronto.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Jugar abre las salas del juego elegido', (tester) async {
    await abrirCatalogo(tester, const Size(360, 800));
    await tester.tap(find.text('Jugar').first);
    await tester.pumpAndSettle();
    expect(find.text('salas crazycat'), findsOneWidget);
  });

  testWidgets('El catálogo cabe en 412 de ancho', (tester) async {
    await abrirCatalogo(tester, const Size(412, 915));
    await ver(tester, find.text('Hasta 8 jugadores').first);
    expect(find.text('Hasta 8 jugadores'), findsWidgets);
    await ver(tester, find.text('De 2 a 8 jugadores'));
    expect(find.text('De 2 a 8 jugadores'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La tarjeta de sala y el jugador muestran acciones existentes', (
    tester,
  ) async {
    await tamano(tester, const Size(320, 568));
    var toques = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.claro,
        home: Scaffold(
          body: ListView(
            children: [
              const SalasVacias(),
              TarjetaSalaJuego(
                nombre: 'Sala corta',
                detalle: 'Esperando · 2/8',
                accion: 'Entrar',
                icono: Icons.meeting_room,
                onTap: () => toques++,
              ),
              const FilaJugadorSala(
                nombre: 'Ana Pérez',
                fotoUrl: null,
                insignia: 'novato',
                esAnfitrion: true,
              ),
              const FilaRankingJuego(
                puesto: 1,
                nombre: 'Ana Pérez',
                fotoUrl: null,
                puntos: 7,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No hay salas. Crea una para empezar.'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text('Anfitrión'), findsOneWidget);
    expect(find.text('Novato'), findsOneWidget);
    expect(find.text('7 pts'), findsOneWidget);
    await tester.tap(find.text('Entrar'));
    expect(toques, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('El diálogo de sala conserva el mínimo de cada juego', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.claro,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => pedirNombreSala(context, hint: 'Sala de gatos'),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ab');
    await tester.tap(find.text('Crear'));
    await tester.pump();
    expect(find.text('Nueva sala'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sala de gatos');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva sala'), findsNothing);
  });

  testWidgets('El tab Mini juegos abre el catálogo rediseñado', (tester) async {
    await tamano(tester, const Size(360, 800));
    final sesion = sesionLista();
    addTearDown(sesion.dispose);
    await tester.pumpWidget(MiwiChatApp(session: sesion));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Juegos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MiniJuegosPage), findsOneWidget);
    expect(find.text('CRAZYCAT'), findsOneWidget);
    await ver(tester, find.text('Verdad o reto'));
    expect(find.text('Verdad o reto'), findsOneWidget);
    expect(find.text('Jugar'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
