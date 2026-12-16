import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

void mostrarError(BuildContext context, Object error) {
  final texto = error is ApiException ? error.detalle : '$error';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          const Icon(IconosMiwi.error, color: Aero.errorSuave),
          const SizedBox(width: Espacio.md),
          Expanded(child: Text(texto)),
        ],
      ),
    ),
  );
}

String? errorCampo(ApiException? error, String campo) {
  if (error == null) {
    return null;
  }
  final lista = error.campoErrores[campo];
  if (lista == null || lista.isEmpty) {
    return null;
  }
  return lista.join('\n');
}

class AppCampo extends StatelessWidget {
  const AppCampo({
    super.key,
    required this.controller,
    required this.etiqueta,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.errorText,
    this.maxLines = 1,
    this.focusNode,
    this.icono,
    this.sufijo,
  });

  final TextEditingController controller;
  final String etiqueta;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? errorText;
  final int maxLines;
  final FocusNode? focusNode;
  final IconData? icono;
  final Widget? sufijo;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: etiqueta,
        prefixIcon: icono == null ? null : Icon(icono),
        suffixIcon: sufijo,
        errorText: errorText,
        errorMaxLines: 4,
      ),
    );
  }
}

class BotonCarga extends StatelessWidget {
  const BotonCarga({
    super.key,
    required this.onPressed,
    required this.texto,
    this.cargando = false,
  });

  final VoidCallback? onPressed;
  final String texto;
  final bool cargando;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: cargando ? null : onPressed,
        child: AnimatedSwitcher(
          duration: Aero.duracion(context, Aero.rapido),
          child: cargando
              ? SizedBox.square(
                  dimension: Aero.icono,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    semanticsLabel: '$texto, cargando',
                  ),
                )
              : Text(texto, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

class AppSelectorCampo extends StatelessWidget {
  const AppSelectorCampo({
    super.key,
    required this.etiqueta,
    required this.texto,
    this.vacio = 'Toca para elegir',
    this.onTap,
  });

  final String etiqueta;
  final String? texto;
  final String vacio;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final elegido = texto != null && texto!.trim().isNotEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: Aero.bordesCampo,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiqueta,
          enabled: onTap != null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                elegido ? texto! : vacio,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: elegido && onTap != null
                      ? Aero.tinta
                      : Aero.secundaria,
                ),
              ),
            ),
            Icon(
              IconosMiwi.desplegar,
              color: onTap == null ? Aero.contorno : Aero.acento,
            ),
          ],
        ),
      ),
    );
  }
}

Future<T?> elegirDeLista<T>({
  required BuildContext context,
  required String titulo,
  required List<T> opciones,
  required String Function(T) etiqueta,
  T? actual,
  bool Function(T, T)? igual,
  bool conBusqueda = false,
}) {
  bool esActual(T opcion, T? seleccionado) {
    if (seleccionado == null) {
      return false;
    }
    return igual?.call(seleccionado, opcion) ?? seleccionado == opcion;
  }

  String sinTildes(String texto) {
    var normalizado = texto.toLowerCase();
    const pares = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    for (final par in pares.entries) {
      normalizado = normalizado.replaceAll(par.key, par.value);
    }
    return normalizado;
  }

  var consulta = '';
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AnimationStyle(
      duration: Aero.duracion(context),
      reverseDuration: Aero.duracion(context, Aero.rapido),
    ),
    builder: (context) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.72,
            child: StatefulBuilder(
              builder: (context, setModal) {
                final filtradas = consulta.trim().isEmpty
                    ? opciones
                    : opciones.where((opcion) {
                        return sinTildes(
                          etiqueta(opcion),
                        ).contains(sinTildes(consulta));
                      }).toList();
                return CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Espacio.lg,
                          Espacio.xs,
                          Espacio.lg,
                          Espacio.base,
                        ),
                        child: Text(
                          titulo,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    if (conBusqueda)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Espacio.base,
                            0,
                            Espacio.base,
                            Espacio.sm,
                          ),
                          child: TextField(
                            autofocus: opciones.length > 12,
                            textInputAction: TextInputAction.search,
                            decoration: const InputDecoration(
                              labelText: 'Buscar',
                              prefixIcon: Icon(IconosMiwi.buscar),
                            ),
                            onChanged: (value) =>
                                setModal(() => consulta = value),
                          ),
                        ),
                      ),
                    if (filtradas.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(Espacio.lg),
                          child: Text(
                            'Sin resultados',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacio.sm,
                        ),
                        sliver: SliverList.builder(
                          itemCount: filtradas.length,
                          itemBuilder: (context, index) {
                            final opcion = filtradas[index];
                            final seleccionado = esActual(opcion, actual);
                            return ListTile(
                              title: Text(etiqueta(opcion)),
                              selected: seleccionado,
                              trailing: seleccionado
                                  ? const Icon(IconosMiwi.seleccionado)
                                  : null,
                              onTap: () => Navigator.pop(context, opcion),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );
}
