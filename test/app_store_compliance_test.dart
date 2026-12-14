import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:flutter_application/providers/auth_provider.dart';
import 'package:flutter_application/providers/rider_session_provider.dart';
import 'package:flutter_application/screens/welcome_screen.dart';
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

  test('AuthProvider toggles guest browsing cleanly', () async {
    final rider = RiderSessionProvider();
    final auth = AuthProvider(riderSession: rider);
    addTearDown(() {
      auth.dispose();
      rider.dispose();
    });
    await Future<void>.delayed(Duration.zero);

    expect(auth.isLoggedIn, isFalse);
    expect(auth.isGuest, isFalse);
    expect(auth.canBrowseCatalog, isFalse);

    auth.enterGuestMode();
    expect(auth.isGuest, isTrue);
    expect(auth.canBrowseCatalog, isTrue);

    auth.exitGuestMode();
    expect(auth.isGuest, isFalse);
    expect(auth.canBrowseCatalog, isFalse);
  });

  testWidgets('WelcomeScreen offers guest exploration and legal sheets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final rider = RiderSessionProvider();
    final auth = AuthProvider(riderSession: rider);
    addTearDown(() {
      auth.dispose();
      rider.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: rider),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: const MaterialApp(home: WelcomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final guestFinder = find.text('Explorar tiendas sin cuenta');
    expect(guestFinder, findsOneWidget);
    await tester.ensureVisible(guestFinder);
    await tester.tap(guestFinder);
    expect(auth.isGuest, isTrue);

    unawaited(
      LegalSheets.showPrivacy(tester.element(find.byType(WelcomeScreen))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Política de Privacidad'), findsOneWidget);
  });
}
