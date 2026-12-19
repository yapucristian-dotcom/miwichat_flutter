import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:crazy_game/game/audio/audio_settings.dart';
import 'package:crazy_game/game/audio/bgm_controller.dart';
import 'package:crazy_game/game/config/game_config.dart';
import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/barra_voz_partida.dart';
import 'package:miwichat_flutter/features/juegos/relampago/relampago_models.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

class RelampagoPartidaPage extends StatefulWidget {
  const RelampagoPartidaPage({super.key, required this.sala});

  final SalaRelampago sala;

  @override
  State<RelampagoPartidaPage> createState() => _RelampagoPartidaPageState();
}

class _RelampagoPartidaPageState extends State<RelampagoPartidaPage> {
  final _reverb = ReverbService();
  final _texto = TextEditingController();
  final _grabadora = AudioRecorder();
  final _reproductor = AudioPlayer();
  final _vistos = <int>{};
  final _cidVistos = <String>{};
  final _audiosTocados = <String>{};
  Timer? _sondeo;
  Timer? _reloj;
  Timer? _timerGrabacion;
  StreamSubscription<void>? _vozTerminada;
  SalaRelampago? _sala;
  PartidaRelampago? _partida;
  final List<ChatRelampago> _chat = [];
  String? _error;
  bool _enviando = false;
  bool _enviandoChat = false;
  bool _grabando = false;
  bool _enviandoVoz = false;
  bool _cerrado = false;
  bool _regresando = false;
  int _segundosGrabados = 0;
  int _contadorVoz = 0;
  bool _historialListo = false;
  DateTime _ahora = DateTime.now();

  /// Contador del sondeo de respaldo y momento del ultimo sondeo, para el
  /// rescate cuando un plazo vence y no llega el aviso del servidor.
  int _ticsSondeo = 0;
  DateTime _ultimoSondeo = DateTime.fromMillisecondsSinceEpoch(0);
  bool _sondeando = false;

  /// Sondeo de respaldo. Las fases las avanza el servidor (`juegos:tic`) y
  /// llegan por websocket, asi que con el socket vivo basta preguntar cada
  /// [_cadaTicsConSocket] segundos: renueva el latido y recoge lo que el
  /// socket hubiera perdido. Sin socket, cada segundo como antes.
  static const _cadaTicsConSocket = 4;

  @override
  void initState() {
    super.initState();
    _sala = widget.sala;
    AudioSettings.instance.addListener(_onMute);
    _vozTerminada = _reproductor.onPlayerComplete.listen((_) {
      BgmController.unduck();
    });
    _escuchar();
    _cargar();
    _sondeo = Timer.periodic(const Duration(seconds: 1), (_) => _ticSondeo());
    _reloj = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) {
        setState(() => _ahora = DateTime.now());
        _rescatarSiVencio();
      }
    });
  }

  void _ticSondeo() {
    _ticsSondeo++;
    if (!_reverb.suscrito || _ticsSondeo % _cadaTicsConSocket == 0) {
      _cargar(silencioso: true);
    }
  }

  /// Si un plazo vencio hace mas de un segundo y nadie nos ha contado la
  /// fase nueva (por ejemplo, el reloj del servidor no esta corriendo), el
  /// sondeo hace de arbitro como antes: como mucho una vez por segundo.
  void _rescatarSiVencio() {
    final partida = _partida;
    if (partida == null || _sondeando) {
      return;
    }
    final hasta = partida.esPregunta ? partida.cierraAt : partida.revelaHasta;
    if (hasta == null) {
      return;
    }
    if (_ahora.difference(hasta) > const Duration(milliseconds: 1200) &&
        _ahora.difference(_ultimoSondeo) > const Duration(seconds: 1)) {
      _cargar(silencioso: true);
    }
  }

  @override
  void dispose() {
    _cerrado = true;
    AudioSettings.instance.removeListener(_onMute);
    _sondeo?.cancel();
    _reloj?.cancel();
    _timerGrabacion?.cancel();
    _vozTerminada?.cancel();
    BgmController.unduck();
    _texto.dispose();
    _grabadora.dispose();
    _reproductor.dispose();
    _reverb.cerrar();
    super.dispose();
  }

  void _onMute() {
    if (AudioSettings.instance.muted) {
      _reproductor.stop();
      BgmController.unduck();
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _escuchar() async {
    final sesion = context.read<SessionController>();
    final token = sesion.token;
    if (token == null) {
      return;
    }
    await _reverb.escucharPrivado(
      token: token,
      tokenActual: () async => sesion.token ?? token,
      canal: 'private-relampago.${widget.sala.id}',
      eventos: {
        'relampago.estado': (data) {
          final crudo = data['partida'];
          if (crudo is! Map || !mounted) {
            return;
          }
          _aplicarPartida(PartidaRelampago.fromJson(asMap(crudo)));
        },
        'relampago.chat': (data) {
          final crudo = data['mensaje'];
          if (crudo is! Map || !mounted) {
            return;
          }
          _agregarChat(ChatRelampago.fromJson(asMap(crudo)), reproducir: true);
        },
        'relampago.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaRelampago.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
          setState(() => _sala = sala);
          if (sala.esperando || sala.terminada) {
            _cerrarPantalla();
          }
        },
      },
    );
  }

  Future<void> _cargar({bool silencioso = false}) async {
    if (_sondeando) {
      return;
    }
    _sondeando = true;
    _ultimoSondeo = DateTime.now();
    try {
      final resultado = await context.read<SessionController>().api.estadoRelampago(widget.sala.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _sala = resultado.sala;
        _error = null;
      });
      if (resultado.partida != null) {
        _aplicarPartida(resultado.partida!);
      }
      for (final linea in resultado.chat) {
        _agregarChat(linea, reproducir: false);
      }
      _historialListo = true;
      if (resultado.sala.esperando || resultado.sala.terminada) {
        _cerrarPantalla();
      }
    } on ApiException catch (error) {
      if (!mounted || silencioso) {
        return;
      }
      setState(() => _error = error.detalle);
    } finally {
      _sondeando = false;
    }
  }

  void _aplicarPartida(PartidaRelampago nueva) {
    final anterior = _partida;
    var lista = nueva;
    if (anterior != null &&
        anterior.ronda == nueva.ronda &&
        nueva.miRespuesta == null &&
        anterior.miRespuesta != null) {
      lista = nueva.copiar(
        miRespuesta: anterior.miRespuesta,
        miAcierto: anterior.miAcierto,
      );
    }
    setState(() => _partida = lista);
  }

  String? _claveAudio(ChatRelampago linea) {
    final cid = linea.cid;
    if (cid != null && cid.isNotEmpty) {
      return 'c:$cid';
    }
    if (linea.id > 0) {
      return 'i:${linea.id}';
    }
    final url = linea.url;
    if (url != null && url.isNotEmpty) {
      return 'u:$url';
    }
    return null;
  }

  void _agregarChat(ChatRelampago linea, {required bool reproducir}) {
    final cid = linea.cid;
    final duplicado = (linea.id > 0 && _vistos.contains(linea.id)) ||
        (cid != null && cid.isNotEmpty && _cidVistos.contains(cid));
    if (!duplicado) {
      if (linea.id > 0) {
        _vistos.add(linea.id);
      }
      if (cid != null && cid.isNotEmpty) {
        _cidVistos.add(cid);
      }
      setState(() {
        _chat.removeWhere((item) => item.id == linea.id && linea.id > 0);
        _chat.add(linea);
        if (_chat.length > 40) {
          _chat.removeRange(0, _chat.length - 40);
        }
      });
    } else if (linea.id > 0) {
      _vistos.add(linea.id);
    }
    if (!linea.esAudio) {
      return;
    }
    final clave = _claveAudio(linea);
    if (!_historialListo && !reproducir) {
      if (clave != null) {
        _audiosTocados.add(clave);
      }
      return;
    }
    if (clave != null && _audiosTocados.contains(clave)) {
      return;
    }
    if (clave != null) {
      _audiosTocados.add(clave);
    }
    _reproducirNota(linea.url ?? '');
  }

  Future<void> _responder(int opcion) async {
    final partida = _partida;
    if (partida == null || !partida.esPregunta || partida.miRespuesta != null || _enviando) {
      return;
    }
    setState(() {
      _enviando = true;
      _partida = partida.copiar(miRespuesta: opcion);
    });
    try {
      final resultado = await context.read<SessionController>().api.responderRelampago(
            widget.sala.id,
            ronda: partida.ronda,
            opcion: opcion,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _sala = resultado.sala;
        _enviando = false;
      });
      if (resultado.partida != null) {
        _aplicarPartida(resultado.partida!);
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _enviando = false);
      if (!error.limiteExcedido) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
      await _cargar(silencioso: true);
    }
  }

  Future<void> _enviarTexto() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _enviandoChat || _grabando) {
      return;
    }
    setState(() => _enviandoChat = true);
    try {
      final linea = await context.read<SessionController>().api.chatRelampago(widget.sala.id, texto);
      if (!mounted) {
        return;
      }
      _texto.clear();
      _agregarChat(linea, reproducir: false);
    } on ApiException catch (error) {
      if (mounted && !error.limiteExcedido) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } finally {
      if (mounted) {
        setState(() => _enviandoChat = false);
      }
    }
  }

  Future<void> _iniciarGrabacion() async {
    if (_cerrado || _grabando || _enviandoVoz) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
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
    final ruta =
        '${dir.path}${Platform.pathSeparator}relampago_${DateTime.now().millisecondsSinceEpoch}.wav';
    await _grabadora.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: ruta,
    );
    if (!mounted || _cerrado) {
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
      if (_segundosGrabados >= GameConfig.maxSpeechAudioSeconds) {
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
    await _subirNota(ruta);
  }

  Future<void> _subirNota(String ruta) async {
    if (_cerrado) {
      return;
    }
    _enviandoVoz = true;
    final yo = context.read<SessionController>().usuario?.id ?? 0;
    final cid = '$yo-${++_contadorVoz}';
    try {
      final linea = await context.read<SessionController>().api.audioRelampago(
            widget.sala.id,
            ruta,
            cid: cid,
            nombre: 'nota.wav',
          );
      if (_cerrado) {
        return;
      }
      _agregarChat(linea, reproducir: true);
    } on ApiException catch (error) {
      if (mounted && !error.limiteExcedido) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo enviar la nota de voz.')),
        );
      }
    } finally {
      _enviandoVoz = false;
    }
  }

  Future<void> _reproducirNota(String url) async {
    if (url.isEmpty || _cerrado || AudioSettings.instance.muted) {
      return;
    }
    try {
      await BgmController.duck();
      await _reproductor.stop();
      await _reproductor.play(UrlSource(url));
    } catch (_) {
      await BgmController.unduck();
    }
  }

  void _cerrarPantalla() {
    if (_regresando || !mounted) {
      return;
    }
    _regresando = true;
    Navigator.of(context).pop();
  }

  Future<void> _salirDeSala() async {
    if (_regresando) {
      return;
    }
    _regresando = true;
    try {
      await context.read<SessionController>().api.salirSalaRelampago(widget.sala.id);
    } on ApiException {
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _lobby() async {
    if (_regresando) {
      return;
    }
    _regresando = true;
    try {
      await context.read<SessionController>().api.terminarPartidaRelampago(widget.sala.id);
    } on ApiException {
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  double _progreso() {
    final partida = _partida;
    if (partida == null || !partida.esPregunta || partida.cierraAt == null) {
      return 0;
    }
    const total = 12.0;
    final queda = partida.cierraAt!.difference(_ahora).inMilliseconds / 1000;
    return (queda / total).clamp(0.0, 1.0);
  }

  int _segundos() {
    final partida = _partida;
    final hasta = partida?.esPregunta == true ? partida?.cierraAt : partida?.revelaHasta;
    if (hasta == null) {
      return 0;
    }
    return hasta.difference(_ahora).inSeconds.clamp(0, 99);
  }

  @override
  Widget build(BuildContext context) {
    final partida = _partida;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _regresando) {
          return;
        }
        _salirDeSala();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: partida == null
              ? Column(
                  children: [
                    _CabeceraRelampago(
                      nombre: _sala?.nombre ?? 'Preguntas relámpago',
                      silenciado: AudioSettings.instance.muted,
                      onSalir: _salirDeSala,
                      onSonido: AudioSettings.instance.toggle,
                    ),
                    Expanded(
                      child: _error != null
                          ? EstadoError(mensaje: _error!, onReintentar: _cargar)
                          : const EstadoCarga(mensaje: 'Cargando pregunta...'),
                    ),
                  ],
                )
              : RelampagoPartidaVista(
                  nombreSala: _sala?.nombre ?? 'Preguntas relámpago',
                  partida: partida,
                  yoId: context.read<SessionController>().usuario?.id,
                  segundos: _segundos(),
                  progreso: partida.esPregunta ? _progreso() : 0,
                  silenciado: AudioSettings.instance.muted,
                  texto: _texto,
                  grabando: _grabando,
                  segundosGrabados: _segundosGrabados,
                  puedeEscribir: !_enviandoChat && !_enviandoVoz,
                  lineas: [
                    for (final linea in _chat)
                      LineaChatPartida(
                        nombre: linea.nombreUsuario,
                        texto: linea.esAudio
                            ? '🔊 nota de voz (${linea.duracion ?? 1}s)'
                            : (linea.texto ?? ''),
                        onTap: linea.esAudio
                            ? () => _reproducirNota(linea.url ?? '')
                            : null,
                      ),
                  ],
                  onSalir: _salirDeSala,
                  onSonido: AudioSettings.instance.toggle,
                  onResponder: _responder,
                  onEnviarTexto: _enviarTexto,
                  onMic: _iniciarGrabacion,
                  onCancelar: _cancelarGrabacion,
                  onEnviarVoz: _detenerYEnviar,
                  onLobby: _lobby,
                ),
        ),
      ),
    );
  }
}

/// Pantalla de Preguntas relámpago mientras se juega.
class RelampagoPartidaVista extends StatelessWidget {
  const RelampagoPartidaVista({
    super.key,
    required this.nombreSala,
    required this.partida,
    required this.segundos,
    required this.progreso,
    required this.silenciado,
    required this.texto,
    required this.grabando,
    required this.segundosGrabados,
    required this.lineas,
    required this.onSalir,
    required this.onSonido,
    required this.onResponder,
    required this.onEnviarTexto,
    required this.onMic,
    required this.onCancelar,
    required this.onEnviarVoz,
    required this.onLobby,
    this.yoId,
    this.puedeEscribir = true,
  });

  final String nombreSala;
  final PartidaRelampago partida;
  final int? yoId;
  final int segundos;
  final double progreso;
  final bool silenciado;
  final TextEditingController texto;
  final bool grabando;
  final int segundosGrabados;
  final bool puedeEscribir;
  final List<LineaChatPartida> lineas;
  final VoidCallback onSalir;
  final VoidCallback onSonido;
  final ValueChanged<int> onResponder;
  final VoidCallback onEnviarTexto;
  final VoidCallback onMic;
  final VoidCallback onCancelar;
  final VoidCallback onEnviarVoz;
  final VoidCallback onLobby;

  @override
  Widget build(BuildContext context) {
    if (partida.esFin) {
      return _ranking();
    }
    return Column(
      children: [
        _CabeceraRelampago(
          nombre: nombreSala,
          silenciado: silenciado,
          onSalir: onSalir,
          onSonido: onSonido,
        ),
        Expanded(child: _pregunta()),
        _BarraRelampago(
          controller: texto,
          grabando: grabando,
          segundos: segundosGrabados,
          puedeEscribir: puedeEscribir,
          lineas: lineas,
          onEnviarTexto: onEnviarTexto,
          onMic: onMic,
          onCancelar: onCancelar,
          onEnviarVoz: onEnviarVoz,
        ),
      ],
    );
  }

  Widget _pregunta() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      children: [
        _TarjetaRelampago(
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.flag_rounded, color: Color(0xFFE25B4A), size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'Ronda ${partida.ronda}/${partida.total}',
                    style: const TextStyle(
                      color: Color(0xFF3D4F8A),
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const Spacer(),
                  const Icon(Icons.timer_outlined, color: Color(0xFFF58B56), size: 20),
                  const SizedBox(width: 4),
                  Text(
                    '${segundos}s',
                    style: const TextStyle(
                      color: Color(0xFFF58B56),
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progreso,
                  minHeight: 10,
                  backgroundColor: const Color(0xFFFFE0CC),
                  color: const Color(0xFFF58B56),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _TarjetaRelampago(
          padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
          child: Row(
            children: [
              const SizedBox(width: 86, height: 86, child: _GatoPregunta()),
              Container(
                width: 1,
                height: 64,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: const Color(0xFFFFD7C2),
              ),
              Expanded(
                child: Text(
                  partida.enunciado,
                  style: const TextStyle(
                    color: Color(0xFF2C3A6B),
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < partida.opciones.length; i++) ...[
          _BotonOpcion(
            texto: partida.opciones[i],
            indice: i,
            partida: partida,
            onTap: () => onResponder(i),
          ),
          const SizedBox(height: 10),
        ],
        if (partida.esResultado) ...[
          const SizedBox(height: 4),
          Text(
            _textoResultado(partida),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Aero.tinta,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (var i = 0; i < partida.puntos.length; i++)
              _PastillaPuntos(fila: partida.puntos[i], azul: i.isOdd),
          ],
        ),
      ],
    );
  }

  Widget _ranking() {
    final gane = yoId != null && partida.ganadores.contains(yoId);
    final orden = [...partida.puntos]
      ..sort((a, b) {
        final porPuntos = b.puntos.compareTo(a.puntos);
        if (porPuntos != 0) return porPuntos;
        return a.nombreUsuario.compareTo(b.nombreUsuario);
      });
    return Stack(
      children: [
        const Positioned.fill(child: _FondoResultado()),
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _CabeceraResultado(gane: gane),
            const SizedBox(height: 8),
            Text(
              partida.ganadores.length > 1
                  ? 'Empate en el primer puesto.'
                  : 'Ganó quien más puntos reunió.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF2C3A6B),
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 18),
            for (var i = 0; i < orden.length; i++) ...[
              _FilaResultado(puesto: i + 1, fila: orden[i]),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 8),
            _BotonLobby(onPressed: onLobby),
          ],
        ),
      ],
    );
  }
}

String _textoResultado(PartidaRelampago partida) {
  final ganadorId = partida.ganadorRondaId;
  if (ganadorId == null) {
    return 'Nadie acertó a tiempo.';
  }
  final ganador = partida.puntos.where((item) => item.usuarioId == ganadorId).firstOrNull;
  return '${ganador?.nombreUsuario ?? 'Alguien'} se llevó el punto.';
}

class _CabeceraRelampago extends StatelessWidget {
  const _CabeceraRelampago({
    required this.nombre,
    required this.silenciado,
    required this.onSalir,
    required this.onSonido,
  });

  final String nombre;
  final bool silenciado;
  final VoidCallback onSalir;
  final VoidCallback onSonido;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          _CirculoIcono(
            tooltip: 'Volver',
            onPressed: onSalir,
            icono: Icons.arrow_back_rounded,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              nombre,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Aero.tinta,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const _RayosRelampago(),
          const SizedBox(width: 6),
          _CirculoIcono(
            tooltip: silenciado ? 'Activar sonido' : 'Silenciar',
            onPressed: onSonido,
            icono: silenciado ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            color: const Color(0xFF5B4B8A),
          ),
          const SizedBox(width: 8),
          Material(
            color: const Color(0xFFFFE0C8),
            borderRadius: BorderRadius.circular(99),
            child: InkWell(
              onTap: onSalir,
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
          ),
        ],
      ),
    );
  }
}

class _CirculoIcono extends StatelessWidget {
  const _CirculoIcono({
    required this.tooltip,
    required this.onPressed,
    required this.icono,
    this.color = Aero.tinta,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icono;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 1,
        shadowColor: Aero.sombra,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icono, color: color),
          ),
        ),
      ),
    );
  }
}

class _TarjetaRelampago extends StatelessWidget {
  const _TarjetaRelampago({required this.child, this.padding});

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

class _PastillaPuntos extends StatelessWidget {
  const _PastillaPuntos({required this.fila, required this.azul});

  final PuntoRelampago fila;
  final bool azul;

  @override
  Widget build(BuildContext context) {
    final fondo = azul ? const Color(0xFFD9ECFF) : const Color(0xFFFFE4CC);
    final tinta = azul ? const Color(0xFF2F6FBF) : const Color(0xFFC46A32);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_rounded, size: 18, color: tinta),
          const SizedBox(width: 6),
          Text(
            '${fila.nombreUsuario}  ${fila.puntos}',
            style: TextStyle(
              color: tinta,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _BotonOpcion extends StatelessWidget {
  const _BotonOpcion({
    required this.texto,
    required this.indice,
    required this.partida,
    required this.onTap,
  });

  final String texto;
  final int indice;
  final PartidaRelampago partida;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bloqueada = !partida.esPregunta || partida.miRespuesta != null;
    final esMia = partida.miRespuesta == indice;
    final esCorrecta = partida.correcta == indice;
    final hayResultado = partida.esResultado || partida.esFin;
    Color fondo = Colors.white;
    Color borde = const Color(0xFFFFE0CC);
    if (hayResultado && esCorrecta) {
      fondo = const Color(0xFFE5F6EA);
      borde = Aero.visto;
    } else if (hayResultado && esMia) {
      fondo = const Color(0xFFFFE8EA);
      borde = Aero.error;
    } else if (esMia) {
      fondo = const Color(0xFFFFF1E6);
      borde = Aero.naranjaRico;
    }
    final letra = texto.trim().isEmpty
        ? String.fromCharCode(65 + indice)
        : texto.trim().substring(0, 1).toUpperCase();

    return Material(
      color: fondo,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: bloqueada ? null : onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: borde),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFF58B56),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  letra,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  texto,
                  style: TextStyle(
                    color: bloqueada && !esMia && !(esCorrecta && hayResultado)
                        ? Aero.secundaria
                        : const Color(0xFF2C3A6B),
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (hayResultado && esCorrecta)
                const Icon(Icons.check_circle_outline, color: Aero.visto)
              else if (hayResultado && esMia)
                const Icon(Icons.cancel_outlined, color: Aero.error)
              else if (esMia)
                const Icon(Icons.radio_button_checked, color: Aero.acento),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarraRelampago extends StatelessWidget {
  const _BarraRelampago({
    required this.controller,
    required this.grabando,
    required this.segundos,
    required this.lineas,
    required this.onEnviarTexto,
    required this.onMic,
    required this.onCancelar,
    required this.onEnviarVoz,
    required this.puedeEscribir,
  });

  final TextEditingController controller;
  final bool grabando;
  final int segundos;
  final bool puedeEscribir;
  final List<LineaChatPartida> lineas;
  final VoidCallback onEnviarTexto;
  final VoidCallback onMic;
  final VoidCallback onCancelar;
  final VoidCallback onEnviarVoz;

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    final visibles = lineas.length > 3 ? lineas.sublist(lineas.length - 3) : lineas;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 4, 12, 10 + teclado),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (visibles.isNotEmpty) ...[
            _HistorialRelampago(lineas: visibles),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: 48,
            child: grabando ? _grabacion() : _texto(),
          ),
        ],
      ),
    );
  }

  Widget _texto() {
    return Row(
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF2C3348),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white70, size: 18),
                Expanded(
                  child: TextField(
                    controller: controller,
                    enabled: puedeEscribir,
                    maxLength: GameConfig.maxSpeechChars,
                    maxLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: puedeEscribir ? (_) => onEnviarTexto() : null,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    cursorColor: Colors.white,
                    decoration: const InputDecoration(
                      hintText: 'Escribe...',
                      hintStyle: TextStyle(color: Colors.white54),
                      counterText: '',
                      border: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _BotonChat(
          color: const Color(0xFF3D8BFF),
          onTap: puedeEscribir ? onMic : null,
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.mic_rounded, color: Colors.white, size: 16),
              Text('MIC', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 10)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _BotonChat(
          color: const Color(0xFFFFC44D),
          ancho: 92,
          onTap: puedeEscribir ? onEnviarTexto : null,
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.send_rounded, color: Color(0xFF3A2A12), size: 16),
              SizedBox(width: 4),
              Text('ENVIAR', style: TextStyle(color: Color(0xFF3A2A12), fontWeight: FontWeight.w900, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _grabacion() {
    final tope = GameConfig.maxSpeechAudioSeconds;
    return Row(
      children: [
        _BotonChat(
          color: const Color(0xFFE25B4A),
          onTap: onCancelar,
          child: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF2C3348),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Center(
              child: Text(
                'Grabando $segundos / $tope s',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _BotonChat(
          color: const Color(0xFFFFC44D),
          ancho: 92,
          onTap: onEnviarVoz,
          child: const Text(
            'ENVIAR',
            style: TextStyle(color: Color(0xFF3A2A12), fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }
}

class _BotonChat extends StatelessWidget {
  const _BotonChat({
    required this.color,
    required this.onTap,
    required this.child,
    this.ancho = 52,
  });

  final Color color;
  final VoidCallback? onTap;
  final Widget child;
  final double ancho;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ancho,
      height: 48,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _HistorialRelampago extends StatelessWidget {
  const _HistorialRelampago({required this.lineas});

  final List<LineaChatPartida> lineas;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final linea in lineas)
              GestureDetector(
                onTap: linea.onTap,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '${linea.nombre}: ${linea.texto}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Aero.tinta,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RayosRelampago extends StatelessWidget {
  const _RayosRelampago();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 16,
      height: 24,
      child: CustomPaint(painter: _PintorRayosRelampago()),
    );
  }
}

class _PintorRayosRelampago extends CustomPainter {
  const _PintorRayosRelampago();

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = const Color(0xFFFF8A3D)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, size.height * 0.7), Offset(size.width * 0.7, size.height * 0.15), trazo);
    canvas.drawLine(Offset(size.width * 0.25, size.height), Offset(size.width, size.height * 0.45), trazo);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GatoPregunta extends StatelessWidget {
  const _GatoPregunta();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorGatoPregunta());
  }
}

class _PintorGatoPregunta extends CustomPainter {
  const _PintorGatoPregunta();

  @override
  void paint(Canvas canvas, Size size) {
    final naranja = Paint()..color = const Color(0xFFFF9A45);
    final crema = Paint()..color = const Color(0xFFFFF6EC);
    final rosa = Paint()..color = const Color(0xFFFF8FA0);
    final tinta = Paint()..color = const Color(0xFF3A2418);
    final cx = size.width * 0.46;
    final cy = size.height * 0.58;

    final rayo = Paint()
      ..color = const Color(0xFFFFC14D)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx + 8, 10), Offset(cx + 4, 2), rayo);
    canvas.drawLine(Offset(cx + 18, 12), Offset(cx + 24, 4), rayo);

    final orejaIzq = Path()
      ..moveTo(cx - 22, cy - 8)
      ..lineTo(cx - 16, cy - 28)
      ..lineTo(cx - 4, cy - 12)
      ..close();
    final orejaDer = Path()
      ..moveTo(cx + 4, cy - 12)
      ..lineTo(cx + 16, cy - 28)
      ..lineTo(cx + 22, cy - 6)
      ..close();
    canvas.drawPath(orejaIzq, naranja);
    canvas.drawPath(orejaDer, naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 50, height: 40), naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 7), width: 28, height: 16), crema);
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx - 8, cy - 2), width: 8, height: 6),
      3.4,
      2.4,
      false,
      Paint()
        ..color = const Color(0xFF3A2418)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx + 8, cy - 2), width: 8, height: 6),
      3.5,
      2.4,
      false,
      Paint()
        ..color = const Color(0xFF3A2418)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(cx, cy + 5), 1.6, tinta);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 11), width: 12, height: 8), rosa);
    canvas.drawCircle(Offset(cx - 14, cy + 5), 3, rosa);
    canvas.drawCircle(Offset(cx + 14, cy + 5), 3, rosa);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx + 22, cy - 10), width: 16, height: 18), naranja);
    canvas.drawCircle(Offset(cx + 20, cy - 14), 2, crema);
    canvas.drawCircle(Offset(cx + 25, cy - 14), 2, crema);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx - 14, cy + 20), width: 14, height: 9), crema);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx + 12, cy + 20), width: 14, height: 9), crema);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CabeceraResultado extends StatelessWidget {
  const _CabeceraResultado({required this.gane});

  final bool gane;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 210,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Positioned(
            top: 0,
            child: SizedBox(width: 128, height: 118, child: CustomPaint(painter: _PintorCopaRelampago())),
          ),
          const Positioned(
            left: 4,
            bottom: 18,
            child: SizedBox(width: 108, height: 100, child: _GatoVictoria()),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 8,
            child: CustomPaint(
              painter: _PintorCinta(gane: gane),
              child: SizedBox(
                height: 72,
                child: Center(
                  child: Text(
                    gane ? '¡Ganaste!' : 'Resultado final',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 32,
                      shadows: [
                        Shadow(color: Color(0xAA8A3A12), offset: Offset(0, 2), blurRadius: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaResultado extends StatelessWidget {
  const _FilaResultado({required this.puesto, required this.fila});

  final int puesto;
  final PuntoRelampago fila;

  @override
  Widget build(BuildContext context) {
    final primero = puesto == 1;
    final fondo = primero ? const Color(0xFFFFF1D6) : const Color(0xFFE7F2FF);
    final puntosFondo = primero ? const Color(0xFFFFE0B0) : const Color(0xFFD3E6FF);
    final puntosTinta = primero ? const Color(0xFFE07A2A) : const Color(0xFF2F6FBF);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Row(
          children: [
            _InsigniaPuesto(puesto: puesto),
            const SizedBox(width: 8),
            UserAvatar(
              url: fila.fotoPerfilUrl,
              nombre: fila.nombreUsuario,
              radio: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                fila.nombreUsuario,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF2C3A6B),
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: puntosFondo,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${fila.puntos} pts',
                style: TextStyle(
                  color: puntosTinta,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BotonLobby extends StatelessWidget {
  const _BotonLobby({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const _RayosResultado(),
        const SizedBox(width: 6),
        Expanded(
          child: SizedBox(
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: Aero.degradadoBoton,
              ),
              child: TextButton.icon(
                onPressed: onPressed,
                icon: const Icon(Icons.home_rounded, color: Colors.white),
                label: const Text(
                  'Volver al lobby',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        const _RayosResultado(espejo: true),
      ],
    );
  }
}

class _RayosResultado extends StatelessWidget {
  const _RayosResultado({this.espejo = false});

  final bool espejo;

  @override
  Widget build(BuildContext context) {
    return Transform.flip(
      flipX: espejo,
      child: const SizedBox(
        width: 18,
        height: 28,
        child: CustomPaint(painter: _PintorRayosResultado()),
      ),
    );
  }
}

class _PintorRayosResultado extends CustomPainter {
  const _PintorRayosResultado();

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = const Color(0xFFFFC14D)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(size.width, size.height * 0.15), Offset(0, size.height * 0.4), trazo);
    canvas.drawLine(Offset(size.width, size.height * 0.5), Offset(size.width * 0.15, size.height * 0.55), trazo);
    canvas.drawLine(Offset(size.width * 0.9, size.height * 0.85), Offset(0, size.height), trazo);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FondoResultado extends StatelessWidget {
  const _FondoResultado();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorFondoResultado());
  }
}

class _PintorFondoResultado extends CustomPainter {
  const _PintorFondoResultado();

  @override
  void paint(Canvas canvas, Size size) {
    const colores = [
      Color(0xFFFFD54A),
      Color(0xFF5BA8FF),
      Color(0xFFFF8A65),
      Color(0xFF7ED6A5),
      Color(0xFFC59BFF),
    ];
    final piezas = <(double, double, double)>[
      (0.08, 0.08, 0.4),
      (0.18, 0.16, -0.5),
      (0.82, 0.07, 0.6),
      (0.92, 0.14, -0.3),
      (0.12, 0.28, 0.8),
      (0.88, 0.26, -0.7),
      (0.06, 0.42, 0.2),
      (0.94, 0.40, 0.5),
    ];
    for (var i = 0; i < piezas.length; i++) {
      final pieza = piezas[i];
      canvas.save();
      canvas.translate(size.width * pieza.$1, size.height * pieza.$2);
      canvas.rotate(pieza.$3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -8, 8, 16), const Radius.circular(2)),
        Paint()..color = colores[i % colores.length],
      );
      canvas.restore();
    }

    final nube = Paint()..color = const Color(0xCCFFFFFF);
    canvas.drawCircle(Offset(size.width * 0.12, size.height * 0.96), 46, nube);
    canvas.drawCircle(Offset(size.width * 0.28, size.height * 0.98), 36, nube);
    canvas.drawCircle(Offset(size.width * 0.86, size.height * 0.97), 42, nube);
    canvas.drawCircle(Offset(size.width * 0.72, size.height), 30, nube);

    final huella = Paint()..color = const Color(0x44F0B48A);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(size.width * 0.78, size.height * 0.90), width: 18, height: 14),
      huella,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PintorCinta extends CustomPainter {
  const _PintorCinta({required this.gane});

  final bool gane;

  @override
  void paint(Canvas canvas, Size size) {
    final cinta = Paint()
      ..shader = LinearGradient(
        colors: gane
            ? const [Color(0xFFFFC44D), Color(0xFFF5A623)]
            : const [Color(0xFF8EB6E8), Color(0xFF5B8FCF)],
      ).createShader(Offset.zero & size);
    final path = Path()
      ..moveTo(18, 10)
      ..lineTo(size.width - 18, 10)
      ..lineTo(size.width - 4, size.height * 0.5)
      ..lineTo(size.width - 18, size.height - 10)
      ..lineTo(18, size.height - 10)
      ..lineTo(4, size.height * 0.5)
      ..close();
    canvas.drawPath(path, cinta);
    final pliegue = Paint()..color = const Color(0x55FFFFFF);
    canvas.drawRect(Rect.fromLTWH(28, 16, size.width - 56, 8), pliegue);
  }

  @override
  bool shouldRepaint(covariant _PintorCinta oldDelegate) => oldDelegate.gane != gane;
}

class _PintorCopaRelampago extends CustomPainter {
  const _PintorCopaRelampago();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final oro = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFE7A0), Color(0xFFF5B942), Color(0xFFE08A12)],
      ).createShader(Offset.zero & size);
    final asa = Paint()
      ..color = const Color(0xFFF0B429)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeCap = StrokeCap.round;
    final rayo = Paint()
      ..color = const Color(0x66FFE08A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.5, h * 0.02), Offset(w * 0.5, h * 0.16), rayo);
    canvas.drawLine(Offset(w * 0.28, h * 0.08), Offset(w * 0.36, h * 0.18), rayo);
    canvas.drawLine(Offset(w * 0.72, h * 0.08), Offset(w * 0.64, h * 0.18), rayo);

    final copa = Path()
      ..moveTo(w * 0.30, h * 0.20)
      ..lineTo(w * 0.70, h * 0.20)
      ..quadraticBezierTo(w * 0.76, h * 0.46, w * 0.60, h * 0.56)
      ..lineTo(w * 0.40, h * 0.56)
      ..quadraticBezierTo(w * 0.24, h * 0.46, w * 0.30, h * 0.20)
      ..close();
    canvas.drawPath(copa, oro);
    canvas.drawArc(Rect.fromLTWH(w * 0.06, h * 0.22, w * 0.26, h * 0.28), -1.2, 2.4, false, asa);
    canvas.drawArc(Rect.fromLTWH(w * 0.68, h * 0.22, w * 0.26, h * 0.28), 1.9, 2.4, false, asa);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.44, h * 0.55, w * 0.12, h * 0.14), const Radius.circular(3)),
      oro,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.28, h * 0.68, w * 0.44, h * 0.10), Radius.circular(w * 0.04)),
      oro,
    );
    final estrella = Path()
      ..moveTo(w * 0.50, h * 0.28)
      ..lineTo(w * 0.54, h * 0.38)
      ..lineTo(w * 0.64, h * 0.38)
      ..lineTo(w * 0.56, h * 0.44)
      ..lineTo(w * 0.59, h * 0.54)
      ..lineTo(w * 0.50, h * 0.48)
      ..lineTo(w * 0.41, h * 0.54)
      ..lineTo(w * 0.44, h * 0.44)
      ..lineTo(w * 0.36, h * 0.38)
      ..lineTo(w * 0.46, h * 0.38)
      ..close();
    canvas.drawPath(estrella, Paint()..color = const Color(0xFFFFF8E4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _InsigniaPuesto extends StatelessWidget {
  const _InsigniaPuesto({required this.puesto});

  final int puesto;

  @override
  Widget build(BuildContext context) {
    final fondo = puesto == 1
        ? const Color(0xFFF5B942)
        : puesto == 2
            ? const Color(0xFFC5D0DE)
            : const Color(0xFFE0A36A);
    return SizedBox(
      width: 42,
      height: 42,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
            child: Text(
              '$puesto',
              style: const TextStyle(
                color: Color(0xFF3A2A12),
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ),
          if (puesto == 1)
            const Positioned(
              top: 0,
              child: Icon(Icons.workspace_premium_rounded, size: 16, color: Color(0xFFE08A12)),
            ),
        ],
      ),
    );
  }
}

class _GatoVictoria extends StatelessWidget {
  const _GatoVictoria();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorGatoVictoria());
  }
}

class _PintorGatoVictoria extends CustomPainter {
  const _PintorGatoVictoria();

  @override
  void paint(Canvas canvas, Size size) {
    final naranja = Paint()..color = const Color(0xFFFF9A45);
    final crema = Paint()..color = const Color(0xFFFFF6EC);
    final rosa = Paint()..color = const Color(0xFFFF8FA0);
    final cx = size.width * 0.48;
    final cy = size.height * 0.58;
    final orejaIzq = Path()
      ..moveTo(cx - 24, cy - 8)
      ..lineTo(cx - 16, cy - 30)
      ..lineTo(cx - 4, cy - 12)
      ..close();
    final orejaDer = Path()
      ..moveTo(cx + 4, cy - 12)
      ..lineTo(cx + 16, cy - 30)
      ..lineTo(cx + 24, cy - 6)
      ..close();
    canvas.drawPath(orejaIzq, naranja);
    canvas.drawPath(orejaDer, naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 56, height: 46), naranja);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 8), width: 30, height: 18), crema);
    final ojo = Paint()
      ..color = const Color(0xFF3A2418)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: Offset(cx - 9, cy - 2), width: 8, height: 6), 3.4, 2.4, false, ojo);
    canvas.drawArc(Rect.fromCenter(center: Offset(cx + 9, cy - 2), width: 8, height: 6), 3.5, 2.4, false, ojo);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy + 12), width: 14, height: 10), rosa);
    canvas.drawCircle(Offset(cx - 16, cy + 6), 3.2, rosa);
    canvas.drawCircle(Offset(cx + 16, cy + 6), 3.2, rosa);
    canvas.drawOval(Rect.fromCenter(center: Offset(cx + 26, cy - 8), width: 16, height: 20), naranja);
    canvas.drawCircle(Offset(cx + 23, cy - 12), 2.2, crema);
    canvas.drawCircle(Offset(cx + 29, cy - 12), 2.2, crema);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
