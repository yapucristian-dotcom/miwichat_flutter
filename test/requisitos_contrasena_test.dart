import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/auth/requisitos_contrasena.dart';

void main() {
  test('Una clave débil lista todo lo que falta', () {
    final errores = RequisitosContrasena.errores('hola', 'adios');

    expect(errores['contrasena'], contains('La contraseña debe tener al menos 8 caracteres.'));
    expect(
      errores['contrasena'],
      contains('La contraseña debe tener al menos una letra mayúscula y una minúscula.'),
    );
    expect(
      errores['contrasena'],
      contains('La contraseña debe incluir al menos un número (0-9).'),
    );
    expect(
      errores['contrasena_confirmation'],
      contains('La confirmación no coincide. Escríbela otra vez igual.'),
    );
    expect(RequisitosContrasena.cumple('Password1', 'Password1'), isTrue);
  });

  testWidgets('La lista marca en verde lo que ya cumple', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RequisitosContrasena(
            contrasena: 'Password1',
            confirmacion: 'Password1',
          ),
        ),
      ),
    );

    expect(find.text('Tu contraseña debe:'), findsOneWidget);
    expect(find.text('Al menos 8 caracteres'), findsOneWidget);
    expect(find.text('Una mayúscula y una minúscula'), findsOneWidget);
    expect(find.text('Al menos un número (0-9)'), findsOneWidget);
    expect(find.text('Las dos contraseñas coinciden'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsNWidgets(4));
  });
}
