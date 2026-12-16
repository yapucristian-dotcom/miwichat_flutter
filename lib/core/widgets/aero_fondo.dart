import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

class AeroFondo extends StatelessWidget {
  const AeroFondo({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: Aero.fondo),
      child: child,
    );
  }
}

class Cristal extends StatelessWidget {
  const Cristal({super.key, required this.child, this.padding, this.margin});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: Aero.cristalCaja,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: Aero.bordes,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: padding ?? const EdgeInsets.all(Espacio.base),
            child: child,
          ),
        ),
      ),
    );
  }
}
