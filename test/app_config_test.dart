import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application/config/app_config.dart';

void main() {
  group('AppConfig.resolveMediaUrl', () {
    test('returns null for null or blank inputs', () {
      expect(AppConfig.resolveMediaUrl(null), isNull);
      expect(AppConfig.resolveMediaUrl(''), isNull);
      expect(AppConfig.resolveMediaUrl('   '), isNull);
    });

    test(
      'resolves relative /uploads paths against local/emulator port 3001',
      () {
        expect(
          AppConfig.resolveMediaUrl(
            '/uploads/items/burger.webp',
            baseUrl: 'http://10.0.2.2:3000',
          ),
          'http://10.0.2.2:3001/uploads/items/burger.webp',
        );
        expect(
          AppConfig.resolveMediaUrl(
            '/uploads/items/burger.webp',
            baseUrl: 'http://172.16.0.5:3000',
          ),
          'http://172.16.0.5:3001/uploads/items/burger.webp',
        );
      },
    );

    test(
      'rewrites localhost:3001 and 127.0.0.1:3001 scheme, host, and port for HTTPS/ngrok',
      () {
        expect(
          AppConfig.resolveMediaUrl(
            'http://localhost:3001/uploads/stores/logo.png?v=2',
            baseUrl: 'https://demo.ngrok-free.app',
          ),
          'https://demo.ngrok-free.app/uploads/stores/logo.png?v=2',
        );
        expect(
          AppConfig.resolveMediaUrl(
            'http://127.0.0.1:3001/uploads/stores/cover.jpg',
            baseUrl: 'https://api.fastgo.pe:8443',
          ),
          'https://api.fastgo.pe:8443/uploads/stores/cover.jpg',
        );
      },
    );

    test(
      'rewrites localhost:3001 to emulator/device IP preserving port 3001',
      () {
        expect(
          AppConfig.resolveMediaUrl(
            'http://localhost:3001/uploads/a.png',
            baseUrl: 'http://10.0.2.2:3000',
          ),
          'http://10.0.2.2:3001/uploads/a.png',
        );
      },
    );

    test('leaves external CDN URLs untouched', () {
      const external = 'https://cdn.example.com/images/dish.webp';
      expect(
        AppConfig.resolveMediaUrl(
          external,
          baseUrl: 'https://demo.ngrok-free.app',
        ),
        external,
      );
    });
  });
}
