import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/chat/chat_inbox_controller.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/notifications/chat_notification_service.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

const _maxSegundosVoz = 60;

class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key});

  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  final _busqueda = TextEditingController();
  String _consulta = '';

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final inbox = context.read<ChatInboxController>();
      if (inbox.conversaciones.isEmpty) {
        inbox.cargar();
      } else {
        inbox.cargar(silencioso: true);
      }
    });
  }

  Future<void> _cargar() {
    return context.read<ChatInboxController>().cargar();
  }

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<ChatInboxController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Chats')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Espacio.base, 0, Espacio.base, Espacio.sm),
            child: TextField(
              controller: _busqueda,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Buscar conversaciones...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (valor) => setState(() => _consulta = valor.trim().toLowerCase()),
            ),
          ),
          Expanded(child: _cuerpo(inbox)),
        ],
      ),
    );
  }

  Widget _cuerpo(ChatInboxController inbox) {
    if (inbox.cargando && inbox.conversaciones.isEmpty) {
      return const EstadoCarga();
    }
    if (inbox.error != null && inbox.conversaciones.isEmpty) {
      return EstadoError(mensaje: inbox.error!, onReintentar: _cargar);
    }
    final chats = _consulta.isEmpty
        ? inbox.conversaciones
        : inbox.conversaciones
              .where(
                (chat) => chat.tituloVisible.toLowerCase().contains(_consulta),
              )
              .toList();
    if (inbox.conversaciones.isEmpty) {
      return EstadoVacio(
        titulo: 'Sin conversaciones',
        detalle: 'Descubre a alguien y envía el primer mensaje.',
        accion: _cargar,
        textoAccion: 'Actualizar',
      );
    }
    if (chats.isEmpty) {
      return const EstadoVacio(
        titulo: 'Sin coincidencias',
        detalle: 'Ninguna conversación coincide con la búsqueda.',
      );
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          Espacio.md,
          Espacio.sm,
          Espacio.md,
          Espacio.base,
        ),
        itemCount: chats.length,
        separatorBuilder: (context, index) => const SizedBox(height: Espacio.sm),
        itemBuilder: (context, index) {
          final chat = chats[index];
          final otro = chat.otro;
          final hora = _horaLista(chat.ultimoMensajeAt ?? chat.ultimoMensaje?.creadoAt);
          final negrita = chat.noLeidos > 0;
          return Cristal(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Espacio.md,
                vertical: Espacio.xs,
              ),
              leading: chat.tipo == 'sala'
                  ? const CircleAvatar(
                      backgroundColor: Aero.naranjaSuave,
                      child: Icon(Icons.forum_outlined, size: 20, color: Aero.tinta),
                    )
                  : UserAvatar(usuario: otro, radio: 24),
              title: Text(
                chat.tituloVisible,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: negrita ? FontWeight.w800 : FontWeight.w600),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (chat.tipo != 'sala' && (otro?.etiquetaPresencia ?? '').isNotEmpty)
                    Text(
                      otro!.etiquetaPresencia,
                      style: TextStyle(
                        color: otro.online == true ? Aero.visto : Aero.secundaria,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  Text(
                    chat.ultimoMensaje?.vistaPrevia ?? 'Sin mensajes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: negrita ? FontWeight.w700 : FontWeight.w400,
                      color: negrita ? Aero.tinta : Aero.secundaria,
                    ),
                  ),
                ],
              ),
              isThreeLine: chat.tipo != 'sala' && (otro?.etiquetaPresencia ?? '').isNotEmpty,
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (hora.isNotEmpty)
                    Text(
                      hora,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: negrita ? Aero.acento : Aero.secundaria,
                      ),
                    ),
                  if (chat.noLeidos > 0) ...[
                    const SizedBox(height: 6),
                    Badge(
                      label: Text(chat.noLeidos > 99 ? '99+' : '${chat.noLeidos}'),
                    ),
                  ],
                ],
              ),
              onTap: () => context.push('/chat/${chat.id}'),
            ),
          );
        },
      ),
    );
  }
}

String _horaLista(String? iso) {
  if (iso == null || iso.isEmpty) {
    return '';
  }
  final fecha = DateTime.tryParse(iso)?.toLocal();
  if (fecha == null) {
    return '';
  }
  final ahora = DateTime.now();
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final dia = DateTime(fecha.year, fecha.month, fecha.day);
  final hora =
      '${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  if (dia == hoy) {
    return hora;
  }
  if (dia == hoy.subtract(const Duration(days: 1))) {
    return 'Ayer';
  }
  if (ahora.difference(fecha).inDays < 7) {
    const dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
    return dias[fecha.weekday - 1];
  }
  return '${fecha.day}/${fecha.month}';
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.conversacionId});

  final int conversacionId;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _texto = TextEditingController();
  final _scroll = ScrollController();
  final _reverb = ReverbService();
  final _grabadora = AudioRecorder();
  final _reproductor = AudioPlayer();
  bool _cargando = true;
  String? _error;
  Conversacion? _conversacion;
  List<Mensaje> _mensajes = [];
  final Map<int, String> _traducciones = {};
  int? _traduciendoId;
  bool _enviando = false;
  bool _grabando = false;
  bool _tieneMas = false;
  bool _cargandoMas = false;
  int? _siguienteAntesId;
  int _segundosGrabados = 0;
  int? _reproduciendoId;
  Timer? _timerGrabacion;
  StreamSubscription<void>? _finReproduccion;
  ChatInboxController? _inbox;

  SessionController get _sesion => context.read<SessionController>();

  @override
  void initState() {
    super.initState();
    ChatNotificationService.instance.conversacionAbierta = widget.conversacionId;
    _scroll.addListener(_alDesplazar);
    _finReproduccion = _reproductor.onPlayerComplete.listen((_) {
      if (!mounted) {
        return;
      }
      setState(() => _reproduciendoId = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _inbox ??= context.read<ChatInboxController>();
      _inbox!.abrir(widget.conversacionId);
    });
    _cargar();
  }

  @override
  void dispose() {
    if (ChatNotificationService.instance.conversacionAbierta == widget.conversacionId) {
      ChatNotificationService.instance.conversacionAbierta = null;
    }
    _inbox?.cerrar(widget.conversacionId);
    _scroll.removeListener(_alDesplazar);
    _timerGrabacion?.cancel();
    _finReproduccion?.cancel();
    _grabadora.dispose();
    _reproductor.dispose();
    _texto.dispose();
    _scroll.dispose();
    _reverb.cerrar();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final pagina = await _sesion.api.mensajes(widget.conversacionId);
      if (!mounted) {
        return;
      }
      setState(() {
        _conversacion = pagina.conversacion;
        _mensajes = pagina.mensajes;
        _tieneMas = pagina.tieneMas;
        _siguienteAntesId = pagina.siguienteAntesId;
        _cargando = false;
      });
      _irAlUltimo();
      await _marcarLeido();
      final token = _sesion.token;
      if (token != null) {
        await _reverb.escucharConversacion(
          token: token,
          tokenActual: () async => _sesion.token ?? token,
          conversacionId: widget.conversacionId,
          onMensaje: _onMensaje,
          onLeido: _onLeido,
        );
      }
    } on ApiException catch (error) {
      setState(() {
        _error = error.detalle;
        _cargando = false;
      });
    }
  }

  void _onMensaje(Mensaje mensaje) {
    if (!mounted) {
      return;
    }
    final yaEstaba = _mensajes.any((item) => item.id == mensaje.id);
    final pegadoAlFinal = _cercaDelFinal();
    final yo = _sesion.usuario?.id;
    setState(() {
      if (yaEstaba) {
        return;
      }
      _mensajes = [..._mensajes, mensaje];
    });
    _inbox?.aplicarMensaje(mensaje);
    if (!yaEstaba && (pegadoAlFinal || mensaje.usuarioId == yo)) {
      _irAlUltimo(animar: true);
    }
    if (mensaje.usuarioId != yo) {
      _sesion.api.marcarLeido(mensaje.id).ignore();
      _inbox?.marcarLeida(widget.conversacionId);
    }
  }

  bool _cercaDelFinal() {
    if (!_scroll.hasClients) {
      return true;
    }
    return _scroll.offset <= 80;
  }

  void _alDesplazar() {
    if (!_scroll.hasClients || _cargandoMas || !_tieneMas) {
      return;
    }
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 64) {
      _cargarMas();
    }
  }

  Future<void> _cargarMas() async {
    final antesId = _siguienteAntesId;
    if (_cargandoMas || !_tieneMas || antesId == null) {
      return;
    }
    setState(() => _cargandoMas = true);
    try {
      final pagina = await _sesion.api.mensajes(widget.conversacionId, antesId: antesId);
      if (!mounted) {
        return;
      }
      final ids = _mensajes.map((item) => item.id).toSet();
      final antiguos = pagina.mensajes.where((item) => !ids.contains(item.id));
      setState(() {
        _mensajes = [...antiguos, ..._mensajes];
        _tieneMas = pagina.tieneMas;
        _siguienteAntesId = pagina.siguienteAntesId;
        _cargandoMas = false;
      });
    } on ApiException {
      if (mounted) {
        setState(() => _cargandoMas = false);
      }
    }
  }

  /// El hilo va de más viejo a más nuevo; con [ListView.reverse] el 0 es el
  /// último mensaje. Ahí pegamos al abrir, al enviar y al recibir.
  void _irAlUltimo({bool animar = false}) {
    void ir() {
      if (!mounted || !_scroll.hasClients) {
        return;
      }
      const destino = 0.0;
      if (animar) {
        _scroll.animateTo(
          destino,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(destino);
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ir();
      WidgetsBinding.instance.addPostFrameCallback((_) => ir());
    });
  }

  void _onLeido(int mensajeId, int? lectorId) {
    if (!mounted) {
      return;
    }
    final yo = _sesion.usuario?.id;
    if (lectorId != null && lectorId == yo) {
      return;
    }
    setState(() {
      _mensajes = [
        for (final mensaje in _mensajes)
          mensaje.usuarioId == yo && mensaje.id <= mensajeId
              ? mensaje.copyWith(leido: true)
              : mensaje,
      ];
    });
  }

  Future<void> _marcarLeido() async {
    final yo = _sesion.usuario?.id;
    Mensaje? ultimo;
    for (final mensaje in _mensajes.reversed) {
      if (mensaje.usuarioId != yo) {
        ultimo = mensaje;
        break;
      }
    }
    if (ultimo != null) {
      try {
        await _sesion.api.marcarLeido(ultimo.id);
        _inbox?.marcarLeida(widget.conversacionId);
      } catch (_) {}
    }
  }

  Future<void> _bloquearDesdeChat(Usuario otro) async {
    try {
      await _sesion.api.bloquear(otro.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Usuario bloqueado.')),
      );
      context.pop();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
    }
  }

  Future<void> _traducir(Mensaje mensaje) async {
    if (_traduciendoId != null) {
      return;
    }
    final idiomas = _sesion.usuario?.idiomas ?? const <IdiomaUsuario>[];
    int? idiomaId;
    for (final idioma in idiomas) {
      if (idioma.esPrincipal) {
        idiomaId = idioma.id;
        break;
      }
    }
    idiomaId ??= idiomas.isEmpty ? null : idiomas.first.id;
    if (idiomaId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Añade un idioma en tu perfil para traducir.')),
        );
      }
      return;
    }
    if (mensaje.contenido == null) {
      return;
    }
    setState(() => _traduciendoId = mensaje.id);
    try {
      final texto = await _sesion.api.traducirMensaje(mensaje.id, idiomaId);
      if (!mounted) {
        return;
      }
      setState(() => _traducciones[mensaje.id] = texto);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) {
        setState(() => _traduciendoId = null);
      }
    }
  }

  Future<void> _enviarTexto() async {
    final contenido = _texto.text.trim();
    if (contenido.isEmpty || _enviando) {
      return;
    }
    setState(() => _enviando = true);
    try {
      final mensaje = await _sesion.api.enviarTexto(widget.conversacionId, contenido);
      _texto.clear();
      _onMensaje(mensaje);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
      }
    }
  }

  Future<void> _enviarFoto() async {
    final archivo = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (archivo == null) {
      return;
    }
    await _enviarRuta(archivo.path);
  }

  Future<void> _enviarRuta(String ruta, {String? nombre}) async {
    if (_enviando) {
      return;
    }
    setState(() => _enviando = true);
    try {
      final mensaje = await _sesion.api.enviarArchivo(
        widget.conversacionId,
        ruta,
        nombre: nombre,
      );
      _onMensaje(mensaje);
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
      }
    }
  }

  Future<void> _iniciarGrabacion() async {
    if (_enviando || _grabando) {
      return;
    }
    final permitido = await _grabadora.hasPermission();
    if (!permitido) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Necesitamos el micrófono para las notas de voz.')),
        );
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final ruta = '${dir.path}${Platform.pathSeparator}nota_${DateTime.now().millisecondsSinceEpoch}.wav';
    await _grabadora.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: ruta,
    );
    if (!mounted) {
      await _grabadora.cancel();
      return;
    }
    setState(() {
      _grabando = true;
      _segundosGrabados = 0;
    });
    _timerGrabacion = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_grabando) {
        return;
      }
      setState(() => _segundosGrabados++);
      if (_segundosGrabados >= _maxSegundosVoz) {
        _detenerYEnviar();
      }
    });
  }

  Future<void> _cancelarGrabacion() async {
    _timerGrabacion?.cancel();
    _timerGrabacion = null;
    if (await _grabadora.isRecording()) {
      await _grabadora.cancel();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _grabando = false;
      _segundosGrabados = 0;
    });
  }

  Future<void> _detenerYEnviar() async {
    if (!_grabando) {
      return;
    }
    _grabando = false;
    _timerGrabacion?.cancel();
    _timerGrabacion = null;
    final segundos = _segundosGrabados;
    if (mounted) {
      setState(() {});
    }
    final ruta = await _grabadora.stop();
    if (ruta == null || segundos < 1) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La nota de voz es demasiado corta.')),
        );
      }
      return;
    }
    await _enviarRuta(ruta, nombre: 'nota.wav');
  }

  Future<void> _alternarNota(Mensaje mensaje) async {
    final url = mensaje.archivoUrl;
    if (url == null || url.isEmpty) {
      return;
    }
    if (_reproduciendoId == mensaje.id) {
      await _reproductor.stop();
      if (mounted) {
        setState(() => _reproduciendoId = null);
      }
      return;
    }
    await _reproductor.stop();
    if (mounted) {
      setState(() => _reproduciendoId = mensaje.id);
    }
    await _reproductor.play(UrlSource(url));
  }

  @override
  Widget build(BuildContext context) {
    final otro = _conversacion?.otro;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (_conversacion?.tipo == 'sala')
              const CircleAvatar(
                radius: 16,
                backgroundColor: Aero.naranjaSuave,
                child: Icon(Icons.forum_outlined, size: 16, color: Aero.tinta),
              )
            else
              UserAvatar(usuario: otro, radio: 16),
            const SizedBox(width: Espacio.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_conversacion?.tituloVisible ?? 'Chat', overflow: TextOverflow.ellipsis),
                  if (_conversacion?.tipo != 'sala')
                    Text(
                      otro?.etiquetaPresencia ?? '',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: otro?.online == true ? Aero.visto : Aero.secundaria,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (otro != null)
            PopupMenuButton<String>(
              tooltip: 'Más acciones',
              onSelected: (value) {
                if (value == 'bloquear') {
                  _bloquearDesdeChat(otro);
                }
                if (value == 'perfil') {
                  context.push('/usuario/${otro.id}');
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'perfil', child: Text('Ver perfil')),
                PopupMenuItem(value: 'bloquear', child: Text('Bloquear')),
              ],
            ),
        ],
      ),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) {
      return const EstadoCarga();
    }
    if (_error != null) {
      return EstadoError(mensaje: _error!, onReintentar: _cargar);
    }
    final yo = _sesion.usuario?.id;
    return Column(
      children: [
        Expanded(
          child: _mensajes.isEmpty
              ? const EstadoVacio(titulo: 'Aún no hay mensajes', detalle: 'Escribe el primero.')
              : ListView.builder(
                  controller: _scroll,
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: _mensajes.length + (_cargandoMas ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (_cargandoMas && index == _mensajes.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    }
                    final mensaje = _mensajes[_mensajes.length - 1 - index];
                    final mio = mensaje.usuarioId == yo;
                    final hora = _horaMensaje(mensaje.creadoAt);
                    final ancho = MediaQuery.sizeOf(context).width;
                    return Align(
                      alignment: mio ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: Espacio.xs),
                        padding: const EdgeInsets.fromLTRB(
                          Espacio.md,
                          Espacio.sm,
                          Espacio.md,
                          Espacio.sm,
                        ),
                        constraints: BoxConstraints(
                          maxWidth: ancho < 360 ? ancho * 0.82 : 280,
                        ),
                        decoration: BoxDecoration(
                          color: mio ? Aero.naranjaRico : Aero.blanco,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(Aero.radio),
                            topRight: const Radius.circular(Aero.radio),
                            bottomLeft: Radius.circular(mio ? Aero.radio : Espacio.sm),
                            bottomRight: Radius.circular(mio ? Espacio.sm : Aero.radio),
                          ),
                          border: Border.all(color: Aero.blanco),
                          boxShadow: Aero.sombraSuave,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (mensaje.esImagen && mensaje.archivoUrl != null)
                              ClipRRect(
                                borderRadius: Aero.bordesCampo,
                                child: Image.network(
                                  mensaje.archivoUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stack) => const Padding(
                                    padding: EdgeInsets.all(Espacio.base),
                                    child: Icon(
                                      IconosMiwi.fotoNoDisponible,
                                      semanticLabel: 'Foto no disponible',
                                    ),
                                  ),
                                ),
                              ),
                            if (mensaje.esAudio)
                              _NotaVozBurbuja(
                                duracionSegundos: mensaje.duracionSegundos,
                                reproduciendo: _reproduciendoId == mensaje.id,
                                onAlternar: () => _alternarNota(mensaje),
                              ),
                            if (mensaje.contenido != null && mensaje.contenido!.isNotEmpty)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(mensaje.contenido!),
                              ),
                            if (_traducciones[mensaje.id] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Traducción',
                                      style: Theme.of(context).textTheme.labelSmall,
                                    ),
                                    Text(
                                      _traducciones[mensaje.id]!,
                                      style: TextStyle(
                                        fontStyle: FontStyle.italic,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hora.isNotEmpty)
                                  Text(
                                    hora,
                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: Aero.secundaria,
                                    ),
                                  ),
                                if (!mio && mensaje.contenido != null)
                                  IconButton(
                                    tooltip: 'Traducir',
                                    visualDensity: VisualDensity.compact,
                                    iconSize: 16,
                                    onPressed: _traduciendoId != null
                                        ? null
                                        : () => _traducir(mensaje),
                                    icon: _traduciendoId == mensaje.id
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const Icon(Icons.translate_rounded),
                                  ),
                                if (mio) ...[
                                  const SizedBox(width: Espacio.xs),
                                  Icon(
                                    mensaje.leido ? Icons.done_all : Icons.done,
                                    size: 14,
                                    semanticLabel: mensaje.leido ? 'Leído' : 'Enviado',
                                    color: mensaje.leido ? Aero.visto : Aero.secundaria,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: _grabando ? _barraGrabacion() : _barraEntrada(),
          ),
        ),
      ],
    );
  }

  Widget _barraEntrada() {
    return Cristal(
      padding: const EdgeInsets.symmetric(horizontal: Espacio.xs, vertical: Espacio.xs),
      margin: EdgeInsets.zero,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Enviar foto',
            onPressed: _enviando ? null : _enviarFoto,
            icon: const Icon(Icons.image_outlined),
          ),
          IconButton(
            tooltip: 'Grabar nota de voz',
            onPressed: _enviando ? null : _iniciarGrabacion,
            icon: const Icon(Icons.mic_none_rounded),
          ),
          Expanded(
            child: TextField(
              controller: _texto,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              decoration: const InputDecoration(
                hintText: 'Escribe un mensaje...',
                isDense: true,
              ),
              onSubmitted: (_) => _enviarTexto(),
            ),
          ),
          IconButton(
            tooltip: 'Enviar',
            onPressed: _enviando ? null : _enviarTexto,
            icon: const Icon(Icons.send_rounded),
            color: Aero.acento,
          ),
        ],
      ),
    );
  }

  Widget _barraGrabacion() {
    return Cristal(
      padding: const EdgeInsets.symmetric(horizontal: Espacio.xs, vertical: Espacio.xs),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Cancelar grabación',
            onPressed: _cancelarGrabacion,
            icon: const Icon(Icons.close_rounded),
          ),
          const Icon(Icons.fiber_manual_record, color: Aero.error, size: 16),
          const SizedBox(width: Espacio.sm),
          Expanded(
            child: Text(
              'Grabando ${_formatoReloj(_segundosGrabados)} / ${_formatoReloj(_maxSegundosVoz)}',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Aero.error,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Enviar nota de voz',
            onPressed: _detenerYEnviar,
            icon: const Icon(Icons.send_rounded, color: Aero.acento),
          ),
        ],
      ),
    );
  }
}

class _NotaVozBurbuja extends StatelessWidget {
  const _NotaVozBurbuja({
    required this.duracionSegundos,
    required this.reproduciendo,
    required this.onAlternar,
  });

  final int? duracionSegundos;
  final bool reproduciendo;
  final VoidCallback onAlternar;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: reproduciendo ? 'Detener nota de voz' : 'Reproducir nota de voz',
          visualDensity: VisualDensity.compact,
          onPressed: onAlternar,
          icon: Icon(reproduciendo ? Icons.stop_rounded : Icons.play_arrow_rounded),
        ),
        const Icon(Icons.graphic_eq, size: 18),
        const SizedBox(width: 8),
        Text(_formatoReloj(duracionSegundos ?? 0)),
      ],
    );
  }
}

String _formatoReloj(int segundos) {
  final minutos = segundos ~/ 60;
  final resto = segundos % 60;
  return '$minutos:${resto.toString().padLeft(2, '0')}';
}

String _horaMensaje(String? iso) {
  final fecha = DateTime.tryParse(iso ?? '')?.toLocal();
  if (fecha == null) {
    return '';
  }
  final hora = fecha.hour.toString().padLeft(2, '0');
  final minuto = fecha.minute.toString().padLeft(2, '0');
  return '$hora:$minuto';
}
