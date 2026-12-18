import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_resultado_dialog.dart';

void main() {
  testWidgets('La tarjeta de victoria muestra el marcador y vuelve a la sala', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var cierres = 0;
    var jugar = 0;
    var salir = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () {
                  showDialog<void>(
                    context: context,
                    builder: (_) => CrazycatResultadoDialog(
                      titulo: '¡VICTORIA!',
                      subtitulo: 'Ganó el equipo azul',
                      colorEquipo: const Color(0xFF3D8BFF),
                      mvp: 'cristian147',
                      oro: 31,
                      xp: 63,
                      nivel: 1,
                      progreso: 0.63,
                      faltaXp: 37,
                      alCerrar: () => cierres++,
                      alVolverAJugar: () => jugar++,
                      alSalir: () => salir++,
                      filas: const [
                        FilaResultado(
                          nombre: 'cristian147',
                          equipo: 1,
                          dano: 319,
                          aciertos: 5,
                          disparos: 8,
                          oro: 31,
                          xp: 63,
                          mvp: true,
                        ),
                        FilaResultado(
                          nombre: 'jose',
                          equipo: 0,
                          dano: 211,
                          aciertos: 2,
                          disparos: 7,
                          oro: 21,
                          xp: 42,
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('¡VICTORIA!'), findsOneWidget);
    expect(find.text('Ganó el equipo azul'), findsOneWidget);
    expect(find.text('MVP cristian147'), findsOneWidget);
    expect(find.text('5/8'), findsOneWidget);
    expect(find.text('319'), findsOneWidget);
    expect(find.text('Siguiente nivel en: 37 xp'), findsOneWidget);
    expect(find.text('El servidor guarda estos números al cerrar la partida.'), findsOneWidget);

    await tester.tap(find.text('Volver a jugar'));
    await tester.pump();
    expect(jugar, 1);
    expect(salir, 0);
    expect(cierres, 0);

    await tester.tap(find.text('Salir a la sala'));
    await tester.pump();
    expect(jugar, 1);
    expect(salir, 1);
    expect(cierres, 0);
  });
}
