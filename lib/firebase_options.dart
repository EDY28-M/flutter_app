import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Firebase configuration options for FastGo.
///
/// Android values mirror `android/app/google-services.json`.
/// iOS intentionally relies on `ios/Runner/GoogleService-Info.plist` via
/// `Firebase.initializeApp()` (no hardcoded iOS app ID) so native plist
/// provisioning is the single source of truth.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        throw UnsupportedError(
          'iOS Firebase configuration is loaded natively from '
          'ios/Runner/GoogleService-Info.plist via Firebase.initializeApp().',
        );
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macOS.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for Windows.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for Linux.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD9h17HHaZBwn9DJtbrZ2Vofujf95DdcDQ',
    appId: '1:649756744378:android:23e16a589e5ac919748083',
    messagingSenderId: '649756744378',
    projectId: 'fastgo-f6f1a',
    storageBucket: 'fastgo-f6f1a.firebasestorage.app',
  );
}
