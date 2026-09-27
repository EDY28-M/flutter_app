import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/app_config.dart';
import '../firebase_options.dart';

// Manejador en segundo plano (debe ser Top-Level)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint("Notificación Push recibida en 2do plano: ${message.messageId}");
}

class FCMService {
  static final FCMService _instance = FCMService._internal();
  factory FCMService() => _instance;
  FCMService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> init() async {
    try {
      // 1. Inicializar Firebase si aún no lo está (Atrapamos el error si no hay GoogleService-Info)
      try {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      } catch (e) {
        debugPrint("Advertencia: Firebase (Firebase.initializeApp) puede requerir 'DefaultFirebaseOptions'. Error: $e");
      }

      // 2. Solicitar permisos (Importante para iOS)
      NotificationSettings settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      
      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('Usuario autorizó notificaciones push.');
        
        // 3. Obtener el Token FCM
        String? token = await _messaging.getToken();
        debugPrint('FCM Token Generado: $token');
        
        // Lo mandamos al Backend si ya estamos logueados
        if (token != null) {
          await _sendTokenToBackend(token);
        }

        // 4. Manejar actualización dinámica de token (si cambia por caducidad de Firebase)
        _messaging.onTokenRefresh.listen((newToken) {
          debugPrint('FCM Token Refrescado: $newToken');
          _sendTokenToBackend(newToken);
        });

      } else {
        debugPrint('Usuario denegó notificaciones push.');
      }

      // 5. Configurar manejadores de notificaciones (Primer y Segundo plano)
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('Mensaje Push recibido en PRIMER PLANO: ${message.notification?.title}');
        // Aquí puedes disparar una notificación local con flutter_local_notifications si quieres
      });

    } catch (e) {
      debugPrint("Error general en FCM Service: $e");
    }
  }

  // Envía silenciosamente el token al Backend de NestJS
  Future<void> _sendTokenToBackend(String token) async {
    try {
      final jwtToken = await _storage.read(key: 'jwt_token');
      if (jwtToken == null) return; // Si no hay usuario logueado, no lo manda

      final url = Uri.parse('${AppConfig.apiBaseUrl}/users/fcm-token');
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $jwtToken',
        },
        body: jsonEncode({'fcmToken': token}),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint("FCM Token guardado en el servidor ✅");
      } else {
        debugPrint("Error al enviar FCM Token (${response.statusCode}): ${response.body}");
      }
    } catch (e) {
      debugPrint("Error de red enviando FCM: $e");
    }
  }
}
