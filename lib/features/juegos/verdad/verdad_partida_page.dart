import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_foto.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_models.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

class VerdadPartidaPage extends StatefulWidget {
  const VerdadPartidaPage({super.key, required this.salaId});

  final int salaId;

  @override
  State<VerdadPartidaPage> createState() => _VerdadPartidaPageState();
}

class _VerdadPartidaPageState extends State<VerdadPartidaPage> {
  final _reverb = ReverbService();
  final _texto = TextEditingController();
  final _grabadora = AudioRecorder();
  final _audio = AudioPlayer();
  final _picker = ImagePicker();
  Timer? _reloj;
  Timer? _sondeo;
  Timer? _timerGrabacion;
  PartidaVerdad? _partida;
  bool _ocupado = false;
  bool _grabando = false;
  bool _regresando = false;
  int _segundos = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
    _escuchar();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recuperarMedio());
    _sondeo = Timer.periodic(const Duration(seconds: 3), (_) => _cargar(silencioso: true));
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _sondeo?.cancel();
    _timerGrabacion?.cancel();
    _texto.dispose();
    _grabadora.dispose();
    _audio.dispose();
    _reverb.cerrar();
    super.dispose();
  }

  Future<void> _escuchar() async {
    final sesion = context.read<SessionController>();
    final token = sesion.token;
    if (token == null) return;
    await _reverb.escucharPrivado(
      token: token,
      tokenActual: () async => sesion.token ?? token,
      canal: 'private-verdad.${widget.salaId}',
      eventos: {
        'verdad.estado': (_) => _cargar(silencioso: true),
        'verdad.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map) return;
          final sala = SalaVerdad.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          if (sala.esperando || sala.terminada) _cerrar();
        },
      },
    );
  }

  Future<void> _cargar({bool silencioso = false}) async {
    if (_grabando) return;
    try {
      final partida = await context.read<SessionController>().api.partidaVerdad(widget.salaId);
      if (!mounted || _regresando) return;
      setState(() {
        _partida = partida;
        _error = null;
      });
      if (partida.sala.esperando || partida.sala.terminada) _cerrar();
    } on ApiException catch (error) {
      if (!mounted || silencioso) return;
      setState(() => _error = error.detalle);
    }
  }

  void _cerrar() {
    if (_regresando || !mounted) return;
    _regresando = true;
    Navigator.of(context).pop();
  }

  Future<void> _elegir(String modalidad) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final partida = await context.read<SessionController>().api.elegirVerdad(widget.salaId, modalidad);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enviarTexto() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _ocupado) return;
    setState(() => _ocupado = true);
    try {
      final partida = await context.read<SessionController>().api.responderVerdadTexto(widget.salaId, texto);
      _texto.clear();
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enviarArchivo(String ruta, {String? nombre}) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      final partida = await context.read<SessionController>().api.responderVerdadArchivo(widget.salaId, ruta, nombre: nombre);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// La foto de la cámara llega enorme. Sin este tope, el teléfono la
  /// comprime varios segundos y en algunos se queda sin memoria y cierra la app.
  static const _ladoFoto = 1280.0;

  Future<void> _foto(ImageSource origen) async {
    try {
      final archivo = await _picker.pickImage(
        source: origen,
        maxWidth: _ladoFoto,
        maxHeight: _ladoFoto,
        imageQuality: 72,
        requestFullMetadata: false,
      );
      if (archivo == null || !mounted) return;
      final lista = await prepararFotoVerdad(archivo.path);
      if (!mounted) return;
      await _enviarArchivo(lista.ruta, nombre: lista.nombre);
    } on PlatformException catch (error) {
      if (error.code == 'camera_access_denied' || error.code == 'photo_access_denied') {
        _aviso('Activa el permiso de cámara o fotos para poder responder el reto.');
        return;
      }
      _aviso(
        origen == ImageSource.gallery
            ? 'No se pudo abrir la galería.'
            : 'No se pudo tomar la foto.',
      );
    } catch (_) {
      _aviso(
        origen == ImageSource.gallery
            ? 'No se pudo usar esa foto de la galería. Prueba con otra.'
            : 'No se pudo tomar la foto.',
      );
    }
  }

  /// En Android la cámara puede cerrar esta pantalla por falta de memoria.
  /// La foto queda guardada y hay que volver a enviarla al reabrir la partida.
  Future<void> _recuperarMedio() async {
    if (!Platform.isAndroid || !mounted) return;
    try {
      final perdido = await _picker.retrieveLostData();
      if (!mounted || perdido.isEmpty) return;
      final archivo = perdido.file;
      if (archivo == null) {
        _aviso('No se pudo recuperar la foto. Tómala otra vez.');
        return;
      }
      final lista = await prepararFotoVerdad(archivo.path);
      if (!mounted) return;
      await _enviarArchivo(lista.ruta, nombre: lista.nombre);
    } catch (_) {}
  }

  Future<void> _video(ImageSource origen) async {
    try {
      final archivo = await _picker.pickVideo(source: origen, maxDuration: const Duration(seconds: 15));
      if (archivo == null) return;
      await _enviarArchivo(archivo.path, nombre: archivo.name);
    } catch (_) {
      _aviso('No se pudo grabar el video.');
    }
  }

  Future<void> _mic() async {
    if (_grabando) return;
    try {
      final permitido = await _grabadora.hasPermission();
      if (!permitido) {
        _aviso('Necesitamos el micrófono para este reto.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final ruta = '${dir.path}${Platform.pathSeparator}verdad_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _grabadora.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: ruta);
      if (!mounted) {
        await _grabadora.cancel();
        return;
      }
      setState(() {
        _grabando = true;
        _segundos = 0;
      });
      _timerGrabacion = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_grabando) return;
        setState(() => _segundos++);
        if (_segundos >= 20) _detenerAudio();
      });
    } catch (_) {
      _timerGrabacion?.cancel();
      if (mounted) {
        setState(() {
          _grabando = false;
          _segundos = 0;
        });
      }
      _aviso('No se pudo usar el micrófono.');
    }
  }

  Future<void> _cancelarGrabacion() async {
    _timerGrabacion?.cancel();
    if (await _grabadora.isRecording()) {
      await _grabadora.cancel();
    }
    if (!mounted) return;
    setState(() {
      _grabando = false;
      _segundos = 0;
    });
  }

  Future<void> _detenerAudio() async {
    _timerGrabacion?.cancel();
    final ruta = await _grabadora.stop();
    if (mounted) {
      setState(() {
        _grabando = false;
        _segundos = 0;
      });
    }
    if (ruta != null && ruta.isNotEmpty) await _enviarArchivo(ruta);
  }

  Future<void> _rechazar() async {
    try {
      final partida = await context.read<SessionController>().api.rechazarVerdad(widget.salaId);
      if (mounted) setState(() => _partida = partida);
    } on ApiException catch (error) {
      _aviso(error.detalle);
    }
  }

  Future<void> _reportar(int? turnoId) async {
    try {
      await context.read<SessionController>().api.reportarVerdad(widget.salaId, turnoId: turnoId);
      _aviso('Reporte enviado.');
    } on ApiException catch (error) {
      _aviso(error.detalle);
    }
  }

  Future<void> _lobby() async {
    if (_regresando) return;
    _regresando = true;
    try {
      await context.read<SessionController>().api.lobbyVerdad(widget.salaId);
    } on ApiException {
      // El lobby se abre igual si la sala ya volvió a espera.
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _salir() async {
    if (_regresando) return;
    _regresando = true;
    try {
      await context.read<SessionController>().api.salirSalaVerdad(widget.salaId);
    } on ApiException {
      // Salir de la pantalla aunque la petición de salida falle.
    }
    if (mounted) Navigator.of(context).pop('salio');
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    final yo = context.watch<SessionController>().usuario?.id;
    final partida = _partida;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _regresando) return;
        _salir();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: _cabecera(
                partida == null
                    ? 'Verdad o reto'
                    : 'Vuelta ${partida.vuelta} de ${partida.rondas}',
                pastilla: partida?.esFin == true,
                vuelta: partida?.vuelta ?? 0,
                rondas: partida?.rondas ?? 0,
                enPartida: partida != null && partida.esFin == false,
              ),
            ),
            Expanded(
              child: partida == null
                  ? (_error == null
                        ? const EstadoCarga(mensaje: 'Cargando la partida...')
                        : EstadoError(mensaje: _error!, onReintentar: _cargar))
                  : _cuerpo(partida, yo),
            ),
          ],
        ),
      ),
    );
  }

  bool _esMiTurno(PartidaVerdad partida, int? yo) {
    if (yo == null || yo == 0) return false;
    if (partida.turnoUsuarioId == yo) return true;
    return partida.fase == 'responder' && partida.carta?.usuarioId == yo;
  }

  Widget _cabecera(
    String titulo, {
    bool pastilla = false,
    int vuelta = 0,
    int rondas = 0,
    bool enPartida = false,
  }) {
    final puntos = rondas.clamp(0, 8);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          _BotonRedondoPartida(onPressed: _salir),
          Expanded(
            child: pastilla
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: Aero.sombraSuave,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          child: Text(
                            titulo,
                            style: const TextStyle(
                              color: Aero.tinta,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                      if (puntos > 0) ...[
                        const SizedBox(height: 5),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < puntos; i++)
                              Container(
                                width: 7,
                                height: 7,
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: i < vuelta
                                      ? const Color(0xFFF58B56)
                                      : const Color(0xFFFFD7C2),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        titulo,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Aero.tinta,
                          fontWeight: FontWeight.w800,
                          fontSize: 22,
                        ),
                      ),
                      if (enPartida) ...[
                        const SizedBox(height: 4),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF58B56),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          _PastillaSalir(onPressed: _salir),
        ],
      ),
    );
  }

  Widget _cuerpo(PartidaVerdad partida, int? yo) {
    if (partida.esFin) return _resumen(partida);
    final mio = _esMiTurno(partida, yo);
    final queda = partida.venceAt?.difference(DateTime.now()).inSeconds;
    final carta = partida.carta;
    final responderTexto = mio && carta != null && !carta.esFoto && !carta.esVideo && !carta.esAudio;
    final responderArchivo = mio && carta != null && (carta.esFoto || carta.esVideo || carta.esAudio);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              if (carta == null) ...[
                _turno(partida, mio, queda),
                const SizedBox(height: Espacio.md),
              ],
              if (partida.fase == 'elegir' && mio)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _opcionVerdad()),
                    const SizedBox(width: 12),
                    Expanded(child: _opcionReto()),
                  ],
                )
              else if (partida.fase == 'elegir')
                const _TarjetaPartida(
                  child: Text(
                    'Está eligiendo verdad o reto.',
                    style: TextStyle(color: Aero.secundaria),
                  ),
                ),
              if (carta != null) _carta(partida, mio, mostrarTexto: !responderTexto && !responderArchivo),
              const SizedBox(height: 12),
              const _BarraRespuestas(),
              if (partida.respuestas.isEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'Todavía no hay respuestas.',
                  style: TextStyle(color: Aero.secundaria, fontSize: 13),
                ),
              ],
              if (partida.respuestas.isNotEmpty) const SizedBox(height: Espacio.sm),
              for (final item in partida.respuestas.reversed) ...[
                _respuesta(partida, item),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        if (responderTexto) _barraTexto() else if (responderArchivo) _barraArchivo(carta),
      ],
    );
  }

  Widget _barraTexto() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _texto,
              maxLength: 300,
              textInputAction: TextInputAction.send,
              decoration: const InputDecoration(
                hintText: 'Escribe tu respuesta',
                filled: true,
                fillColor: Color(0xFFFFF7F2),
              ),
              onSubmitted: (_) => _enviarTexto(),
            ),
            _botonNaranja(
              texto: 'Enviar tu respuesta',
              onPressed: _ocupado ? null : _enviarTexto,
            ),
          ],
        ),
      ),
    );
  }

  Widget _barraArchivo(CartaVerdad carta) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: _controles(carta),
      ),
    );
  }

  Widget _turno(PartidaVerdad partida, bool mio, int? queda) {
    final nombres = partida.sala.participantes.map((item) => item.nombreUsuario).join(' · ');
    ParticipanteVerdad? quien;
    for (final persona in partida.sala.participantes) {
      if (persona.usuarioId == partida.turnoUsuarioId) {
        quien = persona;
      }
    }
    final segundos = queda == null ? 90 : queda.clamp(0, 90);
    final progreso = segundos / 90;
    return _TarjetaPartida(
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              UserAvatar(
                url: quien?.fotoPerfilUrl,
                nombre: quien?.nombreUsuario ?? partida.turnoNombre,
                radio: 26,
              ),
              if (mio)
                const Positioned(
                  right: -2,
                  bottom: -2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xFF22A06B),
                      shape: BoxShape.circle,
                      border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 2)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(Icons.check_rounded, color: Colors.white, size: 12),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nombres,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Aero.secundaria, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  mio ? 'Es tu turno' : 'Turno de ${partida.turnoNombre ?? 'otro jugador'}',
                  style: const TextStyle(
                    color: Aero.tinta,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.schedule_rounded, size: 15, color: Color(0xFFF58B56)),
                    const SizedBox(width: 4),
                    Text(
                      queda == null
                          ? 'Quedan 90 s'
                          : queda > 0
                              ? 'Quedan $queda s'
                              : 'Tiempo agotado',
                      style: const TextStyle(
                        color: Color(0xFFF58B56),
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 52,
            height: 52,
            child: CircularProgressIndicator(
              value: progreso,
              strokeWidth: 5,
              strokeCap: StrokeCap.round,
              backgroundColor: const Color(0xFFFFE6D6),
              color: const Color(0xFFF58B56),
            ),
          ),
        ],
      ),
    );
  }

  Widget _opcionVerdad() {
    return _opcion(
      titulo: 'VERDAD',
      icono: const _Medalla(
        fondo: Color(0xFFE7F8EE),
        icono: Icons.check_rounded,
        color: Color(0xFF22A06B),
      ),
      ilustracion: const _CaraVerdad(),
      alPulsar: () => _elegir('verdad'),
    );
  }

  Widget _opcionReto() {
    return _opcion(
      titulo: 'RETO',
      icono: const _Medalla(
        fondo: Color(0xFFFFF0EA),
        icono: Icons.flag_rounded,
        color: Color(0xFFF07167),
      ),
      ilustracion: const Text('🔥', style: TextStyle(fontSize: 42)),
      alPulsar: () => _elegir('reto'),
    );
  }

  Widget _opcion({
    required String titulo,
    required Widget icono,
    required Widget ilustracion,
    required VoidCallback alPulsar,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF2FFF8F4),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: _ocupado ? null : alPulsar,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
            child: Column(
              children: [
                icono,
                const SizedBox(height: 10),
                Text(
                  titulo,
                  style: const TextStyle(
                    color: Aero.tinta,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 8),
                ilustracion,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _carta(PartidaVerdad partida, bool mio, {required bool mostrarTexto}) {
    final carta = partida.carta!;
    final restantes = partida.pasesMaximos - partida.pasesUsados;
    final queda = partida.venceAt?.difference(DateTime.now()).inSeconds;
    return _TarjetaPartida(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (carta.esReto)
                          const _Diana()
                        else
                          const _Medalla(
                            fondo: Color(0xFFE7F8EE),
                            icono: Icons.check_rounded,
                            color: Color(0xFF22A06B),
                          ),
                        const SizedBox(width: 8),
                        Text(
                          carta.esReto ? 'RETO' : 'VERDAD',
                          style: const TextStyle(
                            color: Aero.tinta,
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      carta.textoCarta ?? '',
                      style: const TextStyle(
                        color: Aero.tinta,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    if (queda != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        queda > 0 ? 'Quedan $queda s' : 'Tiempo agotado',
                        style: const TextStyle(
                          color: Color(0xFFF58B56),
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const SizedBox(width: 92, height: 104, child: _GatoReto()),
            ],
          ),
          if (mio && mostrarTexto) ...[
            const SizedBox(height: 12),
            _controles(carta),
          ],
          if (carta.esReto && mio && restantes > 0) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _rechazar,
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0xFFFFE0C8),
                  foregroundColor: const Color(0xFFF58B56),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.videocam_rounded, size: 18),
                label: Text(
                  'Rechazar reto ($restantes restantes)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
          Center(
            child: TextButton.icon(
              onPressed: () => _reportar(carta.id),
              icon: const Icon(Icons.bookmark_border_rounded, color: Color(0xFFF58B56), size: 18),
              label: const Text(
                'Reportar',
                style: TextStyle(
                  color: Color(0xFFF58B56),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controles(CartaVerdad carta) {
    if (carta.esFoto) {
      return BarraFotoVerdad(
        ocupado: _ocupado,
        onCamara: () => _foto(ImageSource.camera),
        onGaleria: () => _foto(ImageSource.gallery),
      );
    }
    if (carta.esVideo) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _AvisoMedio(icono: Icons.videocam_outlined, texto: 'Video de hasta 15 segundos'),
          const SizedBox(height: 10),
          _botonNaranja(
            texto: 'Grabar tu respuesta',
            icono: Icons.videocam_rounded,
            onPressed: _ocupado ? null : () => _video(ImageSource.camera),
          ),
          TextButton(
            onPressed: _ocupado ? null : () => _video(ImageSource.gallery),
            child: const Text('Elegir video'),
          ),
        ],
      );
    }
    if (carta.esAudio) {
      final reloj = '0:${_segundos.toString().padLeft(2, '0')} / 0:20';
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AvisoMedio(
            icono: Icons.mic_none_rounded,
            texto: _grabando ? 'Grabando $reloj' : 'Audio de hasta 20 segundos',
          ),
          const SizedBox(height: 10),
          if (_grabando)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancelarGrabacion,
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _botonNaranja(texto: 'ENVIAR', onPressed: _detenerAudio),
                ),
              ],
            )
          else
            _BotonGrabar(
              onPressed: _ocupado ? null : _mic,
            ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  Widget _botonNaranja({
    required String texto,
    required VoidCallback? onPressed,
    IconData? icono,
  }) {
    return SizedBox(
      height: 52,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: onPressed == null ? null : Aero.degradadoBoton,
          color: onPressed == null ? Aero.reposo : null,
        ),
        child: icono == null
            ? TextButton(
                onPressed: onPressed,
                child: Text(
                  texto,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              )
            : TextButton.icon(
                onPressed: onPressed,
                icon: Icon(icono, color: Colors.white, size: 18),
                label: Text(
                  texto,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _respuesta(PartidaVerdad partida, CartaVerdad carta) {
    final estado = switch (carta.estado) {
      'rechazado' => 'rechazó el reto',
      'vencido' => 'se quedó sin tiempo',
      _ => 'respondió',
    };
    String? foto;
    for (final persona in partida.sala.participantes) {
      if (persona.usuarioId == carta.usuarioId) {
        foto = persona.fotoPerfilUrl;
      }
    }
    return _TarjetaPartida(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserAvatar(
                url: foto,
                nombre: carta.nombreUsuario,
                radio: 22,
                online: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${carta.nombreUsuario} $estado',
                      style: const TextStyle(
                        color: Aero.tinta,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if ((carta.textoCarta ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        carta.textoCarta!,
                        style: const TextStyle(color: Aero.tinta, fontSize: 13, height: 1.3),
                      ),
                    ],
                    if ((carta.respuesta ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        carta.respuesta!,
                        style: const TextStyle(
                          color: Aero.tinta,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _botonReportar(carta.id),
            ],
          ),
          if (carta.url != null && carta.esFoto) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                carta.url!,
                height: 120,
                width: 180,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => const SizedBox(
                  height: 80,
                  width: 120,
                  child: Center(
                    child: Icon(
                      IconosMiwi.fotoNoDisponible,
                      color: Aero.secundaria,
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (carta.url != null && carta.esAudio) ...[
            const SizedBox(height: 8),
            _ChipAudio(onEscuchar: () => _audio.play(UrlSource(carta.url!))),
            TextButton.icon(
              onPressed: () => _audio.play(UrlSource(carta.url!)),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFF58B56),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.headphones_rounded, size: 18),
              label: const Text(
                'Escuchar',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
          if (carta.url != null && carta.esVideo) ...[
            const SizedBox(height: 8),
            _ClipVideo(url: carta.url!, compacto: true),
          ],
        ],
      ),
    );
  }

  Widget _resumen(PartidaVerdad partida) {
    String? fotoDe(int id) {
      for (final persona in partida.sala.participantes) {
        if (persona.usuarioId == id && (persona.fotoPerfilUrl ?? '').isNotEmpty) {
          return persona.fotoPerfilUrl;
        }
      }
      return null;
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              const _CopaFin(),
              const Text(
                'Partida terminada',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Aero.tinta,
                  fontWeight: FontWeight.w800,
                  fontSize: 26,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'La sala sigue abierta. Pueden volver al lobby\ny jugar otra vez.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Aero.secundaria, fontSize: 14, height: 1.35),
              ),
              const SizedBox(height: 16),
              if (partida.respuestas.isEmpty)
                const Text(
                  'Todavía no hay respuestas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Aero.secundaria),
                ),
              for (final item in partida.respuestas) ...[
                _tarjetaFin(item, fotoDe(item.usuarioId)),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _botonNaranja(
              texto: 'Volver al lobby',
              icono: Icons.replay_rounded,
              onPressed: _lobby,
            ),
          ),
        ),
      ],
    );
  }

  Widget _tarjetaFin(CartaVerdad carta, String? foto) {
    final estado = switch (carta.estado) {
      'rechazado' => 'rechazó el reto',
      'vencido' => 'se quedó sin tiempo',
      _ => 'respondió',
    };
    return Cristal(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(url: foto, nombre: carta.nombreUsuario, radio: 22, online: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${carta.nombreUsuario} $estado',
                  style: const TextStyle(
                    color: Aero.tinta,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                if ((carta.textoCarta ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    carta.textoCarta!,
                    style: const TextStyle(color: Aero.secundaria, fontSize: 13, height: 1.25),
                  ),
                ],
                if ((carta.respuesta ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    carta.respuesta!,
                    style: const TextStyle(
                      color: Aero.tinta,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ],
                if (carta.url != null && carta.esFoto) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      carta.url!,
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => const SizedBox(
                        width: 72,
                        height: 72,
                        child: Icon(IconosMiwi.fotoNoDisponible, color: Aero.secundaria),
                      ),
                    ),
                  ),
                ],
                if (carta.url != null && carta.esAudio) ...[
                  const SizedBox(height: 8),
                  _ReproductorNota(url: carta.url!),
                ],
                if (carta.url != null && carta.esVideo) ...[
                  const SizedBox(height: 8),
                  _ClipVideo(url: carta.url!, compacto: true),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _botonReportar(carta.id),
        ],
      ),
    );
  }

  Widget _botonReportar(int id) {
    return Material(
      color: const Color(0xFFFFF3EC),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () => _reportar(id),
        borderRadius: BorderRadius.circular(20),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFF58B56)),
              SizedBox(width: 4),
              Text(
                'Reportar',
                style: TextStyle(
                  color: Color(0xFFF58B56),
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CopaFin extends StatelessWidget {
  const _CopaFin();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 148,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: 8,
            child: CustomPaint(size: Size(230, 48), painter: _NubesFin()),
          ),
          Positioned(left: 28, top: 36, child: Icon(Icons.star_rounded, color: Color(0xFFFFC83D), size: 18)),
          Positioned(left: 58, top: 14, child: Icon(Icons.star_rounded, color: Color(0xFFFFD56A), size: 12)),
          Positioned(right: 42, top: 22, child: Icon(Icons.star_rounded, color: Color(0xFFFFC83D), size: 16)),
          Positioned(right: 22, top: 52, child: Icon(Icons.star_rounded, color: Color(0xFFFFE08A), size: 12)),
          Positioned(left: 18, bottom: 34, child: Icon(Icons.star_rounded, color: Color(0xFFFFD56A), size: 14)),
          SizedBox(width: 96, height: 96, child: CustomPaint(painter: _PintorCopa())),
        ],
      ),
    );
  }
}

class _NubesFin extends CustomPainter {
  const _NubesFin();

  @override
  void paint(Canvas canvas, Size size) {
    final nube = Paint()..color = const Color(0xF5FFFFFF);
    canvas.drawOval(
      Rect.fromLTWH(size.width * 0.16, size.height * 0.38, size.width * 0.68, size.height * 0.62),
      nube,
    );
    canvas.drawCircle(Offset(size.width * 0.32, size.height * 0.55), size.height * 0.42, nube);
    canvas.drawCircle(Offset(size.width * 0.55, size.height * 0.40), size.height * 0.52, nube);
    canvas.drawCircle(Offset(size.width * 0.74, size.height * 0.58), size.height * 0.36, nube);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PintorCopa extends CustomPainter {
  const _PintorCopa();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final oro = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFE7A0), Color(0xFFF5A623), Color(0xFFE08A12)],
      ).createShader(Offset.zero & size);
    final asa = Paint()
      ..color = const Color(0xFFF0B429)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeCap = StrokeCap.round;

    final copa = Path()
      ..moveTo(w * 0.28, h * 0.12)
      ..lineTo(w * 0.72, h * 0.12)
      ..quadraticBezierTo(w * 0.78, h * 0.42, w * 0.62, h * 0.55)
      ..lineTo(w * 0.38, h * 0.55)
      ..quadraticBezierTo(w * 0.22, h * 0.42, w * 0.28, h * 0.12)
      ..close();
    canvas.drawPath(copa, oro);
    canvas.drawArc(Rect.fromLTWH(w * 0.02, h * 0.14, w * 0.28, h * 0.32), -1.2, 2.4, false, asa);
    canvas.drawArc(Rect.fromLTWH(w * 0.70, h * 0.14, w * 0.28, h * 0.32), 1.9, 2.4, false, asa);
    _estrella(canvas, Offset(w * 0.5, h * 0.34), w * 0.11, Paint()..color = const Color(0xFFFFF8E8));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.44, h * 0.54, w * 0.12, h * 0.16),
        const Radius.circular(4),
      ),
      oro,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.30, h * 0.69, w * 0.40, h * 0.09),
        Radius.circular(w * 0.04),
      ),
      oro,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.77, w * 0.56, h * 0.08),
        Radius.circular(w * 0.04),
      ),
      oro,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.36, h * 0.18, w * 0.055, h * 0.2),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFFFFF6D8),
    );
  }

  void _estrella(Canvas canvas, Offset centro, double radio, Paint paint) {
    const puntos = <Offset>[
      Offset(0, -1),
      Offset(0.22, -0.31),
      Offset(0.95, -0.31),
      Offset(0.36, 0.12),
      Offset(0.59, 0.81),
      Offset(0, 0.38),
      Offset(-0.59, 0.81),
      Offset(-0.36, 0.12),
      Offset(-0.95, -0.31),
      Offset(-0.22, -0.31),
    ];
    final camino = Path();
    for (var i = 0; i < puntos.length; i++) {
      final punto = centro + puntos[i] * radio;
      if (i == 0) {
        camino.moveTo(punto.dx, punto.dy);
      } else {
        camino.lineTo(punto.dx, punto.dy);
      }
    }
    camino.close();
    canvas.drawPath(camino, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ReproductorNota extends StatefulWidget {
  const _ReproductorNota({required this.url});

  final String url;

  @override
  State<_ReproductorNota> createState() => _ReproductorNotaState();
}

class _ReproductorNotaState extends State<_ReproductorNota> {
  final _player = AudioPlayer();
  Duration _posicion = Duration.zero;
  Duration _duracion = Duration.zero;
  bool _sonando = false;

  @override
  void initState() {
    super.initState();
    _player.onDurationChanged.listen((duracion) {
      if (mounted) setState(() => _duracion = duracion);
    });
    _player.onPositionChanged.listen((posicion) {
      if (mounted) setState(() => _posicion = posicion);
    });
    _player.onPlayerStateChanged.listen((estado) {
      if (mounted) setState(() => _sonando = estado == PlayerState.playing);
    });
    _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _sonando = false;
        _posicion = _duracion;
      });
    });
    _player.setSource(UrlSource(widget.url));
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _reloj(Duration valor) {
    final minutos = valor.inMinutes;
    final segundos = valor.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutos:$segundos';
  }

  Future<void> _alternar() async {
    try {
      if (_sonando) {
        await _player.pause();
      } else if (_player.state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.play(UrlSource(widget.url));
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final total = _duracion.inMilliseconds;
    final avance = total == 0 ? 0.0 : (_posicion.inMilliseconds / total).clamp(0.0, 1.0);
    final marca = _sonando || _posicion > Duration.zero ? _posicion : _duracion;
    return Row(
      children: [
        Material(
          color: const Color(0xFFF58B56),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _alternar,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                _sonando ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: avance,
              minHeight: 4,
              backgroundColor: const Color(0xFFFFE0CC),
              color: const Color(0xFFF58B56),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _reloj(marca),
          style: const TextStyle(color: Aero.secundaria, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _Medalla extends StatelessWidget {
  const _Medalla({
    required this.fondo,
    required this.icono,
    required this.color,
  });

  final Color fondo;
  final IconData icono;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icono, color: color, size: 18),
      ),
    );
  }
}

/// Cámara y galería para un reto de foto. La galería tiene el mismo peso
/// visual que tomar la foto, para que se pueda responder con cualquiera.
class BarraFotoVerdad extends StatelessWidget {
  const BarraFotoVerdad({
    super.key,
    required this.ocupado,
    required this.onCamara,
    required this.onGaleria,
  });

  final bool ocupado;
  final VoidCallback onCamara;
  final VoidCallback onGaleria;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _AvisoMedio(icono: Icons.photo_camera_outlined, texto: 'Toma o elige una foto'),
        const SizedBox(height: 10),
        SizedBox(
          height: 52,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              gradient: ocupado ? null : Aero.degradadoBoton,
              color: ocupado ? Aero.reposo : null,
            ),
            child: TextButton.icon(
              onPressed: ocupado ? null : onCamara,
              icon: const Icon(Icons.photo_camera_outlined, color: Colors.white, size: 18),
              label: const Text(
                'Tomar tu respuesta',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 52,
          child: OutlinedButton.icon(
            onPressed: ocupado ? null : onGaleria,
            icon: const Icon(Icons.photo_library_outlined, size: 18),
            label: const Text(
              'Elegir de la galería',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Aero.naranjaRico,
              side: const BorderSide(color: Color(0xFFF58B56), width: 1.4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
            ),
          ),
        ),
      ],
    );
  }
}

class _AvisoMedio extends StatelessWidget {
  const _AvisoMedio({required this.icono, required this.texto});

  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7F2),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icono, color: const Color(0xFFF58B56), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                style: const TextStyle(
                  color: Aero.tinta,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Diana extends StatelessWidget {
  const _Diana();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0xFFFFE8E4),
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: EdgeInsets.all(8),
        child: Icon(Icons.gps_fixed_rounded, color: Color(0xFFE25B5B), size: 20),
      ),
    );
  }
}

class _CaraVerdad extends StatelessWidget {
  const _CaraVerdad();

  @override
  Widget build(BuildContext context) {
    const marca = TextStyle(
      color: Color(0xFF7C6BF2),
      fontWeight: FontWeight.w800,
      fontSize: 16,
    );
    return const SizedBox(
      width: 78,
      height: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text('😊', style: TextStyle(fontSize: 40)),
          Positioned(left: 0, top: 2, child: Text('?', style: marca)),
          Positioned(right: 2, top: 10, child: Text('?', style: marca)),
        ],
      ),
    );
  }
}

class _ClipVideo extends StatefulWidget {
  const _ClipVideo({required this.url, this.compacto = false});

  final String url;
  final bool compacto;

  @override
  State<_ClipVideo> createState() => _ClipVideoState();
}

class _ClipVideoState extends State<_ClipVideo> {
  late final VideoPlayerController _control;

  @override
  void initState() {
    super.initState();
    var sonando = false;
    _control = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..addListener(() {
        final ahora = _control.value.isPlaying;
        if (!mounted || ahora == sonando) return;
        sonando = ahora;
        setState(() {});
      })
      ..initialize().then((_) {
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listo = _control.value.isInitialized;
    if (widget.compacto) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 96,
          height: 72,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xFFFFF1E6)),
              if (listo) VideoPlayer(_control),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: listo
                      ? () => _control.value.isPlaying ? _control.pause() : _control.play()
                      : null,
                  child: Center(
                    child: Icon(
                      listo && _control.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!listo) {
      return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    }
    return Column(
      children: [
        AspectRatio(aspectRatio: _control.value.aspectRatio, child: VideoPlayer(_control)),
        TextButton(
          onPressed: () => _control.value.isPlaying ? _control.pause() : _control.play(),
          child: Text(_control.value.isPlaying ? 'Pausar' : 'Reproducir'),
        ),
      ],
    );
  }
}

class _BotonRedondoPartida extends StatelessWidget {
  const _BotonRedondoPartida({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 1,
      shadowColor: Aero.sombra,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: const SizedBox(
          width: 42,
          height: 42,
          child: Icon(Icons.arrow_back_rounded, color: Aero.tinta),
        ),
      ),
    );
  }
}

class _PastillaSalir extends StatelessWidget {
  const _PastillaSalir({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFE0C8),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(99),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            'Salir',
            style: TextStyle(
              color: Aero.naranjaRico,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _TarjetaPartida extends StatelessWidget {
  const _TarjetaPartida({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF2FFF8F4),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: padding ?? const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: child,
      ),
    );
  }
}

class _BarraRespuestas extends StatelessWidget {
  const _BarraRespuestas();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xCCFFF4EC),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF5B4B8A)),
            SizedBox(width: 8),
            Text(
              'Respuestas',
              style: TextStyle(
                color: Aero.tinta,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipAudio extends StatelessWidget {
  const _ChipAudio({required this.onEscuchar});

  final VoidCallback onEscuchar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFE4CC),
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onEscuchar,
        borderRadius: BorderRadius.circular(99),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(8, 6, 12, 6),
          child: Row(
            children: [
              Icon(Icons.play_arrow_rounded, color: Color(0xFFF58B56), size: 20),
              SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Audio de hasta 20 segundos',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFFF58B56),
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              SizedBox(width: 8),
              _OndaAudio(),
            ],
          ),
        ),
      ),
    );
  }
}

class _OndaAudio extends StatelessWidget {
  const _OndaAudio();

  @override
  Widget build(BuildContext context) {
    const altos = [8.0, 14.0, 10.0, 16.0, 9.0, 13.0, 7.0];
    return Row(
      children: [
        for (final alto in altos)
          Container(
            width: 2.5,
            height: alto,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: const Color(0xFFF58B56),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
      ],
    );
  }
}

class _BotonGrabar extends StatelessWidget {
  const _BotonGrabar({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const _RayosBoton(),
        const SizedBox(width: 6),
        Expanded(
          child: SizedBox(
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: onPressed == null ? null : Aero.degradadoBoton,
                color: onPressed == null ? Aero.reposo : null,
              ),
              child: TextButton.icon(
                onPressed: onPressed,
                icon: Icon(
                  Icons.mic_rounded,
                  color: onPressed == null ? Aero.secundaria : Colors.white,
                ),
                label: Text(
                  'Grabar tu respuesta',
                  style: TextStyle(
                    color: onPressed == null ? Aero.secundaria : Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        const _RayosBoton(espejo: true),
      ],
    );
  }
}

class _RayosBoton extends StatelessWidget {
  const _RayosBoton({this.espejo = false});

  final bool espejo;

  @override
  Widget build(BuildContext context) {
    return Transform.flip(
      flipX: espejo,
      child: const SizedBox(
        width: 16,
        height: 28,
        child: CustomPaint(painter: _PintorRayosBoton()),
      ),
    );
  }
}

class _PintorRayosBoton extends CustomPainter {
  const _PintorRayosBoton();

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = const Color(0xFFFF8A3D)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(size.width, size.height * 0.2), Offset(0, size.height * 0.45), trazo);
    canvas.drawLine(Offset(size.width * 0.9, size.height * 0.55), Offset(size.width * 0.1, size.height * 0.7), trazo);
    canvas.drawLine(Offset(size.width * 0.85, size.height * 0.85), Offset(0, size.height), trazo);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GatoReto extends StatelessWidget {
  const _GatoReto();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorGatoReto());
  }
}

class _PintorGatoReto extends CustomPainter {
  const _PintorGatoReto();

  @override
  void paint(Canvas canvas, Size size) {
    final naranja = Paint()..color = const Color(0xFFFF9A45);
    final crema = Paint()..color = const Color(0xFFFFF6EC);
    final rosa = Paint()..color = const Color(0xFFFF8FA0);
    final negro = Paint()..color = const Color(0xFF2A211C);
    final cx = size.width * 0.48;
    final cy = size.height * 0.58;

    final rayo = Paint()
      ..color = const Color(0xFFFFC14D)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx - 8, 8), Offset(cx - 14, 0), rayo);
    canvas.drawLine(Offset(cx + 4, 6), Offset(cx + 6, 0), rayo);
    canvas.drawLine(Offset(cx + 16, 10), Offset(cx + 24, 2), rayo);

    final orejaIzq = Path()
      ..moveTo(cx - 22, cy - 10)
      ..lineTo(cx - 16, cy - 30)
      ..lineTo(cx - 4, cy - 14)
      ..close();
    final orejaDer = Path()
      ..moveTo(cx + 4, cy - 14)
      ..lineTo(cx + 18, cy - 30)
      ..lineTo(cx + 24, cy - 8)
      ..close();
    canvas.drawPath(orejaIzq, naranja);
    canvas.drawPath(orejaDer, naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 52, height: 42), naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 8), width: 30, height: 18), crema);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx - 10, cy - 2), width: 16, height: 10),
        const Radius.circular(4),
      ),
      negro,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx + 10, cy - 2), width: 16, height: 10),
        const Radius.circular(4),
      ),
      negro,
    );
    canvas.drawLine(
      Offset(cx - 2, cy - 2),
      Offset(cx + 2, cy - 2),
      Paint()
        ..color = const Color(0xFF2A211C)
        ..strokeWidth = 2,
    );

    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 10), width: 12, height: 8), rosa);
    canvas.drawCircle(Offset(cx - 16, cy + 6), 3, rosa);
    canvas.drawCircle(Offset(cx + 16, cy + 6), 3, rosa);

    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + 22, cy - 8), width: 16, height: 18),
      naranja,
    );
    canvas.drawCircle(Offset(cx + 20, cy - 12), 2, crema);
    canvas.drawCircle(Offset(cx + 25, cy - 12), 2, crema);

    final corazon = Path()
      ..moveTo(size.width - 10, 28)
      ..cubicTo(size.width - 16, 20, size.width - 22, 26, size.width - 10, 36)
      ..cubicTo(size.width + 2, 26, size.width - 4, 20, size.width - 10, 28);
    canvas.drawPath(corazon, Paint()..color = const Color(0xFFFF7A9A));

    canvas.drawOval(Rect.fromCenter(center: Offset(cx - 16, cy + 22), width: 16, height: 10), crema);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx + 14, cy + 22), width: 16, height: 10), crema);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
