import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/theme/app_theme.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_partida_page.dart';

void main() {
  testWidgets('El reto de foto ofrece cámara y galería', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var camara = 0;
    var galeria = 0;

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.claro,
        home: AeroFondo(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: const SizedBox.expand(),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: BarraFotoVerdad(
                  ocupado: false,
                  onCamara: () => camara++,
                  onGaleria: () => galeria++,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Toma o elige una foto'), findsOneWidget);
    expect(find.text('Tomar tu respuesta'), findsOneWidget);
    expect(find.text('Elegir de la galería'), findsOneWidget);

    await tester.tap(find.text('Tomar tu respuesta'));
    await tester.tap(find.text('Elegir de la galería'));
    expect(camara, 1);
    expect(galeria, 1);
  });
}
