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

  /// Dispositivo real: IP de tu PC en la red local
  static const String apiBaseUrlDevice = 'http://172.16.0.5:3000';

  /// ngrok: URL pública para que cualquiera se conecte (sin estar en tu red)
  /// 1. Pon useNgrok = true
  /// 2. Pega tu URL de ngrok en apiBaseUrlNgrok (cambia cada vez que reinicias ngrok)
  static const bool useNgrok = false;
  static const String apiBaseUrlNgrok = 'https://8f83-190-43-252-228.ngrok-free.app';

  /// Host local correcto según la plataforma donde corre la app.
  /// En debug se asume emulador/simulador; en release, dispositivo real.
  static String get _localBaseUrl {
    if (useNgrok) return apiBaseUrlNgrok;

    if (kIsWeb) {
      return kDebugMode ? apiBaseUrlLocalhost : apiBaseUrlDevice;
    }

    // Solo el emulador Android necesita el alias 10.0.2.2.
    if (defaultTargetPlatform == TargetPlatform.android) {
      return kDebugMode ? apiBaseUrlAndroidEmulator : apiBaseUrlDevice;
    }

    // iOS simulator, macOS, Windows, Linux y web comparten la red del host.
    return kDebugMode ? apiBaseUrlLocalhost : apiBaseUrlDevice;
  }

  /// Prioridad: ngrok > plataforma local
  static String get apiBaseUrl => _localBaseUrl;
}
