import 'package:flutter/material.dart';

class LogoMiwi extends StatelessWidget {
  const LogoMiwi({super.key, this.alto = 72});

  final double alto;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/branding/logo_miwi.png',
      semanticLabel: 'MIWI',
      height: alto,
      filterQuality: FilterQuality.high,
      fit: BoxFit.contain,
    );
  }
}
