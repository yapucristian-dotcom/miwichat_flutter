import 'dart:async';
import 'dart:convert';

import 'package:miwichat_flutter/core/config/app_config.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:signalr_netcore/signalr_client.dart';

class SignalRTiempoReal {
  static const _esperas = [1000, 2000, 4000, 8000, 16000, 30000];

  HubConnection? _hub;
  Future<void> Function()? _reentrar;
  bool suscrito = false;

  Future<void> escucharChat({
    required String token,
    Future<String> Function()? tokenActual,
    required int conversacionId,
    required void Function(Mensaje mensaje) onMensaje,
    required void Function(int mensajeId, int? lectorId) onLeido,
  }) async {
    await _abrir('${AppConfig.hubBaseUrl}/hubs/chat', tokenActual ?? () async => token, (hub) async {
      hub.on('mensaje.enviado', (args) {
        final crudo = _mapa(args)['mensaje'];
        if (crudo is Map) onMensaje(Mensaje.fromJson(asMap(crudo)));
      });
      hub.on('mensaje.leido', (args) {
        final data = _mapa(args);
        final id = asInt(data['mensaje_id']);
        if (id != null) onLeido(id, asInt(data['usuario_id']));
      });
      _reentrar = () => hub.invoke('UnirseConversacion', args: [conversacionId]);
    });
  }

  Future<void> escucharUsuario({
    required String token,
    Future<String> Function()? tokenActual,
    required void Function(Mensaje mensaje, String titulo) onMensaje,
    void Function(NotificacionApp notificacion)? onNotificacion,
  }) async {
    await _abrir('${AppConfig.hubBaseUrl}/hubs/chat', tokenActual ?? () async => token, (hub) async {
      hub.on('mensaje.enviado', (args) {
        final crudo = _mapa(args)['mensaje'];
        if (crudo is! Map) return;
        final mapa = asMap(crudo);
        final autor = mapa['autor'] is Map ? asMap(mapa['autor']) : <String, dynamic>{};
        onMensaje(Mensaje.fromJson(mapa), asString(autor['nombre_usuario']) ?? 'Nuevo mensaje');
      });
      if (onNotificacion != null) {
        hub.on('notificacion.creada', (args) {
          final crudo = _mapa(args)['notificacion'];
          if (crudo is Map) onNotificacion(NotificacionApp.fromJson(asMap(crudo)));
        });
      }
      _reentrar = () async {};
    });
  }

  Future<void> escucharCanal({
    required String token,
    Future<String> Function()? tokenActual,
    required String canal,
    required Map<String, void Function(Map<String, dynamic> data)> eventos,
  }) async {
    await _abrir('${AppConfig.hubBaseUrl}/hubs/juegos', tokenActual ?? () async => token, (hub) async {
      for (final entrada in eventos.entries) {
        hub.on(entrada.key, (args) => entrada.value(_mapa(args)));
      }
      _reentrar = () => hub.invoke('Unirse', args: [canal]);
    });
  }

  void emitir(String evento, Map<String, dynamic> datos) {
    final hub = _hub;
    if (hub == null || !suscrito) return;
    final nombre = evento.startsWith('client-') ? evento.substring(7) : evento;
    hub.invoke('Emitir', args: [nombre, datos]).ignore();
  }

  Future<void> cerrar() async {
    suscrito = false;
    _reentrar = null;
    final hub = _hub;
    _hub = null;
    if (hub == null) return;
    try {
      await hub.stop().timeout(const Duration(milliseconds: 800));
    } catch (_) {
      // El plazo no puede dejar el hub reconectando: seguiría vivo al
      // salir de la sala y el resto de la app iría a tirones.
      unawaited(() async {
        try {
          await hub.stop();
        } catch (_) {}
      }());
    }
  }

  Future<void> _abrir(
    String url,
    Future<String> Function() tokenActual,
    Future<void> Function(HubConnection hub) preparar,
  ) async {
    await cerrar();
    final hub = HubConnectionBuilder()
        .withUrl(
          url,
          options: HttpConnectionOptions(
            accessTokenFactory: tokenActual,
          ),
        )
        .withAutomaticReconnect(retryDelays: _esperas)
        .build();
    hub.onreconnecting(({Exception? error}) {
      if (_hub != hub) {
        return;
      }
      suscrito = false;
    });
    hub.onreconnected(({String? connectionId}) async {
      if (_hub != hub) {
        try {
          await hub.stop();
        } catch (_) {}
        return;
      }
      try {
        await _reentrar?.call();
        suscrito = true;
      } catch (_) {
        suscrito = false;
      }
    });
    hub.onclose(({Exception? error}) {
      if (_hub == hub) {
        suscrito = false;
      }
    });
    await preparar(hub);
    _hub = hub;
    await hub.start();
    if (_hub != hub) {
      try {
        await hub.stop();
      } catch (_) {}
      return;
    }
    await _reentrar?.call();
    suscrito = hub.state == HubConnectionState.Connected;
  }

  Map<String, dynamic> _mapa(List<Object?>? args) {
    if (args == null || args.isEmpty) return {};
    final primero = args.first;
    if (primero is Map) return asMap(primero);
    if (primero is String && primero.isNotEmpty) {
      try {
        return asMap(jsonDecode(primero));
      } catch (_) {}
    }
    return {};
  }
}
