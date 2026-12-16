import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:miwichat_flutter/core/api/api_client.dart';
import 'package:miwichat_flutter/core/api/api_exception.dart';
import 'package:miwichat_flutter/core/models/models.dart';
import 'package:miwichat_flutter/core/session/session_store.dart';

class SessionController extends ChangeNotifier {
  SessionController({
    required this.api,
    required this.store,
  }) {
    api.onUnauthorized = cerrarSesion;
    api.refreshTokenProvider = () => refreshToken;
    api.onTokens = (access, refresh) async {
      token = access;
      refreshToken = refresh;
      await store.guardarToken(access);
      await store.guardarRefresh(refresh);
      notifyListeners();
    };
  }

  final ApiClient api;
  final SessionStore store;
  Timer? _heartbeat;

  bool listo = false;
  String? token;
  String? refreshToken;
  Usuario? usuario;

  bool get autenticado => token != null && token!.isNotEmpty;
  bool get necesitaOnboarding =>
      autenticado && !(usuario?.onboardingCompleto ?? false);

  Future<void> iniciar() async {
    token = await store.leerToken();
    refreshToken = await store.leerRefresh();
    if (autenticado) {
      try {
        usuario = await api.usuario();
        _iniciarHeartbeat();
      } on ApiException catch (error) {
        if (error.codigo == 401 || error.codigo == 403) {
          await cerrarSesion();
        }
      } catch (_) {}
    }
    listo = true;
    notifyListeners();
  }

  Future<void> entrarConRespuesta(Map<String, dynamic> data) async {
    token = asString(data['token']);
    refreshToken = asString(data['refresh_token']);
    if (token == null) {
      return;
    }
    await store.guardarToken(token!);
    if (refreshToken != null) {
      await store.guardarRefresh(refreshToken!);
    }
    usuario = Usuario.fromJson(asMap(data['usuario']));
    _iniciarHeartbeat();
    notifyListeners();
  }

  Future<void> refrescarUsuario() async {
    if (!autenticado) {
      return;
    }
    usuario = await api.usuario();
    notifyListeners();
  }

  Future<void> cerrarSesion() async {
    if (token == null && usuario == null) {
      return;
    }
    _heartbeat?.cancel();
    _heartbeat = null;
    final teniaToken = token;
    if (teniaToken != null) {
      await api.logout(token: teniaToken);
    }
    token = null;
    refreshToken = null;
    usuario = null;
    await store.borrarToken();
    notifyListeners();
  }

  void _iniciarHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 45), (_) {
      api.heartbeat().ignore();
    });
    api.heartbeat().ignore();
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    super.dispose();
  }
}
