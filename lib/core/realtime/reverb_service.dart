import 'dart:async';
import 'dart:convert';

import 'package:dart_pusher_channels/dart_pusher_channels.dart';
import 'package:miwichat_flutter/core/config/app_config.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/realtime/signalr_tiempo_real.dart';

class ReverbService {
  /// Primera espera tras un error de conexion; se dobla en cada intento.
  static const _esperaMinima = Duration(seconds: 1);

  /// Tope de la espera entre reintentos.
  static const _esperaMaxima = Duration(seconds: 30);

  final _dotnet = SignalRTiempoReal();
  PusherChannelsClient? _cliente;
  PrivateChannel? _canal;
  final List<StreamSubscription<dynamic>> _subs = [];
  StreamSubscription<dynamic>? _subVida;
  Timer? _reintento;
  int _erroresSeguidos = 0;
  int _conexiones = 0;
  bool _conectado = false;

  Future<void> escucharConversacion({
    required String token,
    Future<String> Function()? tokenActual,
    required int conversacionId,
    required void Function(Mensaje mensaje) onMensaje,
    required void Function(int mensajeId, int? lectorId) onLeido,
  }) async {
    if (AppConfig.usaSignalR) {
      await _dotnet.escucharChat(
        token: token,
        tokenActual: tokenActual,
        conversacionId: conversacionId,
        onMensaje: onMensaje,
        onLeido: onLeido,
      );
      return;
    }
    await cerrar();
    try {
      await _conectar();
      final canal = _cliente!.privateChannel(
        'private-conversacion.$conversacionId',
        authorizationDelegate: EndpointAuthorizableChannelTokenAuthorizationDelegate.forPrivateChannel(
          authorizationEndpoint: Uri.parse('${AppConfig.apiBaseUrl}/broadcasting/auth'),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );
      _canal = canal;
      canal.subscribe();

      _subs.add(
        canal.bind('mensaje.enviado').listen((evento) {
          final data = _datos(evento);
          final crudo = data['mensaje'];
          if (crudo is Map) {
            onMensaje(Mensaje.fromJson(asMap(crudo)));
          }
        }),
      );
      _subs.add(
        canal.bind('mensaje.leido').listen((evento) {
          final data = _datos(evento);
          final id = asInt(data['mensaje_id']);
          if (id != null) {
            onLeido(id, asInt(data['usuario_id']));
          }
        }),
      );
    } catch (_) {
      await cerrar();
    }
  }

  Future<void> escucharUsuario({
    required String token,
    Future<String> Function()? tokenActual,
    required int usuarioId,
    required void Function(Mensaje mensaje, String titulo) onMensaje,
    void Function(NotificacionApp notificacion)? onNotificacion,
  }) async {
    if (AppConfig.usaSignalR) {
      await _dotnet.escucharUsuario(
        token: token,
        tokenActual: tokenActual,
        onMensaje: onMensaje,
        onNotificacion: onNotificacion,
      );
      return;
    }
    await cerrar();
    try {
      await _conectar();
      final canal = _cliente!.privateChannel(
        'private-usuario.$usuarioId',
        authorizationDelegate: EndpointAuthorizableChannelTokenAuthorizationDelegate.forPrivateChannel(
          authorizationEndpoint: Uri.parse('${AppConfig.apiBaseUrl}/broadcasting/auth'),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );
      _canal = canal;
      canal.subscribe();
      _subs.add(
        canal.bind('mensaje.enviado').listen((evento) {
          final data = _datos(evento);
          final crudo = data['mensaje'];
          if (crudo is Map) {
            final mapa = asMap(crudo);
            final autor = mapa['autor'] is Map ? asMap(mapa['autor']) : <String, dynamic>{};
            final titulo = asString(autor['nombre_usuario']) ?? 'Nuevo mensaje';
            onMensaje(Mensaje.fromJson(mapa), titulo);
          }
        }),
      );
      if (onNotificacion != null) {
        _subs.add(
          canal.bind('notificacion.creada').listen((evento) {
            final data = _datos(evento);
            final crudo = data['notificacion'];
            if (crudo is Map) {
              onNotificacion(NotificacionApp.fromJson(asMap(crudo)));
            }
          }),
        );
      }
    } catch (_) {
      await cerrar();
    }
  }

  /// Cierto cuando el socket esta conectado y el canal suscrito, y por tanto
  /// admite mandar eventos de cliente. Quien lo use decide si le vale el
  /// socket o tiene que tirar de HTTP.
  ///
  /// El estado del canal no se limpia solo cuando el socket se cae, asi que
  /// hay que mirar tambien la conexion: si no, tras un corte seguiriamos
  /// creyendo que el canal vive.
  bool get suscrito => AppConfig.usaSignalR
      ? _dotnet.suscrito
      : _conectado && _canal?.state?.status == ChannelStatus.subscribed;

  /// Manda un evento directamente al resto de miembros del canal, sin pasar
  /// por Laravel. Reverb lo reparte y no cuesta ni una peticion HTTP, que es
  /// lo que permite refrescar la partida varias veces por segundo.
  ///
  /// No hay acuse de recibo: lo que tenga que llegar si o si debe ir tambien
  /// por HTTP.
  void emitir(String evento, Map<String, dynamic> datos) {
    if (AppConfig.usaSignalR) {
      _dotnet.emitir(evento, datos);
      return;
    }
    if (!suscrito) {
      return;
    }
    try {
      // Reverb exige el prefijo "client-" para los eventos entre clientes.
      _canal?.trigger(
        eventName: evento.startsWith('client-') ? evento : 'client-$evento',
        data: datos,
      );
    } catch (_) {
      // El socket se cayo entre medias; el respaldo por HTTP se encarga.
    }
  }

  Future<void> escucharPrivado({
    required String token,
    Future<String> Function()? tokenActual,
    required String canal,
    required Map<String, void Function(Map<String, dynamic> data)> eventos,
  }) async {
    if (AppConfig.usaSignalR) {
      await _dotnet.escucharCanal(
        token: token,
        tokenActual: tokenActual,
        canal: canal,
        eventos: eventos,
      );
      return;
    }
    await cerrar();
    try {
      await _conectar();
      final canalPrivado = _cliente!.privateChannel(
        canal,
        authorizationDelegate:
            EndpointAuthorizableChannelTokenAuthorizationDelegate.forPrivateChannel(
          authorizationEndpoint: Uri.parse('${AppConfig.apiBaseUrl}/broadcasting/auth'),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );
      _canal = canalPrivado;
      canalPrivado.subscribe();
      for (final entrada in eventos.entries) {
        _subs.add(
          canalPrivado.bind(entrada.key).listen((evento) {
            entrada.value(_datos(evento));
          }),
        );
      }
    } catch (_) {
      await cerrar();
    }
  }

  Future<void> _conectar() async {
    final opciones = PusherChannelsOptions.fromHost(
      scheme: AppConfig.reverbScheme,
      host: AppConfig.reverbHost,
      key: AppConfig.reverbKey,
      port: AppConfig.reverbPort,
    );
    late final PusherChannelsClient cliente;
    cliente = PusherChannelsClient.websocket(
      options: opciones,
      // Si el socket se cierra solo, la libreria reconecta por su cuenta
      // pasado este minimo. Los errores de conexion los reintentamos
      // nosotros con espera creciente en [_alFallarConexion].
      minimumReconnectDelayDuration: _esperaMinima,
      connectionErrorHandler: (error, stack, refresh) =>
          _alFallarConexion(cliente, refresh),
    );
    _cliente = cliente;
    _conectado = false;
    _conexiones = 0;
    _erroresSeguidos = 0;
    _subVida = cliente.lifecycleStream.listen((estado) {
      if (_cliente != cliente) {
        return;
      }
      final establecida =
          estado == PusherChannelsClientLifeCycleState.establishedConnection;
      _conectado = establecida;
      if (!establecida) {
        return;
      }
      _erroresSeguidos = 0;
      _conexiones++;
      // La primera conexion la suscribe quien llamo a escuchar*; en las
      // siguientes (reconexiones) el servidor ya no conoce el canal y hay
      // que volver a pedirlo, cosa que la libreria no hace sola.
      if (_conexiones > 1) {
        try {
          _canal?.subscribeIfNotUnsubscribed();
        } catch (_) {}
      }
    });
    await cliente.connect();
  }

  /// Reintenta con espera exponencial (1, 2, 4... hasta 30 s) y un poco de
  /// azar, para que cien clientes no vuelvan todos en el mismo instante
  /// cuando Reverb se reinicia.
  void _alFallarConexion(PusherChannelsClient cliente, void Function() refresh) {
    if (_cliente != cliente) {
      return;
    }
    _conectado = false;
    _erroresSeguidos++;
    final potencia = (_erroresSeguidos - 1).clamp(0, 10);
    var ms = _esperaMinima.inMilliseconds * (1 << potencia);
    ms = ms.clamp(_esperaMinima.inMilliseconds, _esperaMaxima.inMilliseconds);
    final azar = (ms * 0.2 * ((DateTime.now().microsecond % 1000) / 1000)).round();
    _reintento?.cancel();
    _reintento = Timer(Duration(milliseconds: ms + azar), () {
      if (_cliente != cliente) {
        return;
      }
      try {
        refresh();
      } catch (_) {}
    });
  }

  Future<void> cerrar() async {
    try {
      await _dotnet.cerrar().timeout(const Duration(milliseconds: 800));
    } catch (_) {}
    _reintento?.cancel();
    _reintento = null;
    _subVida?.cancel();
    _subVida = null;
    _conectado = false;
    final subs = List<StreamSubscription<dynamic>>.of(_subs);
    _subs.clear();
    for (final sub in subs) {
      sub.cancel();
    }
    final canal = _canal;
    _canal = null;
    final cliente = _cliente;
    _cliente = null;
    try {
      canal?.unsubscribe();
    } catch (_) {}
    try {
      cliente?.disconnect();
      cliente?.dispose();
    } catch (_) {}
  }

  Map<String, dynamic> _datos(ChannelReadEvent evento) {
    final mapa = evento.tryGetDataAsMap();
    if (mapa != null) {
      return mapa;
    }
    final data = evento.data;
    if (data is Map) {
      return asMap(data);
    }
    if (data is String && data.isNotEmpty) {
      try {
        return asMap(jsonDecode(data));
      } catch (_) {}
    }
    return {};
  }
}
