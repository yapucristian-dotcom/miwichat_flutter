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
import 'package:miwichat_flutter/core/widgets/aero_fondo.dart';
import 'package:miwichat_flutter/core/widgets/app_states.dart';
import 'package:miwichat_flutter/core/widgets/user_avatar.dart';
import 'package:miwichat_flutter/features/juegos/barra_voz_partida.dart';
import 'package:miwichat_flutter/features/juegos/dibujo/dibujo_models.dart';
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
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

  @override
  Widget build(BuildContext context) {
    final silenciado = AudioSettings.instance.muted;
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
      appBar: AppBar(
        title: Text(_sala?.nombre ?? 'Dibujo rápido'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: silenciado ? 'Activar sonido' : 'Silenciar',
            onPressed: AudioSettings.instance.toggle,
            icon: Icon(silenciado ? Icons.volume_off : Icons.volume_up),
          ),
          TextButton(onPressed: _salirDeSala, child: const Text('Salir')),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _cuerpo()),
          if (_partida != null) _barraChat(),
        ],
      ),
      ),
    );
  }

  Widget _cuerpo() {
    if (_error != null && _partida == null) {
      return EstadoError(mensaje: _error!, onReintentar: _cargar);
    }
    final partida = _partida;
    if (partida == null) {
      return const EstadoCarga(mensaje: 'Preparando el lienzo...');
    }
    if (partida.esFin) {
      return _ranking(partida);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Cristal(
            padding: const EdgeInsets.all(Espacio.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Ronda ${partida.ronda}/${partida.total}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Spacer(),
                    Text(
                      '${_segundos()}s',
                      style: Theme.of(
                        context,
                      ).textTheme.titleSmall?.copyWith(color: Aero.acento),
                    ),
                  ],
                ),
                const SizedBox(height: Espacio.sm),
                LinearProgressIndicator(
                  value: partida.esDibujo ? _progreso() : 0,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: Espacio.sm),
                Text(
                  partida.soyDibujante
                      ? 'Dibuja: ${partida.palabra ?? '…'}'
                      : 'Pista: ${partida.pista}  ·  Dibuja ${partida.dibujanteNombre ?? 'alguien'}',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
          ),
          const SizedBox(height: Espacio.sm),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: _lienzo(),
              ),
            ),
          ),
          if (_puedoDibujar) ...[
            const SizedBox(height: Espacio.sm),
            _paleta(),
          ],
          if (partida.esDibujo && !partida.soyDibujante) ...[
            const SizedBox(height: Espacio.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _adivinanza,
                    maxLength: 40,
                    maxLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _adivinar(),
                    decoration: const InputDecoration(
                      hintText: 'Adivina la palabra',
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Adivinar',
                  onPressed: _enviandoAdivinar ? null : _adivinar,
                  icon: const Icon(Icons.check),
                ),
              ],
            ),
          ],
          if (partida.esResultado) ...[
            const SizedBox(height: Espacio.sm),
            Text(
              _textoResultado(partida),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ],
          if (partida.puntos.isNotEmpty) ...[
            const SizedBox(height: Espacio.md),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final fila in partida.puntos)
                    Padding(
                      padding: const EdgeInsets.only(right: Espacio.sm),
                      child: Chip(
                        avatar: UserAvatar(
                          url: fila.fotoPerfilUrl,
                          nombre: fila.nombreUsuario,
                          radio: 10,
                        ),
                        label: Text(
                          '${fila.nombreUsuario}  ${fila.puntos}${fila.dibuja ? ' · dibuja' : ''}',
                        ),
                      ),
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
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: Aero.bordes,
        border: Border.all(color: Aero.naranja.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _puedoDibujar
                ? (details) {
                    final p = _norm(details.localPosition, constraints.biggest);
                    setState(() => _actual = [p]);
                  }
                : null,
            onPanUpdate: _puedoDibujar
                ? (details) {
                    final p = _norm(details.localPosition, constraints.biggest);
                    setState(() => _actual = [..._actual, p]);
                  }
                : null,
            onPanEnd: _puedoDibujar
                ? (_) {
                    if (_actual.isEmpty) {
                      return;
                    }
                    final puntos = _actual.length == 1 ? [_actual.first, _actual.first] : _actual;
                    _terminarTrazo(puntos);
                  }
                : null,
            child: CustomPaint(
              painter: _LienzoPainter(
                trazos: [
                  ..._trazos,
                  if (_actual.isNotEmpty)
                    TrazoDibujo(id: -1, color: _color, grosor: _grosor, puntos: _actual),
                ],
              ),
              child: const SizedBox.expand(),
            ),
          );
        },
      ),
    );
  }

  ({double x, double y}) _norm(Offset local, Size size) {
    final x = size.width == 0 ? 0.0 : (local.dx / size.width).clamp(0.0, 1.0);
    final y = size.height == 0 ? 0.0 : (local.dy / size.height).clamp(0.0, 1.0);
    return (x: x, y: y);
  }

  Widget _paleta() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final color in _colores)
            Semantics(
              button: true,
              selected: _color == color,
              label: 'Color $color',
              child: GestureDetector(
                onTap: () => setState(() => _color = color),
                child: Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: _colorDe(color),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _color == color ? Aero.tinta : Aero.blanco,
                      width: _color == color ? 3 : 1,
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Grosor fino',
            onPressed: () => setState(() => _grosor = 2),
            icon: Icon(
              Icons.circle,
              size: 10,
              color: _grosor == 2 ? Aero.acento : Aero.tinta,
            ),
          ),
          IconButton(
            tooltip: 'Grosor medio',
            onPressed: () => setState(() => _grosor = 4),
            icon: Icon(
              Icons.circle,
              size: 14,
              color: _grosor == 4 ? Aero.acento : Aero.tinta,
            ),
          ),
          IconButton(
            tooltip: 'Grosor grueso',
            onPressed: () => setState(() => _grosor = 8),
            icon: Icon(
              Icons.circle,
              size: 18,
              color: _grosor == 8 ? Aero.acento : Aero.tinta,
            ),
          ),
          IconButton(
            tooltip: 'Borrar lienzo',
            onPressed: _borrarLienzo,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }

  String _textoResultado(PartidaDibujo partida) {
    final palabra = partida.palabra ?? '';
    if (partida.acertadorId == null) {
      return palabra.isEmpty ? 'Nadie acertó a tiempo.' : 'Nadie acertó. Era $palabra.';
    }
    return '${partida.acertadorNombre ?? 'Alguien'} acertó: $palabra';
  }

  Widget _ranking(PartidaDibujo partida) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.md,
      ),
      children: [
        Text('Resultado final', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: Espacio.sm),
        Text(
          partida.ganadores.length > 1
              ? 'Empate en el primer puesto.'
              : 'Ganó quien más puntos reunió.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: Aero.secundaria),
        ),
        const SizedBox(height: Espacio.base),
        for (var i = 0; i < partida.puntos.length; i++) ...[
          FilaRankingJuego(
            puesto: i + 1,
            nombre: partida.puntos[i].nombreUsuario,
            fotoUrl: partida.puntos[i].fotoPerfilUrl,
            puntos: partida.puntos[i].puntos,
          ),
          const SizedBox(height: Espacio.sm),
        ],
        const SizedBox(height: Espacio.md),
        FilledButton(
          onPressed: _lobby,
          child: const Text('Volver al lobby'),
        ),
      ],
    );
  }

  Widget _barraChat() {
    return BarraVozPartida(
      controller: _texto,
      grabando: _grabando,
      segundos: _segundosGrabados,
      hint: 'Chat de partida…',
      puedeEscribir: !_enviandoChat && !_enviandoVoz,
      lineas: [
        for (final linea in _chat)
          LineaChatPartida(
            nombre: linea.nombreUsuario,
            texto: linea.esAudio
                ? '🔊 nota de voz (${linea.duracion ?? 1}s)'
                : (linea.texto ?? ''),
            onTap: linea.esAudio ? () => _reproducirNota(linea.url ?? '') : null,
          ),
      ],
      onEnviarTexto: _enviarTexto,
      onMic: _iniciarGrabacion,
      onCancelar: _cancelarGrabacion,
      onEnviarVoz: _detenerYEnviar,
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
