import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

class GaleriaFotos extends StatelessWidget {
  const GaleriaFotos({super.key, required this.fotos});

  final List<Foto> fotos;

  static void abrir(BuildContext context, List<Foto> fotos, {int indice = 0}) {
    if (fotos.isEmpty) {
      return;
    }
    final inicial = indice.clamp(0, fotos.length - 1);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _VisorFotos(fotos: fotos, indiceInicial: inicial),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (fotos.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Fotos', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Espacio.sm),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: fotos.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: Espacio.sm,
            crossAxisSpacing: Espacio.sm,
          ),
          itemBuilder: (context, index) {
            final foto = fotos[index];
            return Semantics(
              button: true,
              label: 'Abrir foto ${index + 1} de ${fotos.length}',
              child: GestureDetector(
                onTap: () => _abrir(context, index),
                child: ClipRRect(
                  borderRadius: Aero.bordesCampo,
                  child: Image.network(
                    foto.miniaturaUrl ?? foto.url,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    errorBuilder: (context, error, stack) => ColoredBox(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      child: const Icon(
                        IconosMiwi.fotoNoDisponible,
                        semanticLabel: 'Foto no disponible',
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  void _abrir(BuildContext context, int indice) {
    GaleriaFotos.abrir(context, fotos, indice: indice);
  }
}

class _VisorFotos extends StatefulWidget {
  const _VisorFotos({required this.fotos, required this.indiceInicial});

  final List<Foto> fotos;
  final int indiceInicial;

  @override
  State<_VisorFotos> createState() => _VisorFotosState();
}

class _VisorFotosState extends State<_VisorFotos> {
  late final PageController _pagina;
  late int _indice;

  @override
  void initState() {
    super.initState();
    _indice = widget.indiceInicial;
    _pagina = PageController(initialPage: widget.indiceInicial);
  }

  @override
  void dispose() {
    _pagina.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        titleTextStyle: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(color: Colors.white),
        title: Text('${_indice + 1} / ${widget.fotos.length}'),
      ),
      body: PageView.builder(
        controller: _pagina,
        itemCount: widget.fotos.length,
        onPageChanged: (value) => setState(() => _indice = value),
        itemBuilder: (context, index) {
          return InteractiveViewer(
            child: Center(
              child: Image.network(
                widget.fotos[index].url,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stack) => const Icon(
                  IconosMiwi.fotoNoDisponible,
                  semanticLabel: 'Foto no disponible',
                  color: Colors.white,
                  size: 64,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
