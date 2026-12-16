import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';

void main() {
  test('varias peticiones con 401 renuevan el token una sola vez', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://prueba.local'));
    final adaptador = _Adaptador();
    dio.httpClientAdapter = adaptador;
    var cierres = 0;
    var access = 'viejo';
    var refresh = 'refresh-1';
    final api = ApiClient(dio: dio, tokenProvider: () => access);
    api.refreshTokenProvider = () => refresh;
    api.onTokens = (nuevo, nuevoRefresh) async {
      access = nuevo;
      refresh = nuevoRefresh;
    };
    api.onUnauthorized = () => cierres++;

    await Future.wait([
      api.recuperar('ana@miwi.local'),
      api.recuperar('ana@miwi.local'),
    ]);

    expect(adaptador.refrescos, 1);
    expect(cierres, 0);
  });
}

class _Adaptador implements HttpClientAdapter {
  int refrescos = 0;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final cuerpo = options.data;
    final esRefresh = options.uri.path.contains('/auth/refresh') ||
        (cuerpo is Map && cuerpo.containsKey('refresh_token'));
    if (esRefresh) {
      refrescos++;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      return _json(200, {
        'success': true,
        'data': {'token': 'nuevo', 'refresh_token': 'refresh-2'},
      });
    }
    if (options.headers['Authorization'] == 'Bearer nuevo') {
      return _json(200, {'success': true, 'data': {}});
    }
    return _json(401, {'success': false, 'message': 'vencido'});
  }

  ResponseBody _json(int status, Map<String, dynamic> cuerpo) {
    return ResponseBody.fromString(
      jsonEncode(cuerpo),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}
