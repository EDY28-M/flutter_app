import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application/services/geo_service.dart';

void main() {
  test('reads persisted coordinates and the tracking response format', () {
    final address = GeoService.point({
      'latitude': '-9.295',
      'longitude': '-75.998',
    });
    final tracking = GeoService.point({'lat': -9.295, 'lng': -75.998});
    expect(address?.lat, -9.295);
    expect(address?.lon, -75.998);
    expect(tracking?.lat, address?.lat);
    expect(tracking?.lon, address?.lon);
  });

  test('does not invent coordinates when input is missing or invalid', () {
    expect(GeoService.point(null), isNull);
    expect(GeoService.point({'latitude': null, 'longitude': 0}), isNull);
    expect(GeoService.point({'lat': 91, 'lng': 0}), isNull);
    expect(GeoService.point({'lat': 0, 'lng': 'NaN'}), isNull);
  });
}
