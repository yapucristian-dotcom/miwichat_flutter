import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore {
  SessionStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _claveToken = 'miwichat.token';
  static const _claveRefresh = 'miwichat.refresh';
  final FlutterSecureStorage _storage;

  Future<String?> leerToken() async {
    try {
      return await _storage.read(key: _claveToken);
    } catch (_) {
      return null;
    }
  }

  Future<String?> leerRefresh() async {
    try {
      return await _storage.read(key: _claveRefresh);
    } catch (_) {
      return null;
    }
  }

  Future<void> guardarToken(String token) async {
    await _storage.write(key: _claveToken, value: token);
  }

  Future<void> guardarRefresh(String token) async {
    await _storage.write(key: _claveRefresh, value: token);
  }

  Future<void> borrarToken() async {
    try {
      await _storage.delete(key: _claveToken);
      await _storage.delete(key: _claveRefresh);
    } catch (_) {}
  }
}
