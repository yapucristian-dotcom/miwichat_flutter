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
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

class DibujoPartidaPage extends StatefulWidget {
  const DibujoPartidaPage({super.key, required this.sala});

  final SalaDibujo sala;

  @override
  State<DibujoPartidaPage> createState() => _DibujoPartidaPageState();
}

class _DibujoPartidaPageState extends State<DibujoPartidaPage> {
  static const _colores = [
    '#1A1A1A',
    '#C62828',
    '#1565C0',
    '#2E7D32',
    '#EF6C00',
    '#6D4C41',
  ];

  final _reverb = ReverbService();
  final _texto = TextEditingController();
  final _adivinanza = TextEditingController();
  final _grabadora = AudioRecorder();
  final _reproductor = AudioPlayer();
  final _vistos = <int>{};
  final _cidVistos = <String>{};
  final _audiosTocados = <String>{};
  final _trazosVistos = <int>{};
  Timer? _sondeo;
  Timer? _reloj;
  Timer? _timerGrabacion;
  StreamSubscription<void>? _vozTerminada;
  SalaDibujo? _sala;
  PartidaDibujo? _partida;
  final List<ChatDibujo> _chat = [];
  final List<TrazoDibujo> _trazos = [];

  /// Ultimo id de trazo que el servidor nos confirmo por sondeo. Solo lo
  /// avanza el HTTP (que llega en orden), no el socket, para que un trazo
  /// adelantado por websocket no deje un hueco en el respaldo.
  int _ultimoTrazoSondeo = 0;

  /// Contador del sondeo de respaldo y momento del ultimo sondeo, para el
  /// rescate cuando un plazo vence y no llega el aviso del servidor.
  int _ticsSondeo = 0;
  DateTime _ultimoSondeo = DateTime.fromMillisecondsSinceEpoch(0);
  bool _sondeando = false;
  int _contadorCid = 0;
  List<({double x, double y})> _actual = [];
  String _color = '#1A1A1A';
  int _grosor = 4;
  String? _error;
  bool _enviandoChat = false;
  bool _enviandoAdivinar = false;
  bool _grabando = false;
  bool _enviandoVoz = false;
  bool _cerrado = false;
  bool _regresando = false;
  int _segundosGrabados = 0;
  int _contadorVoz = 0;
  bool _historialListo = false;
  DateTime _ahora = DateTime.now();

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

  /// Sondeo de respaldo. Las fases las avanza el servidor (`juegos:tic`) y
  /// llegan por websocket, asi que con el socket vivo basta preguntar cada
  /// [_cadaTicsConSocket] segundos: renueva el latido y recoge lo que el
  /// socket hubiera perdido. Sin socket, cada segundo como antes.
  static const _cadaTicsConSocket = 4;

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
    final hasta = partida.esDibujo ? partida.cierraAt : partida.revelaHasta;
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
    _adivinanza.dispose();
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
      canal: 'private-dibujo.${widget.sala.id}',
      eventos: {
        'dibujo.estado': (data) {
          final crudo = data['partida'];
          if (crudo is! Map || !mounted) {
            return;
          }
          _aplicarPartida(PartidaDibujo.fromJson(asMap(crudo)));
        },
        'dibujo.trazo': (data) {
          if (!mounted) {
            return;
          }
          if (data['borrar'] == true) {
            setState(() {
              _trazos.clear();
              _trazosVistos.clear();
              _actual = [];
            });
            return;
          }
          final crudo = data['trazo'];
          if (crudo is Map) {
            _agregarTrazo(TrazoDibujo.fromJson(asMap(crudo)));
          }
        },
        // El dibujante manda el trazo directo a los demas por el socket, sin
        // pasar por Laravel: se pinta en decenas de ms como provisional y
        // luego lo confirma el evento del servidor (mismo `cid`).
        'client-trazo': (data) {
          if (!mounted) {
            return;
          }
          final autor = asInt(data['usuario_id']);
          final dibujante = _partida?.dibujanteId;
          final yo = sesion.usuario?.id;
          if (autor == null || autor == yo || dibujante == null || autor != dibujante) {
            return;
          }
          final crudo = data['trazo'];
          if (crudo is! Map) {
            return;
          }
          final trazo = TrazoDibujo.fromJson(asMap(crudo));
          final cid = trazo.cid;
          if (cid == null || cid.isEmpty || trazo.puntos.length < 2) {
            return;
          }
          if (_trazos.any((item) => item.cid == cid)) {
            return;
          }
          _agregarTrazo(
            TrazoDibujo(
              id: -DateTime.now().millisecondsSinceEpoch,
              color: trazo.color,
              grosor: trazo.grosor,
              puntos: trazo.puntos,
              cid: cid,
            ),
          );
        },
        'dibujo.chat': (data) {
          final crudo = data['mensaje'];
          if (crudo is! Map || !mounted) {
            return;
          }
          _agregarChat(ChatDibujo.fromJson(asMap(crudo)), reproducir: true);
        },
        'dibujo.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted) {
            return;
          }
          final sala = SalaDibujo.fromJson(asMap(crudo), yoId: sesion.usuario?.id);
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
      final resultado = await context.read<SessionController>().api.estadoDibujo(
            widget.sala.id,
            despuesTrazoId: _ultimoTrazoSondeo,
          );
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
      _integrarTrazos(
        resultado.trazos,
        desde: resultado.trazosDesde,
        ultimo: resultado.trazosUltimo,
      );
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

  void _aplicarPartida(PartidaDibujo nueva) {
    final anterior = _partida;
    var lista = nueva;
    if (anterior != null &&
        anterior.ronda == nueva.ronda &&
        (nueva.palabra == null || nueva.palabra!.isEmpty) &&
        anterior.palabra != null &&
        anterior.palabra!.isNotEmpty) {
      lista = nueva.copiar(
        palabra: anterior.palabra,
        soyDibujante: anterior.soyDibujante || nueva.soyDibujante,
      );
    }
    if (anterior != null && anterior.ronda != nueva.ronda) {
      _trazos.clear();
      _trazosVistos.clear();
      _actual = [];
    }
    setState(() => _partida = lista);
  }

  /// Aplica la respuesta incremental del sondeo. [desde] es el primer id
  /// vigente en el servidor: todo lo anterior se borro. [ultimo] es el ultimo
  /// id asignado: si es menor que lo que conocemos, la secuencia se reinicio
  /// y hay que empezar de cero.
  void _integrarTrazos(List<TrazoDibujo> nuevos, {required int desde, required int ultimo}) {
    var cambio = false;
    if (ultimo < _ultimoTrazoSondeo) {
      _ultimoTrazoSondeo = 0;
      if (_trazos.any((item) => item.id > 0)) {
        _trazos.removeWhere((item) => item.id > 0);
        _trazosVistos.clear();
        cambio = true;
      }
    }
    final antes = _trazos.length;
    _trazos.removeWhere((item) => item.id > 0 && item.id < desde);
    _trazosVistos.removeWhere((id) => id < desde);
    // Un provisional que lleva mas de 10 s sin confirmarse no va a llegar
    // (el HTTP fallo o el dibujante se fue): fuera, que no ensucie el lienzo.
    final caducado = DateTime.now().millisecondsSinceEpoch - 10000;
    _trazos.removeWhere((item) => item.provisional && -item.id < caducado);
    cambio = cambio || _trazos.length != antes;

    for (final trazo in nuevos) {
      if (trazo.id > 0 && !_trazosVistos.contains(trazo.id)) {
        _trazosVistos.add(trazo.id);
        _quitarProvisional(trazo.cid);
        _trazos.add(trazo);
        cambio = true;
      }
    }
    _ultimoTrazoSondeo = ultimo;

    if (cambio && mounted) {
      setState(() {});
    }
  }

  void _agregarTrazo(TrazoDibujo trazo) {
    if (trazo.id > 0 && _trazosVistos.contains(trazo.id)) {
      return;
    }
    if (trazo.id > 0) {
      _trazosVistos.add(trazo.id);
    }
    setState(() {
      if (trazo.id > 0) {
        _quitarProvisional(trazo.cid);
      }
      _trazos.add(trazo);
    });
  }

  /// Al confirmarse un trazo, retira el provisional que lo anticipo (mismo
  /// `cid`). Los confirmados sin `cid` vienen de clientes antiguos: para no
  /// dejar dobles, retiran cualquier provisional sin `cid` (el local viejo).
  void _quitarProvisional(String? cid) {
    if (cid != null && cid.isNotEmpty) {
      _trazos.removeWhere((item) => item.provisional && item.cid == cid);
    } else {
      _trazos.removeWhere((item) => item.provisional && item.cid == null);
    }
  }

  String? _claveAudio(ChatDibujo linea) {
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

  void _agregarChat(ChatDibujo linea, {required bool reproducir}) {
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

  /// Pinta el trazo en local, lo adelanta a los demas por el socket y lo
  /// manda a Laravel, que es quien lo guarda y lo confirma a todos.
  void _terminarTrazo(List<({double x, double y})> puntos) {
    final recorte = puntos.length > 80 ? _muestrear(puntos, 80) : puntos;
    final yo = context.read<SessionController>().usuario?.id ?? 0;
    final cid = '$yo-${DateTime.now().millisecondsSinceEpoch}-${++_contadorCid}';
    final local = TrazoDibujo(
      id: -DateTime.now().millisecondsSinceEpoch,
      color: _color,
      grosor: _grosor,
      puntos: recorte,
      cid: cid,
    );
    setState(() {
      _actual = [];
      _trazos.add(local);
    });
    _reverb.emitir('trazo', {
      'usuario_id': yo,
      'trazo': local.toJson(),
    });
    _enviarTrazo(local);
  }

  Future<void> _enviarTrazo(TrazoDibujo local) async {
    if (local.puntos.length < 2) {
      return;
    }
    try {
      final trazo = await context.read<SessionController>().api.trazoDibujo(
            widget.sala.id,
            color: local.color,
            grosor: local.grosor,
            puntos: local.puntos,
            cid: local.cid,
          );
      if (!mounted) {
        return;
      }
      _agregarTrazo(trazo);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      // No se guardo: que tampoco se quede pintado como si si.
      setState(() => _trazos.remove(local));
      if (!error.limiteExcedido) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  List<({double x, double y})> _muestrear(List<({double x, double y})> puntos, int maximo) {
    if (puntos.length <= maximo) {
      return puntos;
    }
    final salto = (puntos.length - 1) / (maximo - 1);
    return [
      for (var i = 0; i < maximo; i++) puntos[(i * salto).round().clamp(0, puntos.length - 1)],
    ];
  }

  Future<void> _borrarLienzo() async {
    try {
      await context.read<SessionController>().api.borrarDibujo(widget.sala.id);
      if (mounted) {
        setState(() {
          _trazos.clear();
          _trazosVistos.clear();
          _actual = [];
        });
      }
    } on ApiException catch (error) {
      if (mounted && !error.limiteExcedido) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _adivinar() async {
    final partida = _partida;
    final texto = _adivinanza.text.trim();
    if (partida == null || !partida.esDibujo || partida.soyDibujante || texto.isEmpty || _enviandoAdivinar) {
      return;
    }
    setState(() => _enviandoAdivinar = true);
    try {
      final resultado = await context.read<SessionController>().api.adivinarDibujo(
            widget.sala.id,
            ronda: partida.ronda,
            texto: texto,
          );
      if (!mounted) {
        return;
      }
      _adivinanza.clear();
      setState(() {
        _sala = resultado.sala;
        _enviandoAdivinar = false;
      });
      if (resultado.partida != null) {
        _aplicarPartida(resultado.partida!);
      }
      if (!resultado.acierto) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No es esa palabra.')),
        );
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _enviandoAdivinar = false);
      if (!error.limiteExcedido) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.detalle)));
      }
    }
  }

  Future<void> _enviarTexto() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _enviandoChat || _grabando) {
      return;
    }
    setState(() => _enviandoChat = true);
    try {
      final linea = await context.read<SessionController>().api.chatDibujo(widget.sala.id, texto);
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
        '${dir.path}${Platform.pathSeparator}dibujo_${DateTime.now().millisecondsSinceEpoch}.wav';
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
      final linea = await context.read<SessionController>().api.audioDibujo(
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
      await context.read<SessionController>().api.salirSalaDibujo(widget.sala.id);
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
      await context.read<SessionController>().api.terminarPartidaDibujo(widget.sala.id);
    } on ApiException {
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  double _progreso() {
    final partida = _partida;
    if (partida == null || !partida.esDibujo || partida.cierraAt == null) {
      return 0;
    }
    const total = 60.0;
    final queda = partida.cierraAt!.difference(_ahora).inMilliseconds / 1000;
    return (queda / total).clamp(0.0, 1.0);
  }

  int _segundos() {
    final partida = _partida;
    final hasta = partida?.esDibujo == true ? partida?.cierraAt : partida?.revelaHasta;
    if (hasta == null) {
      return 0;
    }
    return hasta.difference(_ahora).inSeconds.clamp(0, 99);
  }

  bool get _puedoDibujar {
    final partida = _partida;
    return partida != null && partida.esDibujo && partida.soyDibujante;
  }

  void _inicioTrazo(({double x, double y}) punto) {
    setState(() => _actual = [punto]);
  }

  void _moverTrazo(({double x, double y}) punto) {
    setState(() => _actual = [..._actual, punto]);
  }

  void _finTrazo() {
    if (_actual.isEmpty) {
      return;
    }
    final puntos = _actual.length == 1 ? [_actual.first, _actual.first] : _actual;
    _terminarTrazo(puntos);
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
        resizeToAvoidBottomInset: true,
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: partida == null
              ? Column(
                  children: [
                    _CabeceraDibujoPartida(
                      nombre: _sala?.nombre ?? 'Dibujo rápido',
                      silenciado: AudioSettings.instance.muted,
                      onSalir: _salirDeSala,
                      onSonido: AudioSettings.instance.toggle,
                    ),
                    Expanded(
                      child: _error != null
                          ? EstadoError(mensaje: _error!, onReintentar: _cargar)
                          : const EstadoCarga(mensaje: 'Preparando el lienzo...'),
                    ),
                  ],
                )
              : DibujoPartidaVista(
                  nombreSala: _sala?.nombre ?? 'Dibujo rápido',
                  partida: partida,
                  segundos: _segundos(),
                  progreso: partida.esDibujo ? _progreso() : 0,
                  silenciado: AudioSettings.instance.muted,
                  trazos: _trazos,
                  trazoActual: _actual,
                  color: _color,
                  grosor: _grosor,
                  colores: _colores,
                  puedoDibujar: _puedoDibujar,
                  adivinanza: _adivinanza,
                  enviandoAdivinar: _enviandoAdivinar,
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
                  onInicioTrazo: _inicioTrazo,
                  onMoverTrazo: _moverTrazo,
                  onFinTrazo: _finTrazo,
                  onColor: (color) => setState(() => _color = color),
                  onGrosor: (grosor) => setState(() => _grosor = grosor),
                  onBorrar: _borrarLienzo,
                  onAdivinar: _adivinar,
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

/// Pantalla de Dibujo rápido mientras se juega.
class DibujoPartidaVista extends StatelessWidget {
  const DibujoPartidaVista({
    super.key,
    required this.nombreSala,
    required this.partida,
    required this.segundos,
    required this.progreso,
    required this.silenciado,
    required this.trazos,
    required this.trazoActual,
    required this.color,
    required this.grosor,
    required this.colores,
    required this.puedoDibujar,
    required this.adivinanza,
    required this.texto,
    required this.grabando,
    required this.segundosGrabados,
    required this.lineas,
    required this.onSalir,
    required this.onSonido,
    required this.onInicioTrazo,
    required this.onMoverTrazo,
    required this.onFinTrazo,
    required this.onColor,
    required this.onGrosor,
    required this.onBorrar,
    required this.onAdivinar,
    required this.onEnviarTexto,
    required this.onMic,
    required this.onCancelar,
    required this.onEnviarVoz,
    required this.onLobby,
    this.enviandoAdivinar = false,
    this.puedeEscribir = true,
  });

  final String nombreSala;
  final PartidaDibujo partida;
  final int segundos;
  final double progreso;
  final bool silenciado;
  final List<TrazoDibujo> trazos;
  final List<({double x, double y})> trazoActual;
  final String color;
  final int grosor;
  final List<String> colores;
  final bool puedoDibujar;
  final TextEditingController adivinanza;
  final bool enviandoAdivinar;
  final TextEditingController texto;
  final bool grabando;
  final int segundosGrabados;
  final bool puedeEscribir;
  final List<LineaChatPartida> lineas;
  final VoidCallback onSalir;
  final VoidCallback onSonido;
  final ValueChanged<({double x, double y})> onInicioTrazo;
  final ValueChanged<({double x, double y})> onMoverTrazo;
  final VoidCallback onFinTrazo;
  final ValueChanged<String> onColor;
  final ValueChanged<int> onGrosor;
  final VoidCallback onBorrar;
  final VoidCallback onAdivinar;
  final VoidCallback onEnviarTexto;
  final VoidCallback onMic;
  final VoidCallback onCancelar;
  final VoidCallback onEnviarVoz;
  final VoidCallback onLobby;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _CabeceraDibujoPartida(
          nombre: nombreSala,
          silenciado: silenciado,
          onSalir: onSalir,
          onSonido: onSonido,
        ),
        Expanded(child: partida.esFin ? _ranking() : _juego()),
        if (!partida.esFin)
          _BarraDibujo(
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

  Widget _juego() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TarjetaDibujoPartida(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Ronda ${partida.ronda}/${partida.total}',
                      style: const TextStyle(
                        color: Color(0xFF2C3A6B),
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF58B56),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '${segundos}s',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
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
                const SizedBox(height: 10),
                Text(
                  partida.soyDibujante
                      ? 'Dibuja: ${partida.palabra ?? '…'}'
                      : 'Pista: ${partida.pista}  ·  Dibuja ${partida.dibujanteNombre ?? 'alguien'}',
                  style: const TextStyle(
                    color: Color(0xFF2C3A6B),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: _lienzo()),
          if (puedoDibujar) ...[
            const SizedBox(height: 10),
            _PaletaDibujo(
              colores: colores,
              color: color,
              grosor: grosor,
              onColor: onColor,
              onGrosor: onGrosor,
              onBorrar: onBorrar,
            ),
          ],
          if (partida.esDibujo && !partida.soyDibujante) ...[
            const SizedBox(height: 12),
            _FilaAdivinar(
              controller: adivinanza,
              enviando: enviandoAdivinar,
              onAdivinar: onAdivinar,
            ),
          ],
          if (partida.esResultado) ...[
            const SizedBox(height: 10),
            Text(
              _textoResultado(partida),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF2C3A6B),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          if (partida.puntos.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final fila in partida.puntos)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _PastillaPuntosDibujo(fila: fila),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _lienzo() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: puedoDibujar
                  ? (details) => onInicioTrazo(_norm(details.localPosition, constraints.biggest))
                  : null,
              onPanUpdate: puedoDibujar
                  ? (details) => onMoverTrazo(_norm(details.localPosition, constraints.biggest))
                  : null,
              onPanEnd: puedoDibujar ? (_) => onFinTrazo() : null,
              child: CustomPaint(
                painter: _LienzoPainter(
                  trazos: [
                    ...trazos,
                    if (trazoActual.isNotEmpty)
                      TrazoDibujo(id: -1, color: color, grosor: grosor, puntos: trazoActual),
                  ],
                ),
                child: const SizedBox.expand(),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _ranking() {
    final orden = [
      for (var i = 0; i < partida.puntos.length; i++) (i, partida.puntos[i]),
    ]..sort((a, b) {
        final porPuntos = b.$2.puntos.compareTo(a.$2.puntos);
        if (porPuntos != 0) {
          return porPuntos;
        }
        return a.$1.compareTo(b.$1);
      });
    return Stack(
      children: [
        const Positioned.fill(child: _FondoResultadoDibujo()),
        ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const SizedBox(
              height: 118,
              child: CustomPaint(painter: _PintorCopaDibujo()),
            ),
            const Text(
              'Resultado final',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF2C3A6B),
                fontWeight: FontWeight.w800,
                fontSize: 28,
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xE6FFFFFF),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    partida.ganadores.length > 1
                        ? 'Empate en el primer puesto.'
                        : 'Ganó quien más puntos reunió.',
                    style: const TextStyle(
                      color: Color(0xFF5B6A99),
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            DecoratedBox(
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
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  children: [
                    for (var i = 0; i < orden.length; i++) ...[
                      _FilaRankingDibujo(puesto: i + 1, fila: orden[i].$2),
                      if (i < orden.length - 1) const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              height: 56,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFB15A), Color(0xFFF58B56)],
                  ),
                ),
                child: TextButton(
                  onPressed: onLobby,
                  child: const Text(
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
          ],
        ),
      ],
    );
  }
}

String _textoResultado(PartidaDibujo partida) {
  final palabra = partida.palabra ?? '';
  if (partida.acertadorId == null) {
    return palabra.isEmpty ? 'Nadie acertó a tiempo.' : 'Nadie acertó. Era $palabra.';
  }
  return '${partida.acertadorNombre ?? 'Alguien'} acertó: $palabra';
}

({double x, double y}) _norm(Offset local, Size size) {
  final x = size.width == 0 ? 0.0 : (local.dx / size.width).clamp(0.0, 1.0);
  final y = size.height == 0 ? 0.0 : (local.dy / size.height).clamp(0.0, 1.0);
  return (x: x, y: y);
}

class _CabeceraDibujoPartida extends StatelessWidget {
  const _CabeceraDibujoPartida({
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
          Tooltip(
            message: silenciado ? 'Activar sonido' : 'Silenciar',
            child: Material(
              color: Colors.white,
              shape: const CircleBorder(),
              elevation: 1,
              shadowColor: Aero.sombra,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onSonido,
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(
                    silenciado ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: const Color(0xFF2C3A6B),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              nombre,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF2C3A6B),
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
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

class _TarjetaDibujoPartida extends StatelessWidget {
  const _TarjetaDibujoPartida({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF2FFF8F4),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: child,
      ),
    );
  }
}

class _FilaAdivinar extends StatelessWidget {
  const _FilaAdivinar({
    required this.controller,
    required this.enviando,
    required this.onAdivinar,
  });

  final TextEditingController controller;
  final bool enviando;
  final VoidCallback onAdivinar;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(99),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: TextField(
              controller: controller,
              enabled: !enviando,
              maxLength: 40,
              maxLines: 1,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onAdivinar(),
              style: const TextStyle(
                color: Color(0xFF2C3A6B),
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                hintText: 'Adivina la palabra',
                hintStyle: TextStyle(
                  color: Color(0xFF8A93B0),
                  fontWeight: FontWeight.w600,
                ),
                counterText: '',
                border: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Tooltip(
          message: 'Adivinar',
          child: Material(
            color: const Color(0xFFF58B56),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enviando ? null : onAdivinar,
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Icon(Icons.check_rounded, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PastillaPuntosDibujo extends StatelessWidget {
  const _PastillaPuntosDibujo({required this.fila});

  final PuntoDibujo fila;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: fila.dibuja ? const Color(0xFF9CC7FF) : const Color(0x00FFFFFF),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        child: Row(
          children: [
            UserAvatar(
              url: fila.fotoPerfilUrl,
              nombre: fila.nombreUsuario,
              radio: 18,
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  fila.nombreUsuario,
                  style: const TextStyle(
                    color: Color(0xFF2C3A6B),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      '${fila.puntos}',
                      style: const TextStyle(
                        color: Color(0xFF2C3A6B),
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    if (fila.dibuja) ...[
                      const SizedBox(width: 8),
                      const Text(
                        'dibuja',
                        style: TextStyle(
                          color: Color(0xFFF58B56),
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaletaDibujo extends StatelessWidget {
  const _PaletaDibujo({
    required this.colores,
    required this.color,
    required this.grosor,
    required this.onColor,
    required this.onGrosor,
    required this.onBorrar,
  });

  final List<String> colores;
  final String color;
  final int grosor;
  final ValueChanged<String> onColor;
  final ValueChanged<int> onGrosor;
  final VoidCallback onBorrar;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xF2FFF8F4),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            for (final item in colores)
              Semantics(
                button: true,
                selected: color == item,
                label: 'Color $item',
                child: GestureDetector(
                  onTap: () => onColor(item),
                  child: Container(
                    width: 24,
                    height: 24,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(
                      color: _colorDe(item),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: color == item ? const Color(0xFF2C3A6B) : Colors.white,
                        width: color == item ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ),
            const Spacer(),
            _BotonGrosor(
              tooltip: 'Grosor fino',
              tamano: 8,
              elegido: grosor == 2,
              onTap: () => onGrosor(2),
            ),
            _BotonGrosor(
              tooltip: 'Grosor medio',
              tamano: 12,
              elegido: grosor == 4,
              onTap: () => onGrosor(4),
            ),
            _BotonGrosor(
              tooltip: 'Grosor grueso',
              tamano: 16,
              elegido: grosor == 8,
              onTap: () => onGrosor(8),
            ),
            IconButton(
              tooltip: 'Borrar lienzo',
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                minimumSize: const Size(32, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
              ),
              onPressed: onBorrar,
              icon: const Icon(Icons.delete_outline, color: Color(0xFF2C3A6B)),
            ),
          ],
        ),
      ),
    );
  }
}

class _BotonGrosor extends StatelessWidget {
  const _BotonGrosor({
    required this.tooltip,
    required this.tamano,
    required this.elegido,
    required this.onTap,
  });

  final String tooltip;
  final double tamano;
  final bool elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        minimumSize: const Size(32, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
      ),
      onPressed: onTap,
      icon: Icon(
        Icons.circle,
        size: tamano,
        color: elegido ? Aero.naranjaRico : const Color(0xFF2C3A6B),
      ),
    );
  }
}

class _FilaRankingDibujo extends StatelessWidget {
  const _FilaRankingDibujo({required this.puesto, required this.fila});

  final int puesto;
  final PuntoDibujo fila;

  @override
  Widget build(BuildContext context) {
    final primero = puesto == 1;
    final borde = primero ? const Color(0xFFF0C36A) : const Color(0xFF9CC7FF);
    final fondo = primero ? const Color(0xFFFFF8EC) : const Color(0xFFF4F8FF);
    final puestoColor = primero ? const Color(0xFFF0B429) : const Color(0xFF5BA8FF);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borde, width: 1.6),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Text(
                '$puesto',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: puestoColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 32,
                  height: 1,
                  shadows: [
                    Shadow(
                      color: puestoColor.withValues(alpha: 0.35),
                      offset: const Offset(0, 2),
                      blurRadius: 0,
                    ),
                  ],
                ),
              ),
            ),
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
                color: const Color(0xFFF58B56),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${fila.puntos} pts',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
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

class _FondoResultadoDibujo extends StatelessWidget {
  const _FondoResultadoDibujo();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _PintorFondoResultadoDibujo());
  }
}

class _PintorFondoResultadoDibujo extends CustomPainter {
  const _PintorFondoResultadoDibujo();

  @override
  void paint(Canvas canvas, Size size) {
    final huella = Paint()..color = const Color(0x55F0B48A);
    void pata(double x, double y, double escala) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * x, size.height * y),
          width: 16 * escala,
          height: 12 * escala,
        ),
        huella,
      );
      canvas.drawCircle(Offset(size.width * x - 8 * escala, size.height * y - 8 * escala), 3.2 * escala, huella);
      canvas.drawCircle(Offset(size.width * x - 2 * escala, size.height * y - 11 * escala), 3.4 * escala, huella);
      canvas.drawCircle(Offset(size.width * x + 5 * escala, size.height * y - 10 * escala), 3.2 * escala, huella);
      canvas.drawCircle(Offset(size.width * x + 10 * escala, size.height * y - 6 * escala), 2.8 * escala, huella);
    }

    pata(0.12, 0.62, 1.1);
    pata(0.88, 0.58, 1);
    pata(0.18, 0.78, 0.9);
    pata(0.82, 0.76, 1.05);
    pata(0.50, 0.88, 0.85);

    final nube = Paint()..color = const Color(0xCCFFFFFF);
    canvas.drawCircle(Offset(size.width * 0.08, size.height * 0.98), 48, nube);
    canvas.drawCircle(Offset(size.width * 0.24, size.height), 38, nube);
    canvas.drawCircle(Offset(size.width * 0.78, size.height * 0.99), 44, nube);
    canvas.drawCircle(Offset(size.width * 0.94, size.height), 36, nube);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PintorCopaDibujo extends CustomPainter {
  const _PintorCopaDibujo();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final cx = w * 0.5;
    final oro = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFE7A0), Color(0xFFF5B942), Color(0xFFE08A12)],
      ).createShader(Rect.fromLTWH(cx - 48, 8, 96, 104));
    final asa = Paint()
      ..color = const Color(0xFFF0B429)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final brillo = Paint()
      ..color = const Color(0x88FFE08A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, 6), Offset(cx, 18), brillo);
    canvas.drawLine(Offset(cx - 28, 12), Offset(cx - 18, 22), brillo);
    canvas.drawLine(Offset(cx + 28, 12), Offset(cx + 18, 22), brillo);

    final copa = Path()
      ..moveTo(cx - 28, 28)
      ..lineTo(cx + 28, 28)
      ..quadraticBezierTo(cx + 34, 58, cx + 16, 70)
      ..lineTo(cx - 16, 70)
      ..quadraticBezierTo(cx - 34, 58, cx - 28, 28)
      ..close();
    canvas.drawPath(copa, oro);
    canvas.drawArc(Rect.fromLTWH(cx - 52, 30, 28, 32), -1.2, 2.4, false, asa);
    canvas.drawArc(Rect.fromLTWH(cx + 24, 30, 28, 32), 1.9, 2.4, false, asa);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx - 6, 68, 12, 16), const Radius.circular(3)),
      oro,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx - 24, 84, 48, 12), const Radius.circular(6)),
      oro,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BarraDibujo extends StatelessWidget {
  const _BarraDibujo({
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
    final visibles = lineas.length > 3 ? lineas.sublist(lineas.length - 3) : lineas;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (visibles.isNotEmpty) ...[
            _HistorialDibujo(lineas: visibles),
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
              color: const Color(0xFFF4F7FB),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: const Color(0xFFD5E4F5)),
            ),
            child: TextField(
              controller: controller,
              enabled: puedeEscribir,
              maxLength: GameConfig.maxSpeechChars,
              maxLines: 1,
              textInputAction: TextInputAction.send,
              onSubmitted: puedeEscribir ? (_) => onEnviarTexto() : null,
              style: const TextStyle(
                color: Color(0xFF2C3A6B),
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                hintText: 'Chat de partida...',
                hintStyle: TextStyle(color: Color(0xFF8A93B0)),
                counterText: '',
                border: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _BotonChatDibujo(
          color: const Color(0xFF3D8BFF),
          onTap: puedeEscribir ? onMic : null,
          child: const Icon(Icons.mic_rounded, color: Colors.white),
        ),
        const SizedBox(width: 8),
        _BotonChatDibujo(
          color: const Color(0xFFFFC44D),
          ancho: 92,
          radio: 16,
          onTap: puedeEscribir ? onEnviarTexto : null,
          child: const Text(
            'ENVIAR',
            style: TextStyle(
              color: Color(0xFF3A2A12),
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }

  Widget _grabacion() {
    final tope = GameConfig.maxSpeechAudioSeconds;
    return Row(
      children: [
        _BotonChatDibujo(
          color: const Color(0xFFE25B4A),
          onTap: onCancelar,
          child: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFF4F7FB),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: const Color(0xFFD5E4F5)),
            ),
            child: Center(
              child: Text(
                'Grabando $segundos / $tope s',
                style: const TextStyle(
                  color: Color(0xFF2C3A6B),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _BotonChatDibujo(
          color: const Color(0xFFFFC44D),
          ancho: 92,
          radio: 16,
          onTap: onEnviarVoz,
          child: const Text(
            'ENVIAR',
            style: TextStyle(
              color: Color(0xFF3A2A12),
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }
}

class _BotonChatDibujo extends StatelessWidget {
  const _BotonChatDibujo({
    required this.color,
    required this.onTap,
    required this.child,
    this.ancho = 48,
    this.radio = 99,
  });

  final Color color;
  final VoidCallback? onTap;
  final Widget child;
  final double ancho;
  final double radio;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ancho,
      height: 48,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(radio),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radio),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _HistorialDibujo extends StatelessWidget {
  const _HistorialDibujo({required this.lineas});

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
                      color: Color(0xFF2C3A6B),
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

Color _colorDe(String hex) {
  final limpio = hex.replaceFirst('#', '');
  return Color(int.parse('FF$limpio', radix: 16));
}

class _LienzoPainter extends CustomPainter {
  _LienzoPainter({required this.trazos});

  final List<TrazoDibujo> trazos;

  @override
  void paint(Canvas canvas, Size size) {
    for (final trazo in trazos) {
      if (trazo.puntos.isEmpty) {
        continue;
      }
      final paint = Paint()
        ..color = _colorDe(trazo.color)
        ..strokeWidth = trazo.grosor.toDouble()
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path();
      for (var i = 0; i < trazo.puntos.length; i++) {
        final p = Offset(trazo.puntos[i].x * size.width, trazo.puntos[i].y * size.height);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LienzoPainter oldDelegate) => true;
}
