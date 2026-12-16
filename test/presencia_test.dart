import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/utils/presencia.dart';

void main() {
  test('En línea tiene prioridad sobre la última conexión', () {
    expect(
      etiquetaPresenciaDe(
        online: true,
        ultimoVistoAt: '2026-08-30T12:00:00Z',
      ),
      'En línea',
    );
  });

  test('Formatea la última conexión en español', () {
    final ahora = DateTime(2026, 8, 31, 15, 30);

    expect(
      etiquetaPresenciaDe(
        online: false,
        ultimoVistoAt: ahora.subtract(const Duration(minutes: 4)).toIso8601String(),
        ahora: ahora,
      ),
      'Último visto hace 4 min',
    );
    expect(
      etiquetaPresenciaDe(
        online: false,
        ultimoVistoAt: DateTime(2026, 8, 31, 10, 5).toIso8601String(),
        ahora: ahora,
      ),
      'Último visto hoy a las 10:05',
    );
    expect(
      etiquetaPresenciaDe(
        online: false,
        ultimoVistoAt: DateTime(2026, 8, 20, 9, 0).toIso8601String(),
        ahora: ahora,
      ),
      'Último visto 20/08/2026 09:00',
    );
  });
}
