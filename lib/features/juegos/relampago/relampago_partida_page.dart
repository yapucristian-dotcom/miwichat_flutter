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
import 'package:miwichat_flutter/features/juegos/piezas_juego.dart';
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
        title: Text(_sala?.nombre ?? 'Preguntas relámpago'),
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
      return const EstadoCarga(mensaje: 'Cargando pregunta...');
    }
    if (partida.esFin) {
      return _ranking(partida);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.md,
      ),
      children: [
        Cristal(
          child: Column(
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
                value: partida.esPregunta ? _progreso() : 0,
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
              ),
            ],
          ),
        ),
        const SizedBox(height: Espacio.base),
        Cristal(
          child: Text(
            partida.enunciado,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: Espacio.md),
        for (var i = 0; i < partida.opciones.length; i++) ...[
          _BotonOpcion(
            texto: partida.opciones[i],
            indice: i,
            partida: partida,
            onTap: () => _responder(i),
          ),
          const SizedBox(height: Espacio.sm),
        ],
        if (partida.esResultado) ...[
          const SizedBox(height: Espacio.sm),
          Text(
            _textoResultado(partida),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ],
        const SizedBox(height: Espacio.lg),
        Wrap(
          spacing: Espacio.sm,
          runSpacing: Espacio.sm,
          children: [
            for (final fila in partida.puntos)
              Chip(
                avatar: UserAvatar(
                  url: fila.fotoPerfilUrl,
                  nombre: fila.nombreUsuario,
                  radio: 10,
                ),
                label: Text('${fila.nombreUsuario}  ${fila.puntos}'),
              ),
          ],
        ),
      ],
    );
  }

  String _textoResultado(PartidaRelampago partida) {
    final ganadorId = partida.ganadorRondaId;
    if (ganadorId == null) {
      return 'Nadie acertó a tiempo.';
    }
    final ganador = partida.puntos.where((item) => item.usuarioId == ganadorId).firstOrNull;
    return '${ganador?.nombreUsuario ?? 'Alguien'} se llevó el punto.';
  }

  Widget _ranking(PartidaRelampago partida) {
    final yo = context.read<SessionController>().usuario?.id;
    final gane = yo != null && partida.ganadores.contains(yo);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Espacio.base,
        Espacio.sm,
        Espacio.base,
        Espacio.md,
      ),
      children: [
        const Icon(Icons.emoji_events_rounded, color: Aero.naranjaRico, size: 72),
        const SizedBox(height: Espacio.sm),
        Text(
          gane ? '¡Ganaste!' : 'Resultado final',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: Espacio.sm),
        Text(
          partida.ganadores.length > 1
              ? 'Empate en el primer puesto.'
              : 'Ganó quien más puntos reunió.',
          textAlign: TextAlign.center,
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
    Color? fondo;
    if (partida.esResultado || partida.esFin) {
      if (esCorrecta) {
        fondo = const Color(0xFF2E7D32).withValues(alpha: 0.18);
      } else if (esMia) {
        fondo = const Color(0xFFC62828).withValues(alpha: 0.16);
      }
    } else if (esMia) {
      fondo = Aero.naranjaSuave;
    }
    final hayResultado = partida.esResultado || partida.esFin;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: bloqueada ? null : onTap,
        borderRadius: Aero.bordes,
        child: Ink(
          decoration: BoxDecoration(
            color: fondo ?? Aero.blanco.withValues(alpha: 0.86),
            borderRadius: Aero.bordes,
            border: Border.all(
              color: esCorrecta && hayResultado
                  ? Aero.visto
                  : Aero.naranja.withValues(alpha: 0.35),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    texto,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: bloqueada && !esMia && !(esCorrecta && hayResultado)
                          ? Aero.secundaria
                          : Aero.tinta,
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
      ),
    );
  }
}
