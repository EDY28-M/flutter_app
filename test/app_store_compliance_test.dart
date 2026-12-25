import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:flutter_application/providers/auth_provider.dart';
import 'package:flutter_application/providers/rider_session_provider.dart';
import 'package:flutter_application/screens/auth_options_screen.dart';
import 'package:flutter_application/screens/email_login_screen.dart';
import 'package:flutter_application/screens/phone_login_screen.dart';
import 'package:flutter_application/widgets/auth_gate.dart';
import 'package:flutter_application/widgets/legal_sheets.dart';

void main() {
  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (_) async => null);
  });

  test('Signed-out users browse the catalog as guests', () async {
    final rider = RiderSessionProvider();
    final auth = AuthProvider(riderSession: rider);
    addTearDown(() {
      auth.dispose();
      rider.dispose();
    });
    await Future<void>.delayed(Duration.zero);

    expect(auth.isLoggedIn, isFalse);
    expect(auth.isGuest, isTrue);
  });

  testWidgets(
    'Guests get a sign-up dialog leading to every sign-in method',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final rider = RiderSessionProvider();
      final auth = AuthProvider(riderSession: rider);
      addTearDown(() {
        auth.dispose();
        rider.dispose();
      });
      var gateResult = true;
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
                // Reduced motion skips the coin's pop-in animation.
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => gateResult = requireCustomerAuth(
                      context,
                      reason: 'Inicia sesión para ver tu carrito.',
                    ),
                    child: const Text('Carrito'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> openPrompt() async {
        await tester.tap(find.text('Carrito'));
        await tester.pumpAndSettle();
      }

      await openPrompt();
      expect(gateResult, isFalse);
      expect(find.text('Inicia sesión para ver tu carrito'), findsOneWidget);
      expect(find.text('Registrarme gratis'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The dialog scrolls on short screens; reach the buttons like a user would.
      await tester.ensureVisible(find.text('Ahora no'));
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(find.text('Registrarme gratis'), findsNothing);

      await openPrompt();
      await tester.ensureVisible(find.text('Registrarme gratis'));
      await tester.tap(find.text('Registrarme gratis'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthOptionsScreen), findsOneWidget);
      expect(find.text('Continuar con Apple'), findsOneWidget);
      expect(find.text('Continuar con Google'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final phone = find.text('Continuar con celular');
      await tester.ensureVisible(phone);
      await tester.tap(phone);
      await tester.pumpAndSettle();
      expect(find.byType(PhoneLoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(PhoneLoginScreen))).pop();
      await tester.pumpAndSettle();

      final email = find.textContaining(
        '¿Repartidor o usas correo?',
        findRichText: true,
      );
      await tester.ensureVisible(email);
      await tester.tap(email);
      await tester.pumpAndSettle();
      expect(find.byType(EmailLoginScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(
        tester.element(find.byType(EmailLoginScreen)),
      ).popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();

      unawaited(LegalSheets.showPrivacy(tester.element(find.text('Carrito'))));
      await tester.pumpAndSettle();
      expect(find.text('Política de Privacidad'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
