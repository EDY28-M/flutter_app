import 'package:flutter_application/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthService.isRiderSession', () {
    test('opens the rider console when app_backend answers role rider', () {
      expect(
        AuthService.isRiderSession({
          'access_token': 'a',
          'user': {'id': 'u1', 'role': 'rider', 'rider_profile_id': 'r1'},
        }),
        isTrue,
      );
    });

    test('reads the role from a wrapped data payload', () {
      expect(
        AuthService.isRiderSession({
          'data': {
            'user': {'role': 'rider'},
          },
        }),
        isTrue,
      );
    });

    test('treats customers and payloads without a role as customers', () {
      expect(
        AuthService.isRiderSession({
          'user': {'role': 'customer'},
        }),
        isFalse,
      );
      expect(
        AuthService.isRiderSession({
          'user': {'id': 'u1'},
        }),
        isFalse,
      );
      expect(AuthService.isRiderSession({'access_token': 'a'}), isFalse);
    });
  });
}
