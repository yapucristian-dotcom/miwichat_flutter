// Comprueba contra el Reverb de verdad que dos clientes pueden hablarse
// directamente por el canal privado de una sala, que es de lo que depende el
// tiempo real de CRAZYCAT.
//
//   dart run tool/probar_socket.dart <tokenAnfitrion> <tokenRival> <salaId>

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_pusher_channels/dart_pusher_channels.dart';

const _apiBase = 'http://127.0.0.1:8003/api';
const _reverbHost = '127.0.0.1';
const _reverbPuerto = 8082;
const _reverbKey = '7k2nq8x4m1p6w9z3b5c0';

Future<PrivateChannel> _suscribir(String token, String canal) async {
  final cliente = PusherChannelsClient.websocket(
    options: PusherChannelsOptions.fromHost(
      scheme: 'ws',
      host: _reverbHost,
      port: _reverbPuerto,
      key: _reverbKey,
    ),
    connectionErrorHandler: (error, _, __) => print('  error de conexion: $error'),
  );
  await cliente.connect();

  final privado = cliente.privateChannel(
    canal,
    authorizationDelegate:
        EndpointAuthorizableChannelTokenAuthorizationDelegate.forPrivateChannel(
      authorizationEndpoint: Uri.parse('$_apiBase/broadcasting/auth'),
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    ),
  );
  privado.subscribe();

  final limite = DateTime.now().add(const Duration(seconds: 12));
  while (privado.state?.status != ChannelStatus.subscribed) {
    if (DateTime.now().isAfter(limite)) {
      throw StateError('no se pudo suscribir a $canal');
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }

  return privado;
}

Future<void> main(List<String> args) async {
  // Las credenciales se leen de un archivo temporal en vez de pasarlas por la
  // linea de comandos.
  final banco = jsonDecode(
    File('${Directory.systemTemp.path}/crazycat_banco.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final tokenAnfitrion = banco['anfitrion'] as String;
  final tokenRival = banco['rival'] as String;
  final canal = 'private-crazycat.${banco['sala']}';

  print('Suscribiendo al anfitrion...');
  final anfitrion = await _suscribir(tokenAnfitrion, canal);
  print('  ok');

  print('Suscribiendo al rival...');
  final rival = await _suscribir(tokenRival, canal);
  print('  ok');

  final recibido = Completer<Map<String, dynamic>>();
  rival.bind('client-estado').listen((evento) {
    if (!recibido.isCompleted) {
      recibido.complete(evento.tryGetDataAsMap() ?? {});
    }
  });
  // Margen para que Reverb registre el bind antes del primer envio.
  await Future<void>.delayed(const Duration(milliseconds: 400));

  print('El anfitrion emite client-estado...');
  final salida = DateTime.now();
  anfitrion.trigger(
    eventName: 'client-estado',
    data: {'tick': 777, 'phase': 'idleTurn'},
  );

  final datos = await recibido.future.timeout(
    const Duration(seconds: 8),
    onTimeout: () => throw StateError('el rival no recibio nada'),
  );
  final ida = DateTime.now().difference(salida).inMilliseconds;

  print('El rival lo recibio en $ida ms: $datos');
  if (datos['tick'] != 777) {
    throw StateError('llego alterado: $datos');
  }

  // Y ahora en sentido contrario, que es como viajan las acciones.
  final vuelta = Completer<int>();
  anfitrion.bind('client-accion').listen((_) {
    if (!vuelta.isCompleted) {
      vuelta.complete(DateTime.now().millisecondsSinceEpoch);
    }
  });
  await Future<void>.delayed(const Duration(milliseconds: 300));

  final salida2 = DateTime.now();
  rival.trigger(eventName: 'client-accion', data: {'tipo': 'fire'});
  await vuelta.future.timeout(
    const Duration(seconds: 8),
    onTimeout: () => throw StateError('el anfitrion no recibio la accion'),
  );
  print(
    'La accion del rival llego al anfitrion en '
    '${DateTime.now().difference(salida2).inMilliseconds} ms',
  );

  print('');
  print('CORRECTO: los eventos entre clientes funcionan en las dos direcciones.');
}
