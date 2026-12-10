import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application/services/geo_service.dart';
import 'package:flutter_application/widgets/map_pin_renderer.dart';

const List<int> _kPngSignature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

Future<ui.Image> _decodePng(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(MapPinRenderer.clearCache);
  tearDown(MapPinRenderer.clearCache);

  group('MapPinRenderer', () {
    test(
      'rasterizes valid high-DPI PNG bytes for store, home, and rider pins',
      () async {
        expect(MapPinRenderer.peek(pixelRatio: 2.0, isDark: false), isNull);

        final pins = await MapPinRenderer.load(pixelRatio: 2.0, isDark: false);

        expect(pins.pixelRatio, 2.0);
        expect(pins.isDark, isFalse);

        for (final icon in [pins.storePin, pins.homePin, pins.riderPin]) {
          expect(icon.pixelRatio, 2.0);
          expect(icon.bytes.length, greaterThan(64));
          expect(icon.bytes.sublist(0, 8), equals(_kPngSignature));
        }

        final storeImage = await _decodePng(pins.storePin.bytes);
        final homeImage = await _decodePng(pins.homePin.bytes);
        final riderImage = await _decodePng(pins.riderPin.bytes);
        try {
          expect(storeImage.width, greaterThan(0));
          expect(storeImage.height, greaterThan(0));
          expect(homeImage.width, greaterThan(0));
          expect(homeImage.height, greaterThan(0));
          // Rider badge is symmetrically centered in a 54x54 logical canvas at 2x DPR.
          expect(riderImage.width, 108);
          expect(riderImage.height, 108);
        } finally {
          storeImage.dispose();
          homeImage.dispose();
          riderImage.dispose();
        }

        // Store and home pins differ in label and color.
        expect(listEquals(pins.storePin.bytes, pins.homePin.bytes), isFalse);
        expect(listEquals(pins.storePin.bytes, pins.riderPin.bytes), isFalse);
      },
    );

    test(
      'caches resolved pins, supports synchronous peek, and deduplicates in-flight loads',
      () async {
        final firstFuture = MapPinRenderer.load(pixelRatio: 2.0, isDark: false);
        final secondFuture = MapPinRenderer.load(
          pixelRatio: 2.1,
          isDark: false,
        );

        // Quantized to the same 2.0x bucket while in flight.
        expect(identical(firstFuture, secondFuture), isTrue);

        final pins = await firstFuture;
        final samePins = await secondFuture;
        expect(identical(pins, samePins), isTrue);

        final peeked = MapPinRenderer.peek(pixelRatio: 2.05, isDark: false);
        expect(identical(peeked, pins), isTrue);

        final cachedAgain = await MapPinRenderer.load(
          pixelRatio: 2.0,
          isDark: false,
        );
        expect(identical(cachedAgain, pins), isTrue);
      },
    );

    test(
      'isolates cache entries by quantized DPR and theme brightness',
      () async {
        final light1x = await MapPinRenderer.load(
          pixelRatio: 1.0,
          isDark: false,
        );
        final light3x = await MapPinRenderer.load(
          pixelRatio: 3.0,
          isDark: false,
        );
        final dark1x = await MapPinRenderer.load(pixelRatio: 1.0, isDark: true);

        expect(identical(light1x, light3x), isFalse);
        expect(identical(light1x, dark1x), isFalse);
        expect(light1x.pixelRatio, 1.0);
        expect(light3x.pixelRatio, 3.0);
        expect(dark1x.isDark, isTrue);

        final rider1x = await _decodePng(light1x.riderPin.bytes);
        final rider3x = await _decodePng(light3x.riderPin.bytes);
        try {
          expect(rider3x.width, rider1x.width * 3);
          expect(rider3x.height, rider1x.height * 3);
        } finally {
          rider1x.dispose();
          rider3x.dispose();
        }

        // Dark variant produces distinct rendered bytes from light variant.
        expect(
          listEquals(light1x.storePin.bytes, dark1x.storePin.bytes),
          isFalse,
        );
        expect(
          listEquals(light1x.homePin.bytes, dark1x.homePin.bytes),
          isFalse,
        );
        expect(
          listEquals(light1x.riderPin.bytes, dark1x.riderPin.bytes),
          isFalse,
        );

        // Quantizer clamps out-of-range and non-finite inputs cleanly.
        expect(MapPinRenderer.quantizePixelRatio(0.5), 1.0);
        expect(MapPinRenderer.quantizePixelRatio(6.0), 4.0);
        expect(MapPinRenderer.quantizePixelRatio(double.nan), 1.0);
      },
    );

    test('GeoService defaults to the 2D OpenFreeMap bright style', () {
      expect(GeoService.style, 'https://tiles.openfreemap.org/styles/bright');
    });

    test('rider map uses separate style and distinct pickup markers', () async {
      final customer = await MapPinRenderer.load(pixelRatio: 1, isDark: false);
      final rider = await MapPinRenderer.load(
        pixelRatio: 1,
        isDark: false,
        destinationLabel: MapPinRenderer.riderDestinationLabel,
      );
      expect(
        GeoService.riderStyle,
        'https://tiles.openfreemap.org/styles/positron',
      );
      expect(
        listEquals(customer.storePin.bytes, rider.storePin.bytes),
        isFalse,
      );
      expect(identical(customer, rider), isFalse);
    });
  });
}
