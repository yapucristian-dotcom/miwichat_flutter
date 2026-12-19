import 'dart:async';

import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/reverb_service.dart';
import 'package:miwichat_flutter/core/session/session_controller.dart';
import 'package:miwichat_flutter/features/juegos/rabbit/rabbit_models.dart';
import 'package:provider/provider.dart';
import 'package:rabbit_panic/rabbit_panic.dart';

class RabbitPartidaPage extends StatefulWidget {
  const RabbitPartidaPage({super.key, required this.sala});

  final SalaRabbit sala;

  @override
  State<RabbitPartidaPage> createState() => _RabbitPartidaPageState();
}

class _RabbitPartidaPageState extends State<RabbitPartidaPage> {
  final _reverb = ReverbService();
  late final ApiClient _api;
  late final int? _yoId;
  late final bool _soyAnfitrion;
  late final int _slotLocal;
  late final GameSession _sesion;
  Timer? _red;
  Timer? _sala;
  bool _cerrado = false;
  bool _publicando = false;
  bool _sincronizando = false;
  bool _saliendo = false;
  bool _finPublicado = false;
  int _despuesId = 0;
  final _seqPorSlot = <int, int>{};
  DateTime _ultimoHttp = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _ultimoSocket = DateTime.fromMillisecondsSinceEpoch(0);
  int _revMascara = -1;

  @override
  void initState() {
    super.initState();
    final sesionApp = context.read<SessionController>();
    _api = sesionApp.api;
    _yoId = sesionApp.usuario?.id;
    _soyAnfitrion = widget.sala.soyAnfitrion;
    _slotLocal = widget.sala.slotDe(_yoId);
    final asientos = [
      for (final participante in widget.sala.participantes)
        AsientoPartida(slot: participante.slot),
    ];
    final modo = widget.sala.competitivo ? MatchMode.competitivo : MatchMode.cooperativo;
    final semilla = widget.sala.semilla ?? 1;
    if (_soyAnfitrion) {
      _sesion = LocalGameSession(
        asientos: asientos,
        modo: modo,
        semilla: semilla,
        hostInputDelayTicks: GameConfig.hostInputDelayTicksOnline,
      );
    } else {
      final previa = LocalGameSession(
        asientos: asientos,
        modo: modo,
        semilla: semilla,
      );
      _sesion = SnapshotGameSession(
        inicial: previa.state,
        slotLocal: _slotLocal,
        onLocalInput: _enviarDireccion,
      );
    }
    _sesion.addListener(_alCambiar);
    _escuchar();
    _red = Timer.periodic(const Duration(milliseconds: 33), (_) => _cicloRed());
    _sala = Timer.periodic(const Duration(seconds: 2), (_) => _mirarSala());
  }

  @override
  void dispose() {
    _cerrado = true;
    _red?.cancel();
    _sala?.cancel();
    _sesion.removeListener(_alCambiar);
    _reverb.cerrar();
    super.dispose();
  }

  void _alCambiar() {
    if (_soyAnfitrion && _sesion.state.fase != FasePartida.jugando) {
      _publicarFin();
    }
  }

  bool get _partidaTerminada => _sesion.state.fase != FasePartida.jugando;

  Future<void> _escuchar() async {
    final sesion = context.read<SessionController>();
    final token = sesion.token;
    if (token == null) {
      return;
    }
    await _reverb.escucharPrivado(
      token: token,
      tokenActual: () async => sesion.token ?? token,
      canal: 'private-rabbit.${widget.sala.id}',
      eventos: {
        'client-accion': _recibirAccion,
        'rabbit.accion': _recibirAccion,
        'client-estado': _recibirEstado,
        'rabbit.estado': _recibirEstado,
        'rabbit.sala': (data) {
          final crudo = data['sala'];
          if (crudo is! Map || !mounted || _saliendo) {
            return;
          }
          final sala = SalaRabbit.fromJson(asMap(crudo), yoId: _yoId);
          if (!sala.enJuego && !_partidaTerminada) {
            _volver();
          }
        },
      },
    );
  }

  void _enviarDireccion(GameEvent event) {
    if (event is! CambiarDireccion) {
      return;
    }
    final cuerpo = {
      'tipo': 'dir',
      'usuario_id': _yoId,
      'slot': _slotLocal,
      'direccion': event.direccion.name,
      'seq': event.seq,
    };
    _reverb.emitir('accion', cuerpo);
    unawaited(_api.accionRabbit(widget.sala.id, cuerpo).catchError((_) {}));
  }

  void _recibirAccion(Map<String, dynamic> data) {
    if (!_soyAnfitrion || _cerrado) {
      return;
    }
    _aplicarAccion(data);
  }

  void _recibirEstado(Map<String, dynamic> data) {
    if (_soyAnfitrion || _cerrado) {
      return;
    }
    final crudo = data['estado'] ?? data['partida'] ?? data;
    if (crudo is Map) {
      _aplicarSnapshot(asMap(crudo));
    }
  }

  void _aplicarAccion(Map<String, dynamic> data) {
    final id = asInt(data['id']) ?? 0;
    if (id > 0 && id <= _despuesId) {
      return;
    }
    if (id > _despuesId) {
      _despuesId = id;
    }
    final usuarioId = asInt(data['usuario_id']);
    int? slot;
    if (usuarioId != null) {
      for (final participante in widget.sala.participantes) {
        if (participante.usuarioId == usuarioId) {
          slot = participante.slot;
          break;
        }
      }
    }
    slot ??= asInt(data['slot']);
    final nombre = asString(data['direccion']);
    if (slot == null || nombre == null) {
      return;
    }
    final seq = asInt(data['seq']) ?? 0;
    final visto = _seqPorSlot[slot] ?? 0;
    if (seq > 0 && seq <= visto) {
      return;
    }
    if (seq > visto) {
      _seqPorSlot[slot] = seq;
    }
    final direccion = Direccion.values.firstWhere(
      (item) => item.name == nombre,
      orElse: () => Direccion.ninguna,
    );
    if (direccion == Direccion.ninguna) {
      return;
    }
    _sesion.applyRemote(
      CambiarDireccion(
        slot: slot,
        direccion: direccion,
        seq: seq,
      ),
    );
  }

  void _aplicarSnapshot(Map<String, dynamic> json) {
    if (json['jugadores'] is! List) {
      return;
    }
    final sesion = _sesion;
    if (sesion is SnapshotGameSession) {
      sesion.applySnapshot(json);
    }
  }

  int _hashMascara() {
    var hash = 2166136261;
    for (final celda in _sesion.state.mascara.celdas) {
      hash ^= celda;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash;
  }

  Map<String, dynamic> _estadoSocket() {
    final json = Map<String, dynamic>.from(_sesion.state.toJson());
    final rev = _hashMascara();
    json['mascara_rev'] = rev;
    if (rev == _revMascara) {
      json.remove('mascara');
    } else {
      _revMascara = rev;
    }
    return json;
  }

  Duration get _intervaloHttp =>
      _reverb.suscrito ? const Duration(milliseconds: 750) : const Duration(milliseconds: 80);

  Future<void> _cicloRed() async {
    if (_cerrado || _saliendo) {
      return;
    }
    if (_soyAnfitrion) {
      final ahora = DateTime.now();
      if (ahora.difference(_ultimoSocket) >= const Duration(milliseconds: 60)) {
        _ultimoSocket = ahora;
        _reverb.emitir('estado', {'estado': _estadoSocket()});
      }
      if (_publicando || ahora.difference(_ultimoHttp) < _intervaloHttp) {
        return;
      }
      _publicando = true;
      _ultimoHttp = ahora;
      try {
        final acciones = await _api.estadoRabbit(
          widget.sala.id,
          _sesion.state.toJson(),
          despuesId: _despuesId,
        );
        for (final accion in acciones) {
          _aplicarAccion(accion);
        }
      } on ApiException {
        // El siguiente ciclo vuelve a publicar.
      } finally {
        _publicando = false;
      }
      return;
    }

    if (_sincronizando) {
      return;
    }
    final ahora = DateTime.now();
    if (ahora.difference(_ultimoHttp) < _intervaloHttp) {
      return;
    }
    _sincronizando = true;
    _ultimoHttp = ahora;
    try {
      final sync = await _api.sincronizarRabbit(widget.sala.id, despuesId: _despuesId);
      if (sync.terminada) {
        _volver();
        return;
      }
      if (!sync.enJuego && !_partidaTerminada) {
        _volver();
        return;
      }
      if (sync.estado != null) {
        _aplicarSnapshot(sync.estado!);
      }
    } on ApiException {
      // El socket o el siguiente sondeo recuperan el tablero.
    } finally {
      _sincronizando = false;
    }
  }

  Future<void> _mirarSala() async {
    if (_cerrado || _saliendo) {
      return;
    }
    try {
      final sala = await _api.salaRabbit(widget.sala.id);
      if (sala.terminada) {
        _volver();
        return;
      }
      if (!sala.enJuego && !_partidaTerminada) {
        _volver();
      }
    } on ApiException {
      // El aviso de la sala llega por el canal.
    }
  }

  Future<void> _publicarFin() async {
    if (!_soyAnfitrion || _saliendo || _finPublicado) {
      return;
    }
    _finPublicado = true;
    try {
      _reverb.emitir('estado', {'estado': _estadoSocket()});
      await _api.estadoRabbit(
        widget.sala.id,
        _sesion.state.toJson(),
        despuesId: _despuesId,
      );
    } on ApiException {
      _finPublicado = false;
    }
  }

  Future<void> _salir() async {
    if (_saliendo) {
      return;
    }
    _saliendo = true;
    if (_soyAnfitrion || _partidaTerminada) {
      try {
        if (_soyAnfitrion && _partidaTerminada) {
          await _api.estadoRabbit(
            widget.sala.id,
            _sesion.state.toJson(),
            despuesId: _despuesId,
          );
        }
        await _api.terminarPartidaRabbit(widget.sala.id);
      } on ApiException {
        // La sala se refresca al volver.
      }
    }
    _volver();
  }

  void _volver() {
    if (!mounted || _cerrado) {
      return;
    }
    _cerrado = true;
    final nav = Navigator.of(context);
    final partida = ModalRoute.of(context);
    if (partida != null) {
      nav.popUntil((route) => route == partida);
    }
    if (nav.canPop()) {
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final nombres = List<String>.filled(4, '');
    for (final participante in widget.sala.participantes) {
      if (participante.slot >= 0 && participante.slot < nombres.length) {
        nombres[participante.slot] = participante.nombreUsuario;
      }
    }
    return GameScreen(
      sesion: _sesion,
      comoPaquete: true,
      slotLocal: _slotLocal,
      nombres: nombres,
      onSalir: _salir,
      textoSalir: 'Regresar a la sala',
    );
  }
}
