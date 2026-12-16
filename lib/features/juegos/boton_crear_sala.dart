import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

/// Acción principal de las listas de salas: pastilla anclada al borde,
/// alineada con el padding de la pantalla.
class BotonCrearSala extends StatelessWidget {
  const BotonCrearSala({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.base,
      ),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Crear sala', textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
