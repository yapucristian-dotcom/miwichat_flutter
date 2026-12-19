import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/juegos/barra_voz_partida.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_partida_page.dart';

void main() {
  testWidgets('La partida de relámpago muestra ronda, opciones y marcador', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final texto = TextEditingController();
    addTearDown(texto.dispose);
    var elegida = -1;

    const partida = PartidaRelampago(
      fase: 'pregunta',
      ronda: 2,
      total: 10,
      enunciado: '¿Qué nota musical sigue a Sol?',
      opciones: ['Do', 'Fa', 'Si', 'La'],
      puntos: [
        PuntoRelampago(usuarioId: 1, nombreUsuario: 'jose', puntos: 0),
        PuntoRelampago(usuarioId: 2, nombreUsuario: 'ant', puntos: 0),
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
            body: RelampagoPartidaVista(
              nombreSala: 'holaa',
              partida: partida,
              segundos: 8,
              progreso: 0.66,
              silenciado: false,
              texto: texto,
              grabando: false,
              segundosGrabados: 0,
              lineas: const <LineaChatPartida>[],
              onSalir: () {},
              onSonido: () {},
              onResponder: (indice) => elegida = indice,
              onEnviarTexto: () {},
              onMic: () {},
              onCancelar: () {},
              onEnviarVoz: () {},
              onLobby: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('holaa'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('Ronda 2/10'), findsOneWidget);
    expect(find.text('8s'), findsOneWidget);
    expect(find.text('¿Qué nota musical sigue a Sol?'), findsOneWidget);
    expect(find.text('Do'), findsOneWidget);
    expect(find.text('Fa'), findsOneWidget);
    expect(find.text('Si'), findsOneWidget);
    expect(find.text('La'), findsOneWidget);
    expect(find.text('jose  0'), findsOneWidget);
    expect(find.text('ant  0'), findsOneWidget);
    expect(find.text('MIC'), findsOneWidget);
    expect(find.text('ENVIAR'), findsOneWidget);

    await tester.tap(find.text('Fa'));
    expect(elegida, 1);
  });

  testWidgets('Al terminar, quien ganó ve el resultado y puede volver al lobby', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final texto = TextEditingController();
    addTearDown(texto.dispose);
    var vueltas = 0;

    const partida = PartidaRelampago(
      fase: 'fin',
      ronda: 10,
      total: 10,
      enunciado: '',
      opciones: [],
      puntos: [
        PuntoRelampago(usuarioId: 2, nombreUsuario: 'ant', puntos: 5),
        PuntoRelampago(usuarioId: 1, nombreUsuario: 'jose', puntos: 3),
      ],
      ganadores: [2],
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.claro,
        home: AeroFondo(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: RelampagoPartidaVista(
              nombreSala: 'holaa',
              partida: partida,
              yoId: 2,
              segundos: 0,
              progreso: 0,
              silenciado: false,
              texto: texto,
              grabando: false,
              segundosGrabados: 0,
              lineas: const <LineaChatPartida>[],
              onSalir: () {},
              onSonido: () {},
              onResponder: (_) {},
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

    expect(find.text('¡Ganaste!'), findsOneWidget);
    expect(find.text('Ganó quien más puntos reunió.'), findsOneWidget);
    expect(find.text('ant'), findsOneWidget);
    expect(find.text('jose'), findsOneWidget);
    expect(find.text('5 pts'), findsOneWidget);
    expect(find.text('3 pts'), findsOneWidget);
    expect(find.text('Volver al lobby'), findsOneWidget);
    expect(find.text('Ronda 10/10'), findsNothing);

    await tester.tap(find.text('Volver al lobby'));
    expect(vueltas, 1);
  });

  testWidgets('Al terminar, quien no ganó ve el resultado final', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final texto = TextEditingController();
    addTearDown(texto.dispose);

    const partida = PartidaRelampago(
      fase: 'fin',
      ronda: 10,
      total: 10,
      enunciado: '',
      opciones: [],
      puntos: [
        PuntoRelampago(usuarioId: 2, nombreUsuario: 'ant', puntos: 5),
        PuntoRelampago(usuarioId: 1, nombreUsuario: 'jose', puntos: 3),
      ],
      ganadores: [2],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.claro,
        home: Scaffold(
          body: RelampagoPartidaVista(
            nombreSala: 'holaa',
            partida: partida,
            yoId: 1,
            segundos: 0,
            progreso: 0,
            silenciado: false,
            texto: texto,
            grabando: false,
            segundosGrabados: 0,
            lineas: const <LineaChatPartida>[],
            onSalir: () {},
            onSonido: () {},
            onResponder: (_) {},
            onEnviarTexto: () {},
            onMic: () {},
            onCancelar: () {},
            onEnviarVoz: () {},
            onLobby: () {},
          ),
        ),
      ),
    );

    expect(find.text('Resultado final'), findsOneWidget);
    expect(find.text('¡Ganaste!'), findsNothing);
    expect(find.text('Volver al lobby'), findsOneWidget);
  });
}
