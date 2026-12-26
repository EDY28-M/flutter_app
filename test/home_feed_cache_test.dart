import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application/config/app_config.dart';
import 'package:flutter_application/providers/auth_provider.dart';
import 'package:flutter_application/providers/rider_session_provider.dart';
import 'package:flutter_application/screens/home_screen.dart';
import 'package:flutter_application/services/home_feed_cache.dart';
import 'package:flutter_application/services/store_service.dart';
import 'package:flutter_application/widgets/fastgo_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const HomeFeed _feed = [
  [],
  [
    {
      'id': 'p1',
      'name': 'Juane de gallina',
      'store_id': 's1',
      'branch_id': 'b1',
      'store_name': 'La Selva',
      'price_amount': 18,
    },
  ],
  [],
  [],
  [],
];

void main() {
  tearDown(() {
    HomeFeedCache.seedForTest(null);
    StoreService.clearCache();
  });

  test('a stored feed survives the JSON round trip', () {
    expect(HomeFeedCache.decode(jsonEncode(_feed)), _feed);
  });

  test('a feed with missing sections is rejected', () {
    expect(() => HomeFeedCache.decode('[[], []]'), throwsFormatException);
  });

  test('overlapping saves leave the newest feed and no partial file', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory.systemTemp.createTempSync('home_feed');
    addTearDown(() => dir.deleteSync(recursive: true));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final feeds = [
      for (var i = 0; i < 6; i++)
        <List<Map<String, dynamic>>>[
          [
            {'id': '$i', 'pad': 'x' * (60000 - i * 9000)},
          ],
          [],
          [],
          [],
          [],
        ],
    ];
    await Future.wait(feeds.map(HomeFeedCache.save));

    expect(dir.listSync().map((f) => f.uri.pathSegments.last), [
      'home_feed.json',
    ]);
    HomeFeedCache.seedForTest(null);
    await HomeFeedCache.restore();
    expect(HomeFeedCache.feed, feeds.last);
  });

  testWidgets('stored products paint on the first frame and stay offline', (
    tester,
  ) async {
    HomeFeedCache.seedForTest(_feed);
    final rider = RiderSessionProvider();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: rider),
          ChangeNotifierProvider(
            create: (_) => AuthProvider(riderSession: rider),
          ),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );

    expect(find.byType(FastGoLoading), findsNothing);
    expect(find.text('Juane de gallina'), findsWidgets);

    // Widget tests answer every request with HTTP 400, like a failed refresh.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Juane de gallina'), findsWidgets);
    expect(find.textContaining('lo último guardado'), findsOneWidget);
  });

  test('thumbnails cover uploaded photos up to 640 px only', () {
    const photo = 'https://api.nodara.lat/uploads/a.jpg';
    expect(AppConfig.thumbnailUrl(photo, 300), '$photo?w=320');
    expect(AppConfig.thumbnailUrl(photo, 600), '$photo?w=640');
    expect(AppConfig.thumbnailUrl(photo, 1170), photo);
    const external = 'https://images.unsplash.com/a.jpg';
    expect(AppConfig.thumbnailUrl(external, 300), external);
  });
}
