import 'package:flutter/foundation.dart';

class AppConfig {
  static const String googleWebClientId =
      '519429005769-ta2fpa67mjtnh7f8ebqieardk9d0enpl.apps.googleusercontent.com';

  static const String googleAndroidClientId =
      '519429005769-fi75lsml0l0ohhu5s1e0ucfs1ijheh54.apps.googleusercontent.com';

  /// Emulador Android: 10.0.2.2 es el localhost de tu PC.
  /// OJO: esta dirección SOLO funciona en el emulador de Android.
  static const String apiBaseUrlAndroidEmulator = 'http://10.0.2.2:3000';

  /// Simulador iOS / macOS / escritorio / web: comparten la red del host,
  /// así que hay que usar localhost directo (127.0.0.1).
  static const String apiBaseUrlLocalhost = 'http://127.0.0.1:3000';

  /// Producción por defecto para builds release sin `--dart-define`.
  static const String apiBaseUrlProduction = 'https://api.nodara.lat';
  static const String adminApiBaseUrlProduction =
      'https://admin-api.nodara.lat';

  /// Dispositivo real en desarrollo: IP de tu PC en la red local (sobrescribible con --dart-define=API_BASE_URL=...)
  static const String apiBaseUrlDevice = 'http://192.168.1.4:3000';

  /// ngrok: URL pública para que cualquiera se conecte (sin estar en tu red)
  /// 1. Pon useNgrok = true
  /// 2. Pega tu URL de ngrok en apiBaseUrlNgrok (cambia cada vez que reinicias ngrok)
  static const bool useNgrok = false;
  static const String apiBaseUrlNgrok =
      'https://8f83-190-43-252-228.ngrok-free.app';

  /// Host local correcto según la plataforma donde corre la app.
  /// En debug se asume emulador/simulador; en release, dispositivo real.
  static String get _localBaseUrl {
    if (useNgrok) return apiBaseUrlNgrok;

    if (!kDebugMode) {
      return apiBaseUrlProduction;
    }

    if (kIsWeb) {
      return apiBaseUrlLocalhost;
    }

    // Solo el emulador Android necesita el alias 10.0.2.2.
    if (defaultTargetPlatform == TargetPlatform.android) {
      return apiBaseUrlAndroidEmulator;
    }

    // iOS simulator, macOS, Windows, Linux y web comparten la red del host.
    return apiBaseUrlLocalhost;
  }

  /// Prioridad: `--dart-define=API_BASE_URL` > producción (release) / local (debug).
  static String get apiBaseUrl {
    const configured = String.fromEnvironment('API_BASE_URL');
    return configured.isEmpty ? _localBaseUrl : configured;
  }

  /// BackendAdminweb (rider console API + uploaded media). Override with
  /// `--dart-define=ADMIN_API_BASE_URL=...` when app_backend is tunneled
  /// or hosted on another origin.
  static String get adminApiBaseUrl {
    const configured = String.fromEnvironment('ADMIN_API_BASE_URL');
    if (configured.isNotEmpty) return configured;
    const configuredApi = String.fromEnvironment('API_BASE_URL');
    if (!kDebugMode && configuredApi.isEmpty) {
      return adminApiBaseUrlProduction;
    }
    return _adminOrigin(Uri.parse(apiBaseUrl)).origin;
  }

  /// Local hosts and LAN IPs run BackendAdminweb next to app_backend on port
  /// 3001; any other host is assumed to proxy both behind one origin.
  static Uri _adminOrigin(Uri apiUri) {
    final isLocalOrIp =
        apiUri.host == 'localhost' ||
        apiUri.host == '127.0.0.1' ||
        apiUri.host == '10.0.2.2' ||
        RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(apiUri.host);
    return isLocalOrIp
        ? Uri(scheme: apiUri.scheme, host: apiUri.host, port: 3001)
        : Uri(
            scheme: apiUri.scheme,
            host: apiUri.host,
            port: apiUri.hasPort ? apiUri.port : null,
          );
  }

  /// Resolves relative `/uploads/...` paths and rewrites `localhost:3001` /
  /// `127.0.0.1:3001` media URLs using the active media origin (scheme, host,
  /// and port) so emulators, physical devices, and HTTPS/ngrok tunnels all load
  /// uploaded media cleanly.
  static String? resolveMediaUrl(String? raw, {String? baseUrl}) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final mediaOriginUri = _adminOrigin(Uri.parse(baseUrl ?? apiBaseUrl));
    final mediaOrigin = mediaOriginUri.origin;

    if (trimmed.startsWith('/uploads/')) {
      return '$mediaOrigin$trimmed';
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1') &&
        uri.port == 3001) {
      return mediaOriginUri
          .replace(
            path: uri.path,
            query: uri.hasQuery ? uri.query : null,
            fragment: uri.hasFragment ? uri.fragment : null,
          )
          .toString();
    }

    return trimmed;
  }

  /// Thumbnail of an uploaded photo at least [pixels] wide, in the sizes
  /// BackendAdminweb renders. Larger needs and external photos keep [url].
  static String thumbnailUrl(String url, int pixels) {
    final uri = Uri.tryParse(url);
    if (uri == null || pixels > 640 || !uri.path.startsWith('/uploads/')) {
      return url;
    }
    return uri
        .replace(
          queryParameters: {
            ...uri.queryParameters,
            'w': pixels <= 320 ? '320' : '640',
          },
        )
        .toString();
  }
}
