import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_form.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/logo_miwi.dart';
import 'package:provider/provider.dart';

const _niveles = ['basico', 'intermedio', 'avanzado', 'nativo'];
const _etiquetasNivel = {
  'basico': 'Básico',
  'intermedio': 'Intermedio',
  'avanzado': 'Avanzado',
  'nativo': 'Nativo',
};
const _generos = [
  ('masculino', 'Masculino'),
  ('femenino', 'Femenino'),
  ('no_binario', 'No binario'),
  ('otro', 'Otro'),
  ('prefiero_no_decir', 'Prefiero no decir'),
];
const _titulosPaso = [
  'Tus datos',
  'Dónde estás',
  'Idiomas',
  'Intereses',
  'Tu foto',
];
const _detallesPaso = [
  'El nombre y la fecha de nacimiento son obligatorios. Solo mayores de 18 años.',
  'Elige el país y la ciudad que quieres mostrar en tu perfil.',
  'Elige idiomas y su nivel. Marca uno como principal.',
  'Elige al menos un interés para que te encuentren con más facilidad.',
  'Sube una foto. Es el último paso para aparecer en Descubrir.',
];

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int _paso = 0;
  bool _cargando = true;
  bool _guardando = false;
  bool _falloPrecarga = false;
  String? _error;

  final _nombre = TextEditingController();
  final _biografia = TextEditingController();
  DateTime? _nacimiento;
  String? _genero;
  CatalogoItem? _pais;
  CatalogoItem? _ciudad;
  List<CatalogoItem> _paises = [];
  List<CatalogoItem> _ciudades = [];
  List<CatalogoItem> _idiomasCat = [];
  List<CatalogoItem> _interesesCat = [];
  final Map<int, String> _idiomasElegidos = {};
  int? _idiomaPrincipal;
  final Set<int> _interesesElegidos = {};
  String? _fotoRuta;

  @override
  void initState() {
    super.initState();
    _precargar();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _biografia.dispose();
    super.dispose();
  }

  Future<void> _precargar() async {
    final api = context.read<SessionController>().api;
    try {
      final paises = await api.paises();
      final idiomas = await api.idiomas();
      final intereses = await api.intereses();
      if (!mounted) {
        return;
      }
      setState(() {
        _paises = paises;
        _idiomasCat = idiomas;
        _interesesCat = intereses;
        _falloPrecarga = false;
        _error = null;
        _cargando = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.detalle;
        _falloPrecarga = true;
        _cargando = false;
      });
    }
  }

  Future<void> _reintentarPrecarga() async {
    setState(() {
      _cargando = true;
      _error = null;
      _falloPrecarga = false;
    });
    await _precargar();
  }

  Future<void> _cargarCiudades(CatalogoItem pais) async {
    try {
      final ciudades = await context.read<SessionController>().api.ciudades(
        pais.id,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _pais = pais;
        _ciudades = ciudades;
        _ciudad = null;
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.detalle);
      }
    }
  }

  Future<void> _siguiente() async {
    setState(() {
      _error = null;
      _guardando = true;
    });
    final sesion = context.read<SessionController>();
    try {
      if (_paso == 0) {
        if (_nombre.text.trim().length < 2 || _nacimiento == null) {
          throw const ApiException(
            'Nombre y fecha de nacimiento son obligatorios.',
          );
        }
        if (_esMenorDeEdad(_nacimiento!)) {
          throw const ApiException(
            'Debes tener al menos 18 años para registrarte.',
          );
        }
        await sesion.api.actualizarPerfil({
          'nombre_mostrar': _nombre.text.trim(),
          'fecha_nacimiento': _nacimiento!.toIso8601String().split('T').first,
          if (_genero != null) 'genero': _genero,
          if (_biografia.text.trim().isNotEmpty)
            'biografia': _biografia.text.trim(),
        });
      } else if (_paso == 1) {
        if (_pais == null || _ciudad == null) {
          throw const ApiException('Elige un país y una ciudad.');
        }
        await sesion.api.actualizarPerfil({
          'pais_id': _pais!.id,
          'ciudad_id': _ciudad!.id,
        });
      } else if (_paso == 2) {
        if (_idiomasElegidos.isEmpty) {
          throw const ApiException('Elige al menos un idioma.');
        }
        final lista = _idiomasElegidos.entries
            .map(
              (e) => {
                'idioma_id': e.key,
                'nivel': e.value,
                'es_principal':
                    e.key == (_idiomaPrincipal ?? _idiomasElegidos.keys.first),
              },
            )
            .toList();
        await sesion.api.actualizarIdiomas(lista);
      } else if (_paso == 3) {
        if (_interesesElegidos.isEmpty) {
          throw const ApiException('Elige al menos un interés.');
        }
        await sesion.api.actualizarIntereses(_interesesElegidos.toList());
      } else {
        if (_fotoRuta == null) {
          throw const ApiException(
            'Sube al menos una foto para completar el perfil.',
          );
        }
        await sesion.api.subirFotoPerfil(_fotoRuta!);
        await sesion.refrescarUsuario();
        return;
      }
      if (mounted) {
        setState(() => _paso += 1);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.detalle);
      }
    } finally {
      if (mounted) {
        setState(() => _guardando = false);
      }
    }
  }

  void _atras() {
    if (_paso <= 0 || _guardando) {
      return;
    }
    setState(() {
      _error = null;
      _paso -= 1;
    });
  }

  Future<void> _elegirFoto() async {
    final archivo = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (archivo != null && mounted) {
      setState(() => _fotoRuta = archivo.path);
    }
  }

  bool _esMenorDeEdad(DateTime nacimiento) {
    final ahora = DateTime.now();
    final limite = DateTime(ahora.year - 18, ahora.month, ahora.day);
    return nacimiento.isAfter(limite);
  }

  String _fechaVisible(DateTime fecha) {
    final dia = fecha.day.toString().padLeft(2, '0');
    final mes = fecha.month.toString().padLeft(2, '0');
    return '$dia/$mes/${fecha.year}';
  }

  Future<void> _elegirNacimiento() async {
    final ahora = DateTime.now();
    final minEdad = DateTime(ahora.year - 18, ahora.month, ahora.day);
    final fecha = await showDatePicker(
      context: context,
      helpText: 'Debes ser mayor de 18 años',
      firstDate: DateTime(1920),
      lastDate: minEdad,
      initialDate: _nacimiento ?? DateTime(ahora.year - 20),
    );
    if (fecha != null && mounted) {
      setState(() => _nacimiento = fecha);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(
        body: SafeArea(
          child: EstadoCarga(mensaje: 'Preparando tu perfil…'),
        ),
      );
    }
    if (_falloPrecarga) {
      return Scaffold(
        body: SafeArea(
          child: EstadoError(
            mensaje: _error ?? 'No se pudieron cargar los datos del perfil.',
            onReintentar: _reintentarPrecarga,
          ),
        ),
      );
    }
    final textos = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _atras();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: _paso > 0
              ? IconButton(
                  onPressed: _guardando ? null : _atras,
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Atrás',
                )
              : null,
          title: Text('Completa tu perfil (${_paso + 1}/5)'),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, area) {
              final margen = area.maxWidth < 360 ? Espacio.md : Espacio.lg;
              return ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  margen,
                  Espacio.sm,
                  margen,
                  Espacio.lg,
                ),
                children: [
                  const Center(child: LogoMiwi(alto: 56)),
                  const SizedBox(height: Espacio.base),
                  Semantics(
                    label: 'Paso ${_paso + 1} de 5',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Aero.radioCampo),
                      child: LinearProgressIndicator(
                        value: (_paso + 1) / 5,
                        minHeight: 8,
                      ),
                    ),
                  ),
                  const SizedBox(height: Espacio.lg),
                  Cristal(
                    padding: const EdgeInsets.all(Espacio.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            _titulosPaso[_paso],
                            style: textos.headlineSmall,
                          ),
                        ),
                        const SizedBox(height: Espacio.sm),
                        Text(
                          _detallesPaso[_paso],
                          style: textos.bodyMedium?.copyWith(
                            color: Aero.secundaria,
                          ),
                        ),
                        const SizedBox(height: Espacio.lg),
                        if (_paso == 0) ..._datos(),
                        if (_paso == 1) ..._lugar(),
                        if (_paso == 2) ..._idiomas(),
                        if (_paso == 3) ..._intereses(),
                        if (_paso == 4) ..._foto(),
                        if (_error != null) ...[
                          const SizedBox(height: Espacio.md),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              style: textos.bodyMedium?.copyWith(
                                color: Aero.error,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: Espacio.lg),
                        Row(
                          children: [
                            if (_paso > 0) ...[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _guardando ? null : _atras,
                                  child: const Text('Atrás'),
                                ),
                              ),
                              const SizedBox(width: Espacio.md),
                            ],
                            Expanded(
                              child: BotonCarga(
                                onPressed: _siguiente,
                                texto: _paso == 4 ? 'Terminar' : 'Continuar',
                                cargando: _guardando,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _datos() {
    return [
      AppCampo(
        controller: _nombre,
        etiqueta: 'Nombre a mostrar',
        icono: Icons.badge_outlined,
        textInputAction: TextInputAction.next,
      ),
      const SizedBox(height: Espacio.md),
      AppSelectorCampo(
        etiqueta: 'Fecha de nacimiento',
        texto: _nacimiento == null ? null : _fechaVisible(_nacimiento!),
        vacio: 'Solo mayores de 18 años',
        onTap: _elegirNacimiento,
      ),
      const SizedBox(height: Espacio.md),
      AppSelectorCampo(
        etiqueta: 'Género (opcional)',
        texto: _generos
            .where((item) => item.$1 == _genero)
            .map((item) => item.$2)
            .firstOrNull,
        vacio: 'Toca para elegir',
        onTap: () async {
          final elegido = await elegirDeLista<(String, String)>(
            context: context,
            titulo: 'Género',
            opciones: _generos,
            etiqueta: (item) => item.$2,
            actual: _generos.where((item) => item.$1 == _genero).firstOrNull,
            igual: (a, b) => a.$1 == b.$1,
          );
          if (elegido != null) {
            setState(() => _genero = elegido.$1);
          }
        },
      ),
      const SizedBox(height: Espacio.md),
      AppCampo(
        controller: _biografia,
        etiqueta: 'Biografía (opcional)',
        maxLines: 3,
      ),
    ];
  }

  List<Widget> _lugar() {
    return [
      AppSelectorCampo(
        etiqueta: 'País',
        texto: _pais == null ? null : '${_pais!.emoji ?? ''} ${_pais!.nombre}'.trim(),
        onTap: _paises.isEmpty
            ? null
            : () async {
                final elegido = await elegirDeLista<CatalogoItem>(
                  context: context,
                  titulo: 'País',
                  opciones: _paises,
                  etiqueta: (pais) =>
                      '${pais.emoji ?? ''} ${pais.nombre}'.trim(),
                  actual: _pais,
                  igual: (a, b) => a.id == b.id,
                  conBusqueda: true,
                );
                if (elegido != null) {
                  await _cargarCiudades(elegido);
                }
              },
      ),
      const SizedBox(height: Espacio.base),
      AppSelectorCampo(
        etiqueta: 'Ciudad',
        texto: _ciudad?.nombre,
        vacio: _pais == null ? 'Elige un país primero' : 'Toca para elegir',
        onTap: _pais == null || _ciudades.isEmpty
            ? null
            : () async {
                final elegido = await elegirDeLista<CatalogoItem>(
                  context: context,
                  titulo: 'Ciudad',
                  opciones: _ciudades,
                  etiqueta: (ciudad) => ciudad.nombre,
                  actual: _ciudad,
                  igual: (a, b) => a.id == b.id,
                  conBusqueda: true,
                );
                if (elegido != null) {
                  setState(() => _ciudad = elegido);
                }
              },
      ),
    ];
  }

  List<Widget> _idiomas() {
    return [
      Wrap(
        spacing: Espacio.sm,
        runSpacing: Espacio.sm,
        children: [
          for (final idioma in _idiomasCat)
            FilterChip(
              label: Text(idioma.nombre),
              selected: _idiomasElegidos.containsKey(idioma.id),
              onSelected: (sel) {
                setState(() {
                  if (sel) {
                    _idiomasElegidos[idioma.id] = 'intermedio';
                    _idiomaPrincipal ??= idioma.id;
                  } else {
                    _idiomasElegidos.remove(idioma.id);
                    if (_idiomaPrincipal == idioma.id) {
                      _idiomaPrincipal = _idiomasElegidos.isEmpty
                          ? null
                          : _idiomasElegidos.keys.first;
                    }
                  }
                });
              },
            ),
        ],
      ),
      for (final entrada in _idiomasElegidos.entries) ...[
        const SizedBox(height: Espacio.sm),
        Material(
          color: Aero.naranjaSuave,
          borderRadius: Aero.bordesCampo,
          child: ListTile(
            title: Text(
              _idiomasCat.firstWhere((i) => i.id == entrada.key).nombre,
            ),
            subtitle: Text(_etiquetasNivel[entrada.value] ?? entrada.value),
            onTap: () async {
              final nivel = await elegirDeLista<String>(
                context: context,
                titulo: 'Nivel',
                opciones: _niveles,
                etiqueta: (item) => _etiquetasNivel[item] ?? item,
                actual: entrada.value,
              );
              if (nivel != null) {
                setState(() => _idiomasElegidos[entrada.key] = nivel);
              }
            },
            trailing: IconButton(
              tooltip: entrada.key == _idiomaPrincipal
                  ? 'Idioma principal'
                  : 'Marcar como idioma principal',
              icon: Icon(
                entrada.key == _idiomaPrincipal
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
              ),
              onPressed: () => setState(() => _idiomaPrincipal = entrada.key),
            ),
          ),
        ),
      ],
    ];
  }

  List<Widget> _intereses() {
    return [
      Wrap(
        spacing: Espacio.sm,
        runSpacing: Espacio.sm,
        children: [
          for (final interes in _interesesCat)
            FilterChip(
              label: Text('${interes.emoji ?? ''} ${interes.nombre}'.trim()),
              selected: _interesesElegidos.contains(interes.id),
              onSelected: (sel) {
                setState(() {
                  if (sel) {
                    _interesesElegidos.add(interes.id);
                  } else {
                    _interesesElegidos.remove(interes.id);
                  }
                });
              },
            ),
        ],
      ),
    ];
  }

  List<Widget> _foto() {
    return [
      if (_fotoRuta != null) ...[
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Aero.radioPanel),
            child: Image.file(
              File(_fotoRuta!),
              height: 220,
              width: 220,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => const SizedBox(
                height: 220,
                width: 220,
                child: Center(
                  child: Icon(IconosMiwi.fotoNoDisponible, size: 48),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Espacio.base),
      ],
      OutlinedButton.icon(
        onPressed: _elegirFoto,
        icon: const Icon(Icons.photo_outlined),
        label: Text(_fotoRuta == null ? 'Elegir foto' : 'Cambiar foto'),
      ),
    ];
  }
}
