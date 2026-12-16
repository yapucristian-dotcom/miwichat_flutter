import 'dart:io';

class AppConfig {
  static const _apiOverride = String.fromEnvironment('API_BASE_URL');
  static const _reverbHostOverride = String.fromEnvironment('REVERB_HOST');
  static const _reverbKeyOverride = String.fromEnvironment('REVERB_APP_KEY');
  static const _useCloudflare = bool.fromEnvironment(
    'USE_CLOUDFLARE',
    defaultValue: true,
  );
  static const useDotnet = bool.fromEnvironment(
    'USE_DOTNET',
    defaultValue: false,
  );
  static const useReverb = bool.fromEnvironment(
    'USE_REVERB',
    defaultValue: false,
  );

  static bool get usaSignalR => !useReverb;

  static bool get _isAndroidEmulator => Platform.isAndroid;

  static String get apiBaseUrl {
    if (_apiOverride.isNotEmpty) {
      return _apiOverride;
    }
    if (useDotnet) {
      return _isAndroidEmulator ? 'http://10.0.2.2:8080/api' : 'http://127.0.0.1:8080/api';
    }
    if (_useCloudflare) {
      return 'https://miwi-api.yaps.uk/api';
    }
    if (_isAndroidEmulator) {
      return 'http://10.0.2.2:8002/api';
    }
    return 'http://127.0.0.1:8002/api';
  }

  static String get reverbHost {
    if (_reverbHostOverride.isNotEmpty) {
      return _reverbHostOverride;
    }
    if (_useCloudflare) {
      return 'miwi-reverb.yaps.uk';
    }
    return _isAndroidEmulator ? '10.0.2.2' : '127.0.0.1';
  }

  static int get reverbPort => int.fromEnvironment(
        'REVERB_PORT',
        defaultValue: _useCloudflare ? 443 : 8082,
      );

  static String get reverbKey => _reverbKeyOverride.isNotEmpty
      ? _reverbKeyOverride
      : '7k2nq8x4m1p6w9z3b5c0';

  static String get hubBaseUrl {
    final api = apiBaseUrl;
    if (api.endsWith('/api')) {
      return api.substring(0, api.length - 4);
    }
    return api;
  }

  static String get reverbScheme => String.fromEnvironment(
        'REVERB_SCHEME',
        defaultValue: _useCloudflare ? 'wss' : 'ws',
      );
}
