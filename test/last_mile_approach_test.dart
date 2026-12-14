import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre/maplibre.dart' show Geographic;

import 'package:flutter_application/widgets/live_order_map.dart';

void main() {
  group('LastMileApproach.build', () {
    test('returns null when street endpoint is already within 3 meters', () {
      const street = Geographic(lon: -76.00000, lat: -9.29500);
      const house = Geographic(lon: -76.00001, lat: -9.29501);
      expect(
        LastMileApproach.build(streetEnd: street, target: house),
        isNull,
      );
    });

    test('builds dashed connector from street endpoint to target pin', () {
      const street = Geographic(lon: -76.00000, lat: -9.29500);
      const house = Geographic(lon: -76.00000, lat: -9.29470);

      final approach = LastMileApproach.build(
        streetEnd: street,
        target: house,
      );
      expect(approach, isNotNull);
      expect(approach!.streetEnd, street);
      expect(approach.target, house);
      expect(approach.shaft, [street, house]);
    });
  });
}
