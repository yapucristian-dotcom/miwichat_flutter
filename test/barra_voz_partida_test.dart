import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/juegos/barra_voz_partida.dart';

void main() {
  testWidgets('MIC cabe en la misma fila y grabar no la hace mas alta', (tester) async {
    final texto = TextEditingController();
    addTearDown(texto.dispose);

    Future<void> bombear({required bool grabando}) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: BarraVozPartida(
                controller: texto,
                grabando: grabando,
                segundos: 3,
                lineas: const [
                  LineaChatPartida(nombre: 'Ana', texto: 'hola'),
                ],
                onEnviarTexto: () {},
                onMic: () {},
                onCancelar: () {},
                onEnviarVoz: () {},
              ),
            ),
          ),
        ),
      );
    }

    await bombear(grabando: false);
    expect(find.text('MIC'), findsOneWidget);
    expect(find.text('ENVIAR'), findsOneWidget);
    final quieta = tester.getSize(find.byType(BarraVozPartida)).height;

    await bombear(grabando: true);
    expect(find.text('MIC'), findsNothing);
    expect(find.text('0:03 / 0:07'), findsOneWidget);
    expect(find.text('X'), findsOneWidget);
    expect(tester.getSize(find.byType(BarraVozPartida)).height, quieta);
  });
}
