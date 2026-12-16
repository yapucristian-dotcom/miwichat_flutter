import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';

class EstadoCarga extends StatelessWidget {
  const EstadoCarga({super.key, this.mensaje = 'Cargando...'});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return _MarcoEstado(
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox.square(
              dimension: Espacio.xl,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(height: Espacio.base),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class EstadoVacio extends StatelessWidget {
  const EstadoVacio({
    super.key,
    required this.titulo,
    this.detalle,
    this.accion,
    this.textoAccion,
    this.icono = IconosMiwi.vacio,
  });

  final String titulo;
  final String? detalle;
  final VoidCallback? accion;
  final String? textoAccion;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return _MensajeEstado(
      titulo: titulo,
      detalle: detalle,
      icono: icono,
      accion: accion,
      textoAccion: textoAccion ?? 'Reintentar',
    );
  }
}

class _MensajeEstado extends StatelessWidget {
  const _MensajeEstado({
    required this.titulo,
    required this.detalle,
    required this.icono,
    required this.accion,
    required this.textoAccion,
    this.esError = false,
  });

  final String titulo;
  final String? detalle;
  final IconData icono;
  final VoidCallback? accion;
  final String textoAccion;
  final bool esError;

  @override
  Widget build(BuildContext context) {
    final tipografia = Theme.of(context).textTheme;
    return _MarcoEstado(
      child: Cristal(
        padding: const EdgeInsets.all(Espacio.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: esError ? Aero.errorSuave : Aero.cielo,
              ),
              child: Padding(
                padding: const EdgeInsets.all(Espacio.base),
                child: Icon(
                  icono,
                  size: Espacio.xl,
                  color: esError ? Aero.error : Aero.tinta,
                ),
              ),
            ),
            const SizedBox(height: Espacio.base),
            Semantics(
              header: true,
              liveRegion: esError,
              child: Text(
                titulo,
                textAlign: TextAlign.center,
                style: tipografia.titleMedium,
              ),
            ),
            if (detalle != null) ...[
              const SizedBox(height: Espacio.sm),
              Text(
                detalle!,
                textAlign: TextAlign.center,
                style: tipografia.bodyMedium?.copyWith(color: Aero.secundaria),
              ),
            ],
            if (accion != null) ...[
              const SizedBox(height: Espacio.lg),
              FilledButton(
                onPressed: accion,
                child: Text(textoAccion, textAlign: TextAlign.center),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class EstadoError extends StatelessWidget {
  const EstadoError({super.key, required this.mensaje, this.onReintentar});

  final String mensaje;
  final VoidCallback? onReintentar;

  @override
  Widget build(BuildContext context) {
    return _MensajeEstado(
      esError: true,
      icono: IconosMiwi.error,
      titulo: 'No se pudo cargar',
      detalle: mensaje,
      accion: onReintentar,
      textoAccion: 'Reintentar',
    );
  }
}

/// Centra el contenido cuando cabe y mantiene la acción accesible al abrir
/// el teclado o aumentar el texto, incluso dentro de una lista existente.
class _MarcoEstado extends StatelessWidget {
  const _MarcoEstado({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(Espacio.base),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            curve: Curves.easeOut,
            duration: Aero.duracion(context),
            builder: (context, valor, child) => Opacity(
              opacity: valor,
              child: Transform.translate(
                offset: Offset(0, Espacio.sm * (1 - valor)),
                child: child,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
