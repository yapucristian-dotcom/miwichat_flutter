import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/insignia_juego.dart';

Future<String?> pedirNombreSala(
  BuildContext context, {
  required String hint,
  int maxLength = 80,
  int minimo = 3,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => DialogoNombreSala(
      hint: hint,
      maxLength: maxLength,
      minimo: minimo,
    ),
  );
}

class DialogoNombreSala extends StatefulWidget {
  const DialogoNombreSala({
    super.key,
    required this.hint,
    this.maxLength = 80,
    this.minimo = 3,
  });

  final String hint;
  final int maxLength;
  final int minimo;

  @override
  State<DialogoNombreSala> createState() => _DialogoNombreSalaState();
}

class _DialogoNombreSalaState extends State<DialogoNombreSala> {
  final _nombre = TextEditingController();

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _crear() {
    final texto = _nombre.text.trim();
    if (texto.length < widget.minimo) {
      return;
    }
    Navigator.of(context).pop(texto);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva sala'),
      content: TextField(
        controller: _nombre,
        autofocus: true,
        maxLength: widget.maxLength,
        decoration: InputDecoration(labelText: 'Nombre', hintText: widget.hint),
        onSubmitted: (_) => _crear(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _crear, child: const Text('Crear')),
      ],
    );
  }
}

class SalasVacias extends StatelessWidget {
  const SalasVacias({super.key});

  @override
  Widget build(BuildContext context) {
    return Cristal(
      child: Text(
        'No hay salas. Crea una para empezar.',
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
      ),
    );
  }
}

class TarjetaSalaJuego extends StatelessWidget {
  const TarjetaSalaJuego({
    super.key,
    required this.nombre,
    required this.detalle,
    required this.accion,
    required this.icono,
    required this.onTap,
  });

  final String nombre;
  final String detalle;
  final String accion;
  final IconData icono;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Cristal(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Espacio.base),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: Aero.naranjaSuave,
                child: Icon(icono, color: Aero.tinta),
              ),
              const SizedBox(width: Espacio.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: Espacio.xs),
                    Text(
                      detalle,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: Aero.secundaria),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Espacio.sm),
              Text(
                accion,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: Aero.acento),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FilaJugadorSala extends StatelessWidget {
  const FilaJugadorSala({
    super.key,
    required this.nombre,
    required this.fotoUrl,
    required this.insignia,
    required this.esAnfitrion,
    this.detalle,
  });

  final String nombre;
  final String? fotoUrl;
  final String insignia;
  final bool esAnfitrion;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacio.sm),
      child: Row(
        children: [
          UserAvatar(url: fotoUrl, nombre: nombre, radio: 16),
          const SizedBox(width: Espacio.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nombre,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: Espacio.xs),
                Wrap(
                  spacing: Espacio.sm,
                  runSpacing: Espacio.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InsigniaJuego(codigo: insignia),
                    if (esAnfitrion)
                      Text(
                        'Anfitrión',
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: Aero.acento),
                      ),
                    if (detalle != null)
                      Text(
                        detalle!,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: Aero.secundaria),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FilaRankingJuego extends StatelessWidget {
  const FilaRankingJuego({
    super.key,
    required this.puesto,
    required this.nombre,
    required this.fotoUrl,
    required this.puntos,
  });

  final int puesto;
  final String nombre;
  final String? fotoUrl;
  final int puntos;

  @override
  Widget build(BuildContext context) {
    return Cristal(
      padding: const EdgeInsets.all(Espacio.md),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$puesto',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          UserAvatar(url: fotoUrl, nombre: nombre, radio: 18),
          const SizedBox(width: Espacio.sm),
          Expanded(
            child: Text(
              nombre,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          Text(
            '$puntos pts',
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: Aero.acento),
          ),
        ],
      ),
    );
  }
}
