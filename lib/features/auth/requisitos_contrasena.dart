import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

class RequisitosContrasena extends StatelessWidget {
  const RequisitosContrasena({
    super.key,
    required this.contrasena,
    required this.confirmacion,
  });

  final String contrasena;
  final String confirmacion;

  static bool cumple(String contrasena, String confirmacion) {
    return errores(contrasena, confirmacion).isEmpty;
  }

  static Map<String, List<String>> errores(String contrasena, String confirmacion) {
    final deClave = <String>[
      if (!_largo(contrasena)) 'La contraseña debe tener al menos 8 caracteres.',
      if (!_mayusculaYMinuscula(contrasena))
        'La contraseña debe tener al menos una letra mayúscula y una minúscula.',
      if (!_numero(contrasena)) 'La contraseña debe incluir al menos un número (0-9).',
    ];
    return {
      if (deClave.isNotEmpty) 'contrasena': deClave,
      if (!_coinciden(contrasena, confirmacion))
        'contrasena_confirmation': [
          'La confirmación no coincide. Escríbela otra vez igual.',
        ],
    };
  }

  static bool _largo(String valor) => valor.length >= 8;

  static bool _mayusculaYMinuscula(String valor) =>
      RegExp(r'[a-z]').hasMatch(valor) && RegExp(r'[A-Z]').hasMatch(valor);

  static bool _numero(String valor) => RegExp(r'[0-9]').hasMatch(valor);

  static bool _coinciden(String a, String b) => a.isNotEmpty && a == b;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tu contraseña debe:',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: Aero.tinta,
              ),
        ),
        const SizedBox(height: Espacio.sm),
        _Linea(
          ok: _largo(contrasena),
          texto: 'Al menos 8 caracteres',
        ),
        _Linea(
          ok: _mayusculaYMinuscula(contrasena),
          texto: 'Una mayúscula y una minúscula',
        ),
        _Linea(
          ok: _numero(contrasena),
          texto: 'Al menos un número (0-9)',
        ),
        _Linea(
          ok: _coinciden(contrasena, confirmacion),
          texto: 'Las dos contraseñas coinciden',
        ),
      ],
    );
  }
}

class _Linea extends StatelessWidget {
  const _Linea({required this.ok, required this.texto});

  final bool ok;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final color = ok ? Aero.visto : Aero.acento;
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacio.xs),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.radio_button_unchecked_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: Espacio.sm),
          Expanded(
            child: Text(
              texto,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
