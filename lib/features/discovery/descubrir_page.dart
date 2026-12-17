import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/notifications/notifications_inbox_controller.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/galeria_fotos.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:provider/provider.dart';

const _generosFiltro = [
  (null, 'Todos'),
  ('masculino', 'Masculino'),
  ('femenino', 'Femenino'),
  ('no_binario', 'No binario'),
  ('otro', 'Otro'),
  ('prefiero_no_decir', 'Prefiero no decir'),
];

class DescubrirPage extends StatefulWidget {
  const DescubrirPage({super.key});

  @override
  State<DescubrirPage> createState() => _DescubrirPageState();
}

class _DescubrirPageState extends State<DescubrirPage> {
  bool _cargando = true;
  bool _buscandoAleatorio = false;
  String? _error;
  List<Usuario> _usuarios = [];
  List<CatalogoItem> _paises = [];
  List<CatalogoItem> _idiomas = [];
  List<CatalogoItem> _intereses = [];
  int? _paisId;
  String? _genero;
  int? _idiomaId;
  int? _interesId;
  bool _soloOnline = true;
  bool _sugeridos = false;
  RangeValues _edad = const RangeValues(18, 60);

  @override
  void initState() {
    super.initState();
    _paisId = context.read<SessionController>().usuario?.perfil.pais?.id;
    _preparar();
  }

  Future<void> _preparar() async {
    await _cargarCatalogos();
    if (!mounted) {
      return;
    }
    _asegurarPais();
    await _buscar();
  }

  void _asegurarPais() {
    if (_paises.isEmpty) {
      return;
    }
    final ids = {for (final pais in _paises) pais.id};
    if (_paisId == null || !ids.contains(_paisId)) {
      setState(() => _paisId = _paises.first.id);
    }
  }

  Future<void> _cargarCatalogos() async {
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
        _idiomas = idiomas;
        _intereses = intereses;
      });
    } catch (_) {}
  }

  Future<void> _buscar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final api = context.read<SessionController>().api;
      final usuarios = _sugeridos
          ? await api.matching()
          : await api.descubrir({
              if (_paisId != null) 'pais_id': _paisId,
              if (_genero != null) 'genero': _genero,
              if (_idiomaId != null) 'idioma_id': _idiomaId,
              if (_interesId != null) 'interes_id': _interesId,
              if (_soloOnline) 'online': true,
              'edad_min': _edad.start.round(),
              'edad_max': _edad.end.round(),
            });
      if (!mounted) {
        return;
      }
      setState(() {
        _usuarios = usuarios;
        _cargando = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _filtros() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModal) {
            final alto = MediaQuery.sizeOf(context).height * 0.86;
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: SizedBox(
                height: alto,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    Espacio.lg,
                    Espacio.sm,
                    Espacio.lg,
                    Espacio.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                    Text(
                      'Filtros',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: Espacio.base),
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue:
                          _paisId != null &&
                              _paises.any((pais) => pais.id == _paisId)
                          ? _paisId
                          : null,
                      dropdownColor: Aero.blanco,
                      decoration: const InputDecoration(labelText: 'País'),
                      items: [
                        for (final pais in _paises)
                          DropdownMenuItem(
                            value: pais.id,
                            child: Text(pais.nombre),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setModal(() => _paisId = value);
                        }
                      },
                    ),
                    const SizedBox(height: Espacio.md),
                    DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: _genero,
                      dropdownColor: Aero.blanco,
                      decoration: const InputDecoration(labelText: 'Género'),
                      items: [
                        for (final item in _generosFiltro)
                          DropdownMenuItem(
                            value: item.$1,
                            child: Text(item.$2),
                          ),
                      ],
                      onChanged: (value) => setModal(() => _genero = value),
                    ),
                    const SizedBox(height: Espacio.md),
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: _idiomaId,
                      dropdownColor: Aero.blanco,
                      decoration: const InputDecoration(labelText: 'Idioma'),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Todos'),
                        ),
                        for (final idioma in _idiomas)
                          DropdownMenuItem(
                            value: idioma.id,
                            child: Text(idioma.nombre),
                          ),
                      ],
                      onChanged: (value) => setModal(() => _idiomaId = value),
                    ),
                    const SizedBox(height: Espacio.md),
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: _interesId,
                      dropdownColor: Aero.blanco,
                      decoration: const InputDecoration(labelText: 'Interés'),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Todos'),
                        ),
                        for (final interes in _intereses)
                          DropdownMenuItem(
                            value: interes.id,
                            child: Text(interes.nombre),
                          ),
                      ],
                      onChanged: (value) => setModal(() => _interesId = value),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Solo en línea'),
                      subtitle: const Text(
                        'Por defecto se muestran quienes están conectados.',
                      ),
                      value: _soloOnline,
                      onChanged: (value) => setModal(() => _soloOnline = value),
                    ),
                    Text('Edad: ${_edad.start.round()} – ${_edad.end.round()}'),
                    RangeSlider(
                      values: _edad,
                      min: 18,
                      max: 80,
                      divisions: 62,
                      onChanged: (value) => setModal(() => _edad = value),
                    ),
                    FilledButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _buscar();
                      },
                      child: const Text('Aplicar'),
                    ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _chatAleatorio() async {
    if (_buscandoAleatorio) {
      return;
    }
    setState(() => _buscandoAleatorio = true);
    try {
      final chat = await context.read<SessionController>().api.chatAleatorio(
        genero: _genero,
      );
      if (!mounted) {
        return;
      }
      context.push('/chat/${chat.id}');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) {
        setState(() => _buscandoAleatorio = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_sugeridos ? 'Sugeridos' : 'Personas cerca de ti'),
        actions: [
          _accion(
            tooltip: 'Notificaciones',
            onPressed: () {
              context.read<NotificationsInboxController>().marcarTodasLeidas();
              context.push('/notificaciones');
            },
            icon: _iconoAvisos(context),
          ),
          _accion(
            tooltip: 'Filtros',
            onPressed: _filtros,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          _acciones(),
          Expanded(child: _cuerpo()),
        ],
      ),
    );
  }

  Widget _acciones() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacio.sm,
        0,
        Espacio.sm,
        Espacio.sm,
      ),
      child: Row(
        children: [
          _accion(
            tooltip: 'Chat aleatorio',
            onPressed: _buscandoAleatorio ? null : _chatAleatorio,
            icon: _buscandoAleatorio
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.shuffle_rounded),
          ),
          _accion(
            tooltip: 'Sugeridos',
            seleccionado: _sugeridos,
            onPressed: () {
              setState(() => _sugeridos = !_sugeridos);
              _buscar();
            },
            icon: Icon(
              _sugeridos
                  ? Icons.auto_awesome_rounded
                  : Icons.auto_awesome_outlined,
            ),
          ),
          _accion(
            tooltip: 'Mapa',
            onPressed: () => context.push('/mapa'),
            icon: const Icon(Icons.public_rounded),
          ),
        ],
      ),
    );
  }

  Widget _accion({
    required String tooltip,
    required VoidCallback? onPressed,
    required Widget icon,
    bool seleccionado = false,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: seleccionado ? Aero.durazno : Aero.cristal,
        foregroundColor: seleccionado ? Aero.acento : Aero.tinta,
        minimumSize: const Size(48, 48),
      ),
      icon: icon,
    );
  }

  Widget _iconoAvisos(BuildContext context) {
    final pendientes = context.watch<NotificationsInboxController>().noLeidas;
    const icono = Icon(Icons.notifications_outlined);
    if (pendientes <= 0) {
      return icono;
    }
    return Badge(
      label: Text(pendientes > 99 ? '99+' : '$pendientes'),
      child: icono,
    );
  }

  Widget _cuerpo() {
    if (_cargando) {
      return const EstadoCarga();
    }
    if (_error != null) {
      return EstadoError(mensaje: _error!, onReintentar: _buscar);
    }
    if (_usuarios.isEmpty) {
      return EstadoVacio(
        titulo: _soloOnline ? 'Nadie en línea' : 'Nadie por aquí',
        detalle: _soloOnline
            ? 'Ahora mismo no hay gente conectada. Quita el filtro «Solo en línea» o prueba el chat aleatorio.'
            : 'Prueba el chat aleatorio, cambia los filtros o completa tu perfil.',
        accion: _chatAleatorio,
        textoAccion: 'Chat aleatorio',
      );
    }
    return RefreshIndicator(
      onRefresh: _buscar,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Espacio.base,
              Espacio.xs,
              Espacio.base,
              Espacio.sm,
            ),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.72,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _TarjetaPersona(usuario: _usuarios[index]),
                childCount: _usuarios.length,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Espacio.base,
              0,
              Espacio.base,
              Espacio.base,
            ),
            sliver: SliverToBoxAdapter(child: _bannerAleatorio()),
          ),
        ],
      ),
    );
  }

  Widget _bannerAleatorio() {
    return Cristal(
      padding: const EdgeInsets.symmetric(horizontal: Espacio.sm, vertical: Espacio.xs),
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Aero.durazno,
          child: Icon(Icons.shuffle_rounded, color: Aero.acento),
        ),
        title: const Text('Chat aleatorio'),
        subtitle: const Text('Conoce personas al instante'),
        trailing: const Icon(Icons.chevron_right_rounded, color: Aero.acento),
        onTap: _buscandoAleatorio ? null : _chatAleatorio,
      ),
    );
  }
}

class _TarjetaPersona extends StatelessWidget {
  const _TarjetaPersona({required this.usuario});

  final Usuario usuario;

  @override
  Widget build(BuildContext context) {
    final lugar = usuario.perfil.ciudad?.nombre ?? usuario.perfil.pais?.nombre;
    final bio = usuario.perfil.biografia?.trim();
    final detalle = (bio != null && bio.isNotEmpty) ? bio : lugar;
    final distancia = _distancia(usuario.distanciaMetros);
    final foto = usuario.fotoUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Material(
        color: Aero.blanco,
        child: InkWell(
          onTap: () => context.push('/usuario/${usuario.id}'),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (foto != null)
                Image.network(
                  foto,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => const ColoredBox(
                    color: Aero.durazno,
                    child: Icon(IconosMiwi.fotoNoDisponible, size: 36),
                  ),
                )
              else
                const ColoredBox(
                  color: Aero.durazno,
                  child: Icon(IconosMiwi.fotoNoDisponible, size: 36),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x66000000),
                      Color(0x00000000),
                      Color(0xE6302923),
                    ],
                    stops: [0, 0.45, 1],
                  ),
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                top: 8,
                child: Row(
                  children: [
                    if (distancia != null)
                      _Capsula(
                        icono: Icons.location_on_rounded,
                        texto: distancia,
                      ),
                    const Spacer(),
                    if (usuario.online == true)
                      const _Capsula(
                        icono: Icons.circle,
                        texto: 'En línea',
                        colorIcono: Aero.conectado,
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      usuario.nombreVisible,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Aero.blanco,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if (detalle != null)
                      Text(
                        detalle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xF2FFFFFF),
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _distancia(int? metros) {
    if (metros == null || metros < 0) {
      return null;
    }
    if (metros < 1000) {
      return '$metros m';
    }
    final km = metros / 1000;
    if (km >= 10) {
      return '${km.round()} km';
    }
    return '${km.toStringAsFixed(1)} km';
  }
}

class _Capsula extends StatelessWidget {
  const _Capsula({
    required this.icono,
    required this.texto,
    this.colorIcono = Aero.tinta,
  });

  final IconData icono;
  final String texto;
  final Color colorIcono;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 11, color: colorIcono),
            const SizedBox(width: 3),
            Text(
              texto,
              style: const TextStyle(
                color: Aero.tinta,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class UsuarioPublicoPage extends StatefulWidget {
  const UsuarioPublicoPage({super.key, required this.usuarioId});

  final int usuarioId;

  @override
  State<UsuarioPublicoPage> createState() => _UsuarioPublicoPageState();
}

class _UsuarioPublicoPageState extends State<UsuarioPublicoPage> {
  Usuario? _usuario;
  String? _error;
  bool _cargando = true;
  bool _accion = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final usuario = await context.read<SessionController>().api.perfilPublico(
        widget.usuarioId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _usuario = usuario;
        _cargando = false;
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  Future<void> _mensaje() async {
    setState(() => _accion = true);
    try {
      final conversacion = await context
          .read<SessionController>()
          .api
          .abrirConversacion(widget.usuarioId);
      if (!mounted) {
        return;
      }
      context.push('/chat/${conversacion.id}');
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) {
        setState(() => _accion = false);
      }
    }
  }

  String _textoAmistad(Usuario usuario) {
    if (usuario.esAmigo == true) {
      return 'Ya sois amigos';
    }
    if (usuario.amistadEstado == 'pendiente') {
      return 'Solicitud enviada';
    }
    return 'Agregar amigo';
  }

  Future<void> _amistad() async {
    final usuario = _usuario;
    if (usuario == null ||
        usuario.esAmigo == true ||
        usuario.amistadEstado == 'pendiente') {
      return;
    }
    try {
      await context.read<SessionController>().api.solicitarAmistad(
        widget.usuarioId,
      );
      await _cargar();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Solicitud enviada.')));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _bloquear() async {
    try {
      await context.read<SessionController>().api.bloquear(widget.usuarioId);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Usuario bloqueado.')));
        context.pop();
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _reportar() async {
    var tipo = 'spam';
    final descripcion = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reportar'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: tipo,
                  dropdownColor: Aero.blanco,
                  items: const [
                    DropdownMenuItem(value: 'spam', child: Text('Spam')),
                    DropdownMenuItem(value: 'acoso', child: Text('Acoso')),
                    DropdownMenuItem(
                      value: 'contenido_inapropiado',
                      child: Text('Contenido inapropiado'),
                    ),
                    DropdownMenuItem(
                      value: 'cuenta_falsa',
                      child: Text('Cuenta falsa'),
                    ),
                    DropdownMenuItem(
                      value: 'suplantacion',
                      child: Text('Suplantación'),
                    ),
                    DropdownMenuItem(value: 'fraude', child: Text('Fraude')),
                    DropdownMenuItem(value: 'otro', child: Text('Otro')),
                  ],
                  onChanged: (value) => tipo = value ?? tipo,
                ),
                TextField(
                  controller: descripcion,
                  decoration: const InputDecoration(
                    labelText: 'Descripción (obligatoria si es Otro)',
                  ),
                  maxLines: 3,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Enviar'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) {
      descripcion.dispose();
      return;
    }
    try {
      await context.read<SessionController>().api.reportar(
        widget.usuarioId,
        tipo: tipo,
        descripcion: descripcion.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Reporte enviado.')));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      descripcion.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: EstadoCarga());
    }
    if (_error != null || _usuario == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EstadoError(
          mensaje: _error ?? 'No encontrado',
          onReintentar: _cargar,
        ),
      );
    }
    final usuario = _usuario!;
    final ubicacion = [
      usuario.perfil.ciudad?.nombre,
      usuario.perfil.pais?.nombre,
    ].whereType<String>().where((texto) => texto.isNotEmpty).join(', ');
    return Scaffold(
      appBar: AppBar(
        title: Text(usuario.nombreVisible),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Más acciones',
            onSelected: (value) {
              if (value == 'bloquear') {
                _bloquear();
              }
              if (value == 'reportar') {
                _reportar();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'bloquear', child: Text('Bloquear')),
              PopupMenuItem(value: 'reportar', child: Text('Reportar')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(Espacio.base),
        children: [
          Cristal(
            padding: const EdgeInsets.all(Espacio.lg),
            child: Column(
              children: [
                GestureDetector(
                  onTap: usuario.fotos.isEmpty
                      ? null
                      : () => GaleriaFotos.abrir(context, usuario.fotos),
                  child: UserAvatar(usuario: usuario, radio: 48),
                ),
                const SizedBox(height: Espacio.md),
                Text(
                  usuario.nombreVisible,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  '@${usuario.nombreUsuario}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
                ),
                if (ubicacion.isNotEmpty) ...[
                  const SizedBox(height: Espacio.xs),
                  Text(ubicacion, textAlign: TextAlign.center),
                ],
                if (usuario.etiquetaPresencia.isNotEmpty) ...[
                  const SizedBox(height: Espacio.xs),
                  Text(
                    usuario.etiquetaPresencia,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: usuario.online == true
                          ? Aero.visto
                          : Aero.secundaria,
                    ),
                  ),
                ],
                if (usuario.perfil.biografia != null &&
                    usuario.perfil.biografia!.isNotEmpty) ...[
                  const SizedBox(height: Espacio.base),
                  Text(
                    usuario.perfil.biografia!,
                    textAlign: TextAlign.center,
                  ),
                ],
                if (usuario.idiomas.isNotEmpty ||
                    usuario.intereses.isNotEmpty) ...[
                  const SizedBox(height: Espacio.base),
                  Wrap(
                    spacing: Espacio.sm,
                    runSpacing: Espacio.sm,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final idioma in usuario.idiomas)
                        Chip(label: Text(idioma.nombre)),
                      for (final interes in usuario.intereses)
                        Chip(label: Text(interes.nombre)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (usuario.fotos.isNotEmpty) ...[
            const SizedBox(height: Espacio.base),
            GaleriaFotos(fotos: usuario.fotos),
          ],
          const SizedBox(height: Espacio.lg),
          FilledButton(
            onPressed: _accion ? null : _mensaje,
            child: Text(_accion ? 'Abriendo…' : 'Enviar mensaje'),
          ),
          const SizedBox(height: Espacio.sm),
          OutlinedButton(
            onPressed:
                usuario.esAmigo == true || usuario.amistadEstado == 'pendiente'
                ? null
                : _amistad,
            child: Text(_textoAmistad(usuario)),
          ),
        ],
      ),
    );
  }
}
