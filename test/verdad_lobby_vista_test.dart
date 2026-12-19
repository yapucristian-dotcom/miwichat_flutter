import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_lobby_page.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_models.dart';

PartidaVerdad _partida({required bool anfitrion, List<int> consentidos = const []}) {
  return PartidaVerdad(
    sala: SalaVerdad(
      id: 7,
      nombre: 'Entra',
      estado: 'esperando',
      rondas: 1,
      anfitrionId: 1,
      jugadores: 2,
      soyAnfitrion: anfitrion,
      estoyDentro: true,
      participantes: const [
        ParticipanteVerdad(
          usuarioId: 1,
          nombreUsuario: 'jose',
          esAnfitrion: true,
          insignia: 'competente',
        ),
        ParticipanteVerdad(
          usuarioId: 2,
          nombreUsuario: 'ant',
          insignia: 'novato',
        ),
      ],
    ),
    rondas: 1,
    vuelta: 0,
    categorias: const ['personales', 'divertidas', 'eroticas'],
    consentidos: consentidos,
    respuestas: const [],
  );
}

Future<void> _abrir(WidgetTester tester, Widget vista) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.claro,
      home: AeroFondo(child: Scaffold(backgroundColor: Colors.transparent, body: vista)),
    ),
  );
}

void main() {
  testWidgets('La sala de espera del invitado muestra la interfaz de referencia', (tester) async {
    var salidas = 0;
    var consentimientos = 0;
    await _abrir(
      tester,
      VerdadLobbyVista(
        partida: _partida(anfitrion: false),
        yoId: 2,
        onSalir: () => salidas++,
        onConsentir: () => consentimientos++,
      ),
    );

    expect(find.text('Entra'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('2/8 jugadores'), findsOneWidget);
    expect(find.text('jose'), findsOneWidget);
    expect(find.text('ant'), findsOneWidget);
    expect(find.text('Competente'), findsOneWidget);
    expect(find.text('Novato'), findsOneWidget);
    expect(find.text('Anfitrión'), findsOneWidget);
    expect(find.text('Categorías'), findsOneWidget);
    expect(find.text('Personales'), findsOneWidget);
    expect(find.text('Íntimas'), findsOneWidget);
    expect(find.text('Trabajo'), findsOneWidget);
    expect(find.text('Divertidas'), findsOneWidget);
    expect(find.text('Eróticas +18'), findsOneWidget);
    expect(find.textContaining('Eróticas es solo para mayores de 18 años'), findsOneWidget);
    expect(find.text('Acepto la categoría +18'), findsOneWidget);
    expect(find.text('Vueltas'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Espera a que quien creó la sala inicie la partida.'), findsOneWidget);
    expect(find.text('Iniciar partida'), findsNothing);

    await tester.tap(find.text('Acepto la categoría +18'));
    await tester.tap(find.text('Salir'));
    expect(consentimientos, 1);
    expect(salidas, 1);
  });

  testWidgets('El anfitrión puede iniciar y cambiar categorías', (tester) async {
    String? categoria;
    var marcas = 0;
    var inicios = 0;
    await _abrir(
      tester,
      VerdadLobbyVista(
        partida: _partida(anfitrion: true, consentidos: const [1]),
        yoId: 1,
        onSalir: () {},
        onCategoria: (id, marca) {
          categoria = id;
          if (marca) marcas++;
        },
        onRondas: (_) {},
        onIniciar: () => inicios++,
      ),
    );

    expect(find.text('Iniciar partida'), findsOneWidget);
    expect(find.text('Acepto la categoría +18'), findsNothing);
    expect(find.text('Espera a que quien creó la sala inicie la partida.'), findsNothing);

    await tester.tap(find.text('Trabajo'));
    await tester.tap(find.text('Iniciar partida'));
    expect(categoria, 'trabajo');
    expect(marcas, 1);
    expect(inicios, 1);
  });
}
