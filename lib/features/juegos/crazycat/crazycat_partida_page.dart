import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:crazy_game/game/audio/audio_settings.dart';
import 'package:crazy_game/game/audio/bgm_controller.dart';
import 'package:crazy_game/game/config/game_config.dart';
import 'package:crazy_game/game/core/events/game_event.dart';
import 'package:crazy_game/game/core/models/player_state.dart';
import 'package:crazy_game/game/core/models/turn_phase.dart';
import 'package:crazy_game/game/core/session/game_session.dart';
import 'package:crazy_game/game/core/session/local_game_session.dart';
import 'package:crazy_game/game/core/session/snapshot_game_session.dart';
import 'package:crazy_game/screens/game_screen.dart';
import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_models.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_resultado_dialog.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

/// Cada cuanto despierta el reloj. No hace trabajo por si mismo: mira los
/// relojes de abajo y decide si toca empujar, sondear o no hacer nada.
const _tictac = Duration(milliseconds: 32);

/// Ritmo al que el anfitrion reparte el estado por websocket. Va directo entre
/// clientes, sin tocar Laravel. 20 Hz es el de un Gunbound/DragonBound jugable.
const _cadenciaEmpuje = Duration(milliseconds: 50);

/// Cada cuanto avisa el invitado de que su socket funciona, para que el
/// anfitrion sepa que el canal sigue vivo.
const _cadenciaEco = Duration(milliseconds: 800);

/// HTTP de rescate: el socket no funciona (o faltan crateres) y el HTTP es el
/// unico camino. Tambien lo usa el anfitrion cuando algun invitado avisa de
/// que no le llega el websocket.
const _cadenciaRescate = Duration(milliseconds: 80);

/// HTTP de respaldo con el socket funcionando. El tiempo real va por el
/// websocket (20 Hz); esto solo renueva el latido del anfitrion, guarda el
/// snapshot completo para quien entre tarde y recoge acciones que el socket
/// hubiera perdido. Con 100 jugadores, pasar de 5-12 Hz a 1 Hz es lo que
/// quita el 70 % de la carga del servidor.
const _cadenciaRespaldo = Duration(seconds: 1);

/// Sin noticias del socket durante este rato damos por hecho que no llega.
/// El invitado mira los snapshots del anfitrion; el anfitrion, el eco de
/// cada invitado.
const _margenSocket = Duration(seconds: 2);

/// Tras un 429 dejamos respirar al servidor antes de volver a insistir.
const _pausaTrasLimite = Duration(seconds: 2);

class CrazycatPartidaPage extends StatefulWidget {
  const CrazycatPartidaPage({super.key, required this.sala});

  final SalaCrazycat sala;

  @override
  State<CrazycatPartidaPage> createState() => _CrazycatPartidaPageState();
}

class _CrazycatPartidaPageState extends State<CrazycatPartidaPage> {
  final _reverb = ReverbService();
  late final ApiClient _api;
  late final int? _yoId;
  late final GameSession _session;
  late final bool _soyAnfitrion;
  late final PlayerId _miId;
  Timer? _reloj;
  bool _publicando = false;
  bool _sincronizando = false;
  bool _vaciandoBuzon = false;
  bool _cerrado = false;
  DateTime? _pausaHasta;
  int _ultimaAccion = 0;
  final List<Map<String, dynamic>> _buzon = [];
  final Set<int> _accionesVistas = {};

  /// Contador para dar nombre unico a cada accion propia. La misma accion sale
  /// por el socket y por HTTP, y el que la recibe se queda con la primera.
  int _contadorAccion = 0;
  final Set<String> _cidVistos = {};

  DateTime _ultimoHttp = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _ultimoEmpuje = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _ultimoEco = DateTime.fromMillisecondsSinceEpoch(0);

  /// Invitado: ultimo snapshot del anfitrion recibido por el socket.
  DateTime? _ultimoSnapshotSocket;

  /// Anfitrion: ultimo eco de cada invitado que ha dado senales por el socket.
  final Map<int, DateTime> _ecoPorUsuario = {};

  /// Último move/aim propio, para el respaldo HTTP cuando el socket ya va bien.
  Map<String, dynamic>? _ultimoMoveHttp;
  Map<String, dynamic>? _ultimoAimHttp;
  bool _moveHttpPendiente = false;
  bool _aimHttpPendiente = false;

  /// Anfitrion: el servidor dice que algun invitado va sin websocket.
  bool _invitadoSinSocket = false;
  final _grabadora = AudioRecorder();
  final _reproductorVoz = AudioPlayer();
  StreamSubscription<void>? _vozTerminada;
  Timer? _timerGrabacion;
  Timer? _volverTrasGanador;
  BuildContext? _dialogoResultado;
  bool _cerrarRutaPermitido = false;
  bool _grabando = false;
  bool _enviandoVoz = false;
  int _segundosGrabados = 0;
  bool _finPublicado = false;
  DateTime? _finEn;
  bool _musicaCallada = false;

  @override
  void initState() {
    super.initState();
    final sesion = context.read<SessionController>();
    _api = sesion.api;
    _yoId = sesion.usuario?.id;
    _soyAnfitrion = _yoId != null && widget.sala.anfitrionId == _yoId;
    final asientos = [
      for (final p in widget.sala.participantes)
        MatchSeat(
          id: PlayerId.fromSlot(p.slot),
          team: p.equipo,
          name: p.nombreUsuario,
          mobile: p.mobile,
          coraza: p.coraza,
        ),
    ];
    final slot = widget.sala.miSlot ??
        widget.sala.participantes
            .where((p) => p.usuarioId == _yoId)
            .map((p) => p.slot)
            .firstOrNull ??
        asientos.first.id.slot;
    _miId = PlayerId.fromSlot(slot);
    _session = _soyAnfitrion
        ? LocalGameSession(
            seats: asientos,
            onLocalInput: _encolarSiEsMia,
            semilla: widget.sala.semilla,
            mapa: widget.sala.mapa,
            segundosTurno: widget.sala.segundosTurno,
            ssSiempre: widget.sala.ssSiempre,
          )
        : SnapshotGameSession(
            seats: asientos,
            localPlayerId: _miId,
            onLocalInput: _encolar,
            ssSiempre: widget.sala.ssSiempre,
            semillaEsperada: widget.sala.semilla,
          );
    _escuchar();
    _ciclo();
    _reloj = Timer.periodic(_tictac, (_) => _ciclo());
    AudioSettings.instance.addListener(_onAudioSettings);
    _vozTerminada = _reproductorVoz.onPlayerComplete.listen((_) {
      BgmController.unduck();
    });
    _session.addListener(_alCambiarSesion);
  }

  void _alCambiarSesion() {
    if (_musicaCallada || _session.state.phase != TurnPhase.gameOver) {
      return;
    }
    _musicaCallada = true;
    BgmController.callar();
    // El invitado ya no necesita el reloj de 32 ms: el resultado está en
    // pantalla y seguir sondeando deja la sala lenta al volver.
    if (!_soyAnfitrion) {
      _reloj?.cancel();
      _reloj = null;
    }
  }

  @override
  void dispose() {
    _cerrado = true;
    _session.removeListener(_alCambiarSesion);
    AudioSettings.instance.removeListener(_onAudioSettings);
    _vozTerminada?.cancel();
    BgmController.callar();
    BgmController.unduck();
    _reloj?.cancel();
    _reloj = null;
    _timerGrabacion?.cancel();
    _volverTrasGanador?.cancel();
    _grabadora.dispose();
    _reproductorVoz.dispose();
    _reverb.cerrar();
    super.dispose();
  }

  void _onAudioSettings() {
    if (AudioSettings.instance.muted) {
      _reproductorVoz.stop();
      BgmController.unduck();
    }
  }

  bool get _enPausa {
    final hasta = _pausaHasta;
    return hasta != null && DateTime.now().isBefore(hasta);
  }

  void _pausar() {
    _pausaHasta = DateTime.now().add(_pausaTrasLimite);
  }

  /// El socket es de fiar si esta suscrito y hemos sabido de el hace poco.
  ///
  /// El invitado solo se fia de los snapshots del anfitrion: el eco de otros
  /// invitados no garantiza que el anfitrion nos llegue. El anfitrion no da
  /// el canal por bueno hasta que cada rival de la sala ha saludado; si la
  /// lista de ecos esta vacia, quien acaba de entrar se quedaria a un estado
  /// por segundo.
  bool get _socketVivo {
    if (!_reverb.suscrito) {
      return false;
    }
    final ahora = DateTime.now();
    if (!_soyAnfitrion) {
      final visto = _ultimoSnapshotSocket;
      return visto != null && ahora.difference(visto) < _margenSocket;
    }
    // El socket del anfitrión vale si está suscrito y algún invitado ya dio
    // señales. No hace falta el eco fresco de cada rival: si uno se atrasa,
    // el HTTP de 1 s y el aviso `sinSocket` cubren el hueco.
    if (_ecoPorUsuario.isEmpty) {
      return false;
    }
    for (final visto in _ecoPorUsuario.values) {
      if (ahora.difference(visto) < _margenSocket) {
        return true;
      }
    }
    return false;
  }

  Duration get _cadenciaHttp {
    // El tiempo real va por el websocket. El HTTP solo corre rapido cuando
    // es el unico camino que funciona para alguien de la partida.
    if (_necesitaEstadoCompleto || !_socketVivo) {
      return _cadenciaRescate;
    }
    if (_soyAnfitrion && _invitadoSinSocket) {
      return _cadenciaRescate;
    }
    return _cadenciaRespaldo;
  }

  /// El invitado perdio crateres y su terreno ya no es el del anfitrion: hay
  /// que traerse el snapshot completo por HTTP.
  bool get _necesitaEstadoCompleto {
    final vista = _session;
    return vista is SnapshotGameSession && vista.necesitaEstadoCompleto;
  }

  void _ciclo() {
    if (_cerrado || !mounted) {
      return;
    }
    if (_session.state.phase == TurnPhase.gameOver) {
      if (_soyAnfitrion) {
        final ahora = DateTime.now();
        final finEn = _finEn;
        if (!_finPublicado) {
          _finPublicado = true;
          _finEn = ahora;
          _ultimoEmpuje = ahora;
          _empujarEstado();
          _publicarEstado();
        } else if (finEn != null &&
            ahora.difference(finEn) < const Duration(seconds: 3) &&
            ahora.difference(_ultimoEmpuje) >= _cadenciaEmpuje) {
          // El reloj de la simulación sigue subiendo. Reenviar el fin hace
          // que un invitado que ya vio un vuelo más nuevo no se quede sin
          // el resultado.
          _ultimoEmpuje = ahora;
          _empujarEstado();
        }
      }
      return;
    }
    final ahora = DateTime.now();

    // El empuje por websocket no gasta servidor, asi que va a su ritmo aunque
    // el HTTP este en pausa por un 429.
    if (_soyAnfitrion && ahora.difference(_ultimoEmpuje) >= _cadenciaEmpuje) {
      _ultimoEmpuje = ahora;
      _empujarEstado();
    }
    if (!_soyAnfitrion && ahora.difference(_ultimoEco) >= _cadenciaEco) {
      _ultimoEco = ahora;
      _reverb.emitir('eco', {'usuario_id': _yoId});
    }

    if (_enPausa) {
      return;
    }
    if (ahora.difference(_ultimoHttp) >= _cadenciaHttp) {
      _ultimoHttp = ahora;
      if (!_soyAnfitrion) {
        _respaldarMoveAim();
      }
      // El anfitrion recibe las acciones dentro de la respuesta a su propio
      // latido, asi que no tiene que sondear ademas.
      if (_soyAnfitrion) {
        _publicarEstado();
      } else {
        _sincronizar();
      }
    }
    _vaciarBuzon();
  }

  /// Reparte el estado directamente a los demas clientes. Solo la cola de
  /// crateres: el historial completo va en la publicacion por HTTP.
  void _empujarEstado() {
    if (!_reverb.suscrito) {
      return;
    }
    _reverb.emitir('estado', _session.state.toDeltaSnapshot());
  }

  /// Devuelve true si el error obliga a abandonar la partida. Un 429 o un 422
  /// sueltos solo significan "reintenta", nunca que la sala haya muerto.
  bool _gestionarError(ApiException error) {
    if (error.limiteExcedido) {
      _pausar();
      return false;
    }
    if (error.noEncontrado) {
      _cerrarPorSalaCerrada();
      return true;
    }
    return false;
  }

  Future<void> _sincronizar() async {
    if (_cerrado || _sincronizando || !mounted) {
      return;
    }
    _sincronizando = true;
    try {
      final datos = await _api.sincronizarCrazycat(
        widget.sala.id,
        despuesId: _ultimaAccion,
        // Si no nos llega el socket, que el anfitrion publique rapido.
        sinSocket: !_socketVivo,
      );
      if (datos.terminada) {
        _cerrarPorSalaCerrada();
        return;
      }
      if (!datos.enJuego) {
        _volverAlLobby(avisarServidor: false);
        return;
      }
      // Primero el estado del anfitrion y despues las acciones sueltas, para
      // que un snapshot atrasado no borre un globo de chat recien aplicado.
      final vista = _session;
      final estado = datos.estado;
      if (!_soyAnfitrion && estado != null && vista is SnapshotGameSession) {
        try {
          vista.ingestSnapshot(estado);
        } catch (_) {
          // Un paquete roto no puede dejar al invitado sin el siguiente.
        }
      }
      _aplicarAcciones(datos.acciones);
    } on ApiException catch (error) {
      _gestionarError(error);
    } catch (_) {
      // Corte de red puntual: el siguiente ciclo lo reintenta.
    } finally {
      _sincronizando = false;
    }
  }

  Future<void> _publicarEstado() async {
    if (_cerrado || !_soyAnfitrion || _publicando || !mounted) {
      return;
    }
    _publicando = true;
    try {
      // Por HTTP va siempre el estado completo: es lo que queda guardado en el
      // servidor y lo que leera quien entre tarde o haya perdido crateres. Un
      // estado parcial guardado no le serviria a nadie. Como estas llamadas
      // ahora son pocas, el tamaño de mas no importa.
      final respuesta = await _api.estadoCrazycat(
        widget.sala.id,
        _session.state.toSnapshot(),
        despuesId: _ultimaAccion,
      );
      _invitadoSinSocket = respuesta.sinSocket;
      _aplicarAcciones(respuesta.acciones);
    } on ApiException catch (error) {
      _gestionarError(error);
    } catch (_) {
    } finally {
      _publicando = false;
    }
  }

  void _aplicarAcciones(List<Map<String, dynamic>> acciones) {
    for (final item in acciones) {
      final id = asInt(item['id']);
      if (id != null && id > _ultimaAccion) {
        _ultimaAccion = id;
      }
      _aplicarAccionRemota(item);
    }
  }

  void _encolarSiEsMia(GameEvent event) {
    if (_esEventoMio(event)) {
      _encolar(event);
    }
  }

  void _encolar(GameEvent event) {
    if (_cerrado || event is Tick || event is StartMatch || event is SayAudio) {
      return;
    }
    final datos = gameEventToNetwork(event);
    // Marca propia para que el anfitrion reconozca la copia: la accion sale a
    // la vez por el socket (llega en milisegundos) y por HTTP (llega seguro).
    final cid = '${_yoId ?? 0}-${++_contadorAccion}';
    final payload = datos['payload'];
    datos['payload'] = {
      if (payload is Map) ...asMap(payload),
      'cid': cid,
    };

    _reverb.emitir('accion', {...datos, 'usuario_id': _yoId});

    final tipo = datos['tipo'];
    // Caminar y apuntar: solo importa el ultimo valor. Encolar cada pulsacion
    // atrasaba el disparo detras de una cola de HTTP de varios segundos.
    if (tipo == 'move' || tipo == 'aim') {
      _buzon.removeWhere((item) => item['tipo'] == tipo);
      if (tipo == 'move') {
        _ultimoMoveHttp = datos;
        _moveHttpPendiente = true;
      } else {
        _ultimoAimHttp = datos;
        _aimHttpPendiente = true;
      }
      // Con el socket vivo, el HTTP solo respalda el último valor.
      if (_socketVivo) {
        return;
      }
    }
    if (_buzon.length >= 12) {
      _buzon.removeAt(0);
    }
    if (tipo == 'fire' || tipo == 'say') {
      _respaldarMoveAim();
      _buzon.insert(0, datos);
    } else {
      _buzon.add(datos);
    }
    _vaciarBuzon();
  }

  void _respaldarMoveAim() {
    if (_moveHttpPendiente && _ultimoMoveHttp != null) {
      _buzon.removeWhere((item) => item['tipo'] == 'move');
      _buzon.add(_ultimoMoveHttp!);
      _moveHttpPendiente = false;
    }
    if (_aimHttpPendiente && _ultimoAimHttp != null) {
      _buzon.removeWhere((item) => item['tipo'] == 'aim');
      _buzon.add(_ultimoAimHttp!);
      _aimHttpPendiente = false;
    }
  }

  /// Las acciones se mandan en orden y se reintentan: perder un chat porque
  /// justo tocaba un 429 era lo que sacaba al jugador de la sala.
  Future<void> _vaciarBuzon() async {
    if (_cerrado || _vaciandoBuzon || _buzon.isEmpty || _enPausa) {
      return;
    }
    _vaciandoBuzon = true;
    try {
      while (_buzon.isNotEmpty && !_cerrado && !_enPausa) {
        try {
          await _api.accionCrazycat(widget.sala.id, _buzon.first);
          _buzon.removeAt(0);
        } on ApiException catch (error) {
          if (_gestionarError(error)) {
            return;
          }
          if (error.limiteExcedido) {
            continue;
          }
          // La accion no le gusta al servidor: descartarla o se atasca la cola.
          _buzon.removeAt(0);
        } catch (_) {
          return;
        }
      }
    } finally {
      _vaciandoBuzon = false;
    }
  }

  bool _esEventoMio(GameEvent event) {
    return switch (event) {
      Move(:final playerId) => playerId == _miId,
      AdjustAngle(:final playerId) => playerId == _miId,
      Fire(:final playerId) => playerId == _miId,
      CycleFirePower(:final playerId) => playerId == _miId,
      SetFirePower() => false,
      Say(:final playerId) => playerId == _miId,
      SayAudio() => false,
      SelectShot(:final playerId) => playerId == _miId,
      UseItem(:final playerId) => playerId == _miId,
      Tick() || StartMatch() => false,
    };
  }

  void _aplicarAccionRemota(Map<String, dynamic> data) {
    if (_cerrado) {
      return;
    }
    final autor = asInt(data['usuario_id']);
    if (autor != null && autor == _yoId) {
      return;
    }
    if (_repetida(data)) {
      return;
    }
    final evento = gameEventFromNetwork(_conSlotDeConfianza(data, autor));
    if (evento == null) {
      return;
    }
    // El anfitrion simula todo; el invitado solo copia los globos de chat,
    // el resto le llega ya resuelto en el snapshot.
    if (_soyAnfitrion || evento is Say || evento is SayAudio) {
      _session.applyRemote(evento);
      if (evento is SayAudio) {
        _reproducirNota(evento.url);
      }
    }
  }

  /// La misma accion llega dos veces a proposito, por el socket y por HTTP.
  /// La marca del cliente vale para las dos; el id del servidor solo lo trae
  /// la copia de HTTP.
  bool _repetida(Map<String, dynamic> data) {
    final payload = data['payload'];
    final cid = payload is Map ? asString(asMap(payload)['cid']) : null;
    if (cid != null && cid.isNotEmpty) {
      if (_cidVistos.length > 400) {
        _cidVistos.clear();
      }
      return !_cidVistos.add(cid);
    }
    final id = asInt(data['id']);
    if (id == null) {
      return false;
    }
    if (_accionesVistas.length > 300) {
      _accionesVistas.clear();
    }
    return !_accionesVistas.add(id);
  }

  /// Por HTTP el slot lo pone el servidor, pero una accion que llega por el
  /// socket viene tal cual del otro cliente. Lo sacamos de la lista de
  /// participantes para que nadie pueda mover una ficha que no es suya.
  Map<String, dynamic> _conSlotDeConfianza(
    Map<String, dynamic> data,
    int? autor,
  ) {
    if (autor == null) {
      return data;
    }
    final slot = widget.sala.participantes
        .where((p) => p.usuarioId == autor)
        .map((p) => p.slot)
        .firstOrNull;

    return slot == null ? data : {...data, 'slot': slot};
  }

  Future<void> _cerrarPorSalaCerrada() async {
    if (_cerrado) {
      _pedirPop();
      return;
    }
    _marcarSalida();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La sala se cerro.')),
      );
    }
    _pedirPop();
    unawaited(_limpiarTrasSalir(avisarServidor: false));
  }

  Future<void> _volverAlLobby({bool? avisarServidor}) async {
    if (_cerrado) {
      _pedirPop();
      return;
    }
    _marcarSalida();
    // El anfitrión cierra siempre. El invitado solo cierra si el servidor
    // ya guardó el fin: si llama antes, el servidor lo saca de la sala.
    final partidaTerminada = _session.state.phase == TurnPhase.gameOver;
    final avisar = avisarServidor ?? (_soyAnfitrion || partidaTerminada);
    // La ruta se cierra ya. Si la red o el audio se cuelgan, el invitado
    // no puede quedarse dentro con los botones muertos.
    _pedirPop();
    unawaited(
      _limpiarTrasSalir(
        avisarServidor: avisar,
        soloSiElServidorYaTermino: !_soyAnfitrion,
      ),
    );
  }

  void _marcarSalida() {
    _cerrado = true;
    _reloj?.cancel();
    _reloj = null;
    _volverTrasGanador?.cancel();
    _volverTrasGanador = null;
    _cerrarDialogoResultado();
  }

  void _cerrarDialogoResultado() {
    final dialogo = _dialogoResultado;
    _dialogoResultado = null;
    if (dialogo != null && dialogo.mounted) {
      Navigator.of(dialogo).pop();
    }
  }

  Future<void> _limpiarTrasSalir({
    required bool avisarServidor,
    bool soloSiElServidorYaTermino = false,
  }) async {
    if (avisarServidor) {
      try {
        await _cerrarPartidaEnServidor(
          soloSiElServidorYaTermino: soloSiElServidorYaTermino,
        ).timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    try {
      await BgmController.callar().timeout(const Duration(milliseconds: 800));
    } catch (_) {}
    try {
      await _reverb.cerrar().timeout(const Duration(milliseconds: 800));
    } catch (_) {}
  }

  Future<void> _cerrarPartidaEnServidor({
    required bool soloSiElServidorYaTermino,
  }) async {
    try {
      if (soloSiElServidorYaTermino) {
        final datos = await _api.sincronizarCrazycat(widget.sala.id);
        final fase = datos.estado?['phase']?.toString();
        if (datos.enJuego && fase != TurnPhase.gameOver.name) {
          return;
        }
        if (!datos.enJuego) {
          return;
        }
      }
      final sala = await _api.terminarPartidaCrazycat(widget.sala.id);
      final sigoDentro = sala.miSlot != null ||
          sala.participantes.any((persona) => persona.usuarioId == _yoId);
      if (!sigoDentro) {
        await _api.unirseSalaCrazycat(widget.sala.id);
      }
    } catch (_) {
      // El rival o el latido ya devolvieron la sala a espera.
    }
  }

  void _pedirPop() {
    if (!mounted) {
      return;
    }
    setState(() => _cerrarRutaPermitido = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final nav = Navigator.of(context);
      final partida = ModalRoute.of(context);
      // Primero se quita el diálogo. Si solo se hace un pop, a veces se
      // cierra la tarjeta y la partida sigue viva debajo, pintando el mapa.
      if (partida != null) {
        nav.popUntil((route) => route == partida);
      }
      if (nav.canPop()) {
        nav.pop();
      }
    });
  }

  void _alSalir() {
    if (_session.state.phase == TurnPhase.gameOver) {
      _volverAlLobby();
      return;
    }
    _salirPorUsuario();
  }

  Future<void> _salirPorUsuario() async {
    if (_cerrado) {
      _pedirPop();
      return;
    }
    _marcarSalida();
    _pedirPop();
    unawaited(() async {
      try {
        await _api
            .salirSalaCrazycat(widget.sala.id)
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
      try {
        await BgmController.callar().timeout(const Duration(milliseconds: 800));
      } catch (_) {}
      try {
        await _reverb.cerrar().timeout(const Duration(milliseconds: 800));
      } catch (_) {}
    }());
  }

  void _recibirEstadoPorSocket(Map<String, dynamic> data) {
    if (_cerrado || _soyAnfitrion || !mounted) {
      return;
    }
    _ultimoSnapshotSocket = DateTime.now();
    final vista = _session;
    if (vista is SnapshotGameSession) {
      try {
        vista.ingestSnapshot(data);
      } catch (_) {
        // Un paquete roto no puede dejar al invitado sin el siguiente.
      }
    }
  }

  /// El anfitrion apunta quien sigue vivo en el socket. Se ignoran los ecos
  /// de quien no es de la partida (o el propio).
  void _recibirEco(Map<String, dynamic> data) {
    final autor = asInt(data['usuario_id']);
    if (autor == null || autor == _yoId) {
      return;
    }
    final esDeLaSala = widget.sala.participantes.any((p) => p.usuarioId == autor);
    if (!esDeLaSala) {
      return;
    }
    _ecoPorUsuario[autor] = DateTime.now();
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
      canal: 'private-crazycat.${widget.sala.id}',
      eventos: {
        // Estas dos van de cliente a cliente, sin pasar por Laravel: son las
        // que dan el tiempo real. El sondeo por HTTP queda de respaldo.
        'client-estado': _recibirEstadoPorSocket,
        'client-accion': (data) {
          // Una accion de un invitado tambien vale como eco suyo.
          _recibirEco(data);
          _aplicarAccionRemota(data);
        },
        'client-eco': _recibirEco,
        // El chat lo retransmite el servidor, por si algun cliente no tiene
        // el socket en condiciones.
        'crazycat.accion': _aplicarAccionRemota,
        'crazycat.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted || _cerrado) {
            return;
          }
          final sala = SalaCrazycat.fromJson(asMap(crudo), yoId: _yoId);
          if (sala.terminada) {
            _cerrarPorSalaCerrada();
            return;
          }
          if (!sala.enJuego) {
            _volverAlLobby(avisarServidor: false);
          }
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _cerrarRutaPermitido,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          return;
        }
        if (_cerrado) {
          _pedirPop();
          return;
        }
        _alSalir();
      },
      child: GameScreen(
      session: _session,
      controlledPlayerId: _miId,
      startOnLoad: false,
      allowRestart: false,
      onBack: _alSalir,
      onBackLabel: 'SALA',
      canRecordVoice: true,
      recordingVoice: _grabando,
      voiceSeconds: _segundosGrabados,
      onStartVoice: _iniciarGrabacion,
      onCancelVoice: _cancelarGrabacion,
      onSendVoice: _detenerYEnviar,
      mostrarCartelFin: false,
      seguirEnFondo: _soyAnfitrion,
      onMatchEnded: _programarVueltaAlLobby,
      ),
    );
  }

  void _programarVueltaAlLobby() {
    if (_cerrado || _volverTrasGanador != null) {
      return;
    }
    _volverTrasGanador = Timer(const Duration(seconds: 20), () {
      _volverAlLobby();
    });
    if (!mounted) {
      return;
    }
    final estado = _session.state;
    final gane = estado.winningTeam != null &&
        estado.tryPlayerById(_miId)?.team == estado.winningTeam;
    final titulo = estado.winningTeam == null
        ? 'EMPATE'
        : gane
            ? '¡VICTORIA!'
            : 'DERROTA';
    final equipo = switch (estado.winningTeam) {
      0 => 'Ganó el equipo naranja',
      1 => 'Ganó el equipo azul',
      _ => 'Nadie quedó en pie',
    };
    final ordenados = [...estado.players]
      ..sort((a, b) => b.damageDealt.compareTo(a.damageDealt));
    final mvp = ordenados.isEmpty ? null : ordenados.first;
    final yo = estado.tryPlayerById(_miId);
    final xp = (yo?.damageDealt ?? 0) ~/ 5;
    final nivel = 1 + xp ~/ 100;
    final resto = xp % 100;
    final colorEquipo = switch (estado.winningTeam) {
      0 => const Color(0xFFF58B56),
      1 => const Color(0xFF3D8BFF),
      _ => const Color(0xFF645950),
    };
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogo) {
        _dialogoResultado = dialogo;
        return CrazycatResultadoDialog(
          titulo: titulo,
          subtitulo: equipo,
          colorEquipo: colorEquipo,
          mvp: mvp?.tag,
          oro: (yo?.damageDealt ?? 0) ~/ 10,
          xp: xp,
          nivel: nivel,
          progreso: resto / 100,
          faltaXp: resto == 0 ? 100 : 100 - resto,
          alCerrar: _volverAlLobby,
          filas: [
            for (final jugador in ordenados)
              FilaResultado(
                nombre: jugador.tag,
                foto: _fotoDe(jugador.id.slot),
                equipo: jugador.team,
                dano: jugador.damageDealt.round(),
                aciertos: jugador.shotsHit,
                disparos: jugador.shotsFired,
                oro: jugador.damageDealt ~/ 10,
                xp: jugador.damageDealt ~/ 5,
                mvp: mvp != null && jugador.id == mvp.id,
              ),
          ],
        );
      },
    );
  }

  String? _fotoDe(int slot) {
    for (final persona in widget.sala.participantes) {
      if (persona.slot == slot) {
        return persona.fotoPerfilUrl;
      }
    }
    return null;
  }

  Future<void> _iniciarGrabacion() async {
    if (_cerrado || _grabando || _enviandoVoz) {
      return;
    }
    final permitido = await _grabadora.hasPermission();
    if (!permitido) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Necesitamos el micrófono para las notas de voz.'),
          ),
        );
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final ruta =
        '${dir.path}${Platform.pathSeparator}crazycat_${DateTime.now().millisecondsSinceEpoch}.wav';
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
    final cid = '${_yoId ?? 0}-${++_contadorAccion}';
    try {
      final data = await _api.audioCrazycat(
        widget.sala.id,
        ruta,
        cid: cid,
        nombre: 'nota.wav',
      );
      if (_cerrado) {
        return;
      }
      _cidVistos.add(cid);
      final url = asString(data['url']) ?? '';
      final duracion = asInt(data['duracion']) ?? 1;
      if (url.isEmpty) {
        return;
      }
      _session.applyRemote(
        SayAudio(
          playerId: _miId,
          url: url,
          durationSeconds: duracion,
        ),
      );
      await _reproducirNota(url);
    } on ApiException catch (error) {
      if (_gestionarError(error)) {
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.detalle)),
        );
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
      await _reproductorVoz.stop();
      await _reproductorVoz.play(UrlSource(url));
    } catch (_) {
      await BgmController.unduck();
    }
  }
}
