import 'package:flutter/material.dart';

/// Cuadrito de nivel de un juego. El código llega del servidor.
class InsigniaJuego extends StatelessWidget {
  const InsigniaJuego({super.key, required this.codigo});

  final String codigo;

  static const _nombres = {
    'novato': 'Novato',
    'aprendiz': 'Aprendiz',
    'competente': 'Competente',
    'avanzado': 'Avanzado',
    'experto': 'Experto',
  };

  @override
  Widget build(BuildContext context) {
    final nombre = _nombres[codigo] ?? 'Novato';
    final fondo = switch (codigo) {
      'aprendiz' => const Color(0xFF2E7D32),
      'competente' => const Color(0xFF1565C0),
      'avanzado' => const Color(0xFFC62828),
      'experto' => const Color(0xFF111111),
      _ => Colors.white,
    };
    final esBlanco = codigo == 'novato' || codigo.isEmpty;
    final tinta = esBlanco ? const Color(0xFF1A1A1A) : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: esBlanco ? const Color(0xFF8A8A8A) : fondo),
      ),
      child: Text(
        nombre,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: tinta),
      ),
    );
  }
}
