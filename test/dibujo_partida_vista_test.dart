import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/juegos/barra_voz_partida.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_partida_page.dart';

const _partidaInvitado = PartidaDibujo(
  fase: 'dibujo',
  ronda: 1,
  total: 6,
  dibujanteId: 1,
  dibujanteNombre: 'jose',
  soyDibujante: false,
  pista: '_ _ _ _ _',
  puntos: [
    PuntoDibujo(usuarioId: 1, nombreUsuario: 'jose', puntos: 0, dibuja: true),
    PuntoDibujo(usuarioId: 2, nombreUsuario: 'ant', puntos: 0),
  ],
  ganadores: [],
);

const _trazos = [
  TrazoDibujo(
    id: 1,
    color: '#1A1A1A',
    grosor: 6,
    puntos: [
      (x: 0.22, y: 0.42),
      (x: 0.28, y: 0.28),
      (x: 0.72, y: 0.30),
      (x: 0.78, y: 0.46),
      (x: 0.74, y: 0.72),
      (x: 0.26, y: 0.70),
      (x: 0.22, y: 0.42),
    ],
  ),
  TrazoDibujo(
    id: 2,
    color: '#1A1A1A',
    grosor: 6,
    puntos: [
      (x: 0.38, y: 0.50),
      (x: 0.50, y: 0.42),
      (x: 0.62, y: 0.52),
      (x: 0.50, y: 0.62),
      (x: 0.38, y: 0.50),
    ],
  ),
];

Widget _vista({
  required PartidaDibujo partida,
  required TextEditingController adivinanza,
  required TextEditingController texto,
  required VoidCallback onAdivinar,
  required VoidCallback onEnviarTexto,
  bool puedoDibujar = false,
}) {
  return DibujoPartidaVista(
    nombreSala: 'entra a mi sala',
    partida: partida,
    segundos: 17,
    progreso: 0.72,
    silenciado: false,
    trazos: _trazos,
    trazoActual: const [],
    color: '#1A1A1A',
    grosor: 4,
    colores: const ['#1A1A1A', '#C62828', '#1565C0', '#2E7D32', '#EF6C00', '#6D4C41'],
    puedoDibujar: puedoDibujar,
    adivinanza: adivinanza,
    texto: texto,
    grabando: false,
    segundosGrabados: 0,
    lineas: const <LineaChatPartida>[],
    onSalir: () {},
    onSonido: () {},
    onInicioTrazo: (_) {},
    onMoverTrazo: (_) {},
    onFinTrazo: () {},
    onColor: (_) {},
    onGrosor: (_) {},
    onBorrar: () {},
    onAdivinar: onAdivinar,
    onEnviarTexto: onEnviarTexto,
    onMic: () {},
    onCancelar: () {},
    onEnviarVoz: () {},
    onLobby: () {},
  );
}

void main() {
  testWidgets('La partida de dibujo del invitado muestra pista, lienzo y chat', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final adivinanza = TextEditingController();
    final texto = TextEditingController();
    addTearDown(adivinanza.dispose);
    addTearDown(texto.dispose);
    var adivinanzas = 0;
    var envios = 0;

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.claro,
        home: AeroFondo(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: _vista(
              partida: _partidaInvitado,
              adivinanza: adivinanza,
              texto: texto,
              onAdivinar: () => adivinanzas++,
              onEnviarTexto: () => envios++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('entra a mi sala'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('Ronda 1/6'), findsOneWidget);
    expect(find.text('17s'), findsOneWidget);
    expect(find.text('Pista: _ _ _ _ _  ·  Dibuja jose'), findsOneWidget);
    expect(find.text('Adivina la palabra'), findsOneWidget);
    expect(find.text('jose'), findsOneWidget);
    expect(find.text('ant'), findsOneWidget);
    expect(find.text('dibuja'), findsOneWidget);
    expect(find.text('Chat de partida...'), findsOneWidget);
    expect(find.text('ENVIAR'), findsOneWidget);
    expect(find.byTooltip('Borrar lienzo'), findsNothing);

    await tester.tap(find.byTooltip('Adivinar'));
    await tester.tap(find.text('ENVIAR'));
    expect(adivinanzas, 1);
    expect(envios, 1);
  });

  testWidgets('El dibujante ve la palabra y la paleta', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final adivinanza = TextEditingController();
    final texto = TextEditingController();
    addTearDown(adivinanza.dispose);
    addTearDown(texto.dispose);

    const partida = PartidaDibujo(
      fase: 'dibujo',
      ronda: 1,
      total: 6,
      dibujanteId: 1,
      dibujanteNombre: 'jose',
      soyDibujante: true,
      palabra: 'camara',
      pista: '_ _ _ _ _ _',
      puntos: [
        PuntoDibujo(usuarioId: 1, nombreUsuario: 'jose', puntos: 0, dibuja: true),
        PuntoDibujo(usuarioId: 2, nombreUsuario: 'ant', puntos: 0),
      ],
      ganadores: [],
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.claro,
        home: AeroFondo(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: _vista(
              partida: partida,
              adivinanza: adivinanza,
              texto: texto,
              onAdivinar: () {},
              onEnviarTexto: () {},
              puedoDibujar: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Dibuja: camara'), findsOneWidget);
    expect(find.text('Adivina la palabra'), findsNothing);
    expect(find.byTooltip('Borrar lienzo'), findsOneWidget);
    expect(find.byTooltip('Grosor medio'), findsOneWidget);
  });

  testWidgets('Al terminar, el resultado muestra el empate y vuelve al lobby', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final adivinanza = TextEditingController();
    final texto = TextEditingController();
    addTearDown(adivinanza.dispose);
    addTearDown(texto.dispose);
    var vueltas = 0;

    const partida = PartidaDibujo(
      fase: 'fin',
      ronda: 6,
      total: 6,
      dibujanteId: 1,
      dibujanteNombre: 'jose',
      soyDibujante: false,
      pista: '',
      puntos: [
        PuntoDibujo(usuarioId: 1, nombreUsuario: 'jose', puntos: 2),
        PuntoDibujo(usuarioId: 2, nombreUsuario: 'ant', puntos: 2),
      ],
      ganadores: [1, 2],
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.claro,
        home: AeroFondo(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: DibujoPartidaVista(
              nombreSala: 'mi sala',
              partida: partida,
              segundos: 0,
              progreso: 0,
              silenciado: false,
              trazos: const [],
              trazoActual: const [],
              color: '#1A1A1A',
              grosor: 4,
              colores: const ['#1A1A1A'],
              puedoDibujar: false,
              adivinanza: adivinanza,
              texto: texto,
              grabando: false,
              segundosGrabados: 0,
              lineas: const <LineaChatPartida>[],
              onSalir: () {},
              onSonido: () {},
              onInicioTrazo: (_) {},
              onMoverTrazo: (_) {},
              onFinTrazo: () {},
              onColor: (_) {},
              onGrosor: (_) {},
              onBorrar: () {},
              onAdivinar: () {},
              onEnviarTexto: () {},
              onMic: () {},
              onCancelar: () {},
              onEnviarVoz: () {},
              onLobby: () => vueltas++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('mi sala'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('Resultado final'), findsOneWidget);
    expect(find.text('Empate en el primer puesto.'), findsOneWidget);
    expect(find.text('jose'), findsOneWidget);
    expect(find.text('ant'), findsOneWidget);
    expect(find.text('2 pts'), findsNWidgets(2));
    expect(find.text('Volver al lobby'), findsOneWidget);
    expect(find.text('Chat de partida...'), findsNothing);
    expect(find.text('Ronda 6/6'), findsNothing);

    await tester.tap(find.text('Volver al lobby'));
    expect(vueltas, 1);
  });
}
