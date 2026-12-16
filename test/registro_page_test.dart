import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/auth/registro_page.dart';

void main() {
  testWidgets('los requisitos de contraseña solo salen al escribirla', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RegistroPage()));

    expect(find.text('Crear cuenta'), findsOneWidget);
    expect(find.text('Tu contraseña debe:'), findsNothing);
    expect(find.text('Al menos 8 caracteres'), findsNothing);

    await tester.tap(find.widgetWithText(TextField, 'Contraseña'));
    await tester.pump();

    expect(find.text('Tu contraseña debe:'), findsOneWidget);
    expect(find.text('Al menos 8 caracteres'), findsOneWidget);
    expect(find.text('Una mayúscula y una minúscula'), findsOneWidget);
    expect(find.text('Al menos un número (0-9)'), findsOneWidget);
    expect(find.text('Las dos contraseñas coinciden'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextField, 'Nombre de usuario'));
    await tester.pump();

    expect(find.text('Tu contraseña debe:'), findsNothing);
  });
}
