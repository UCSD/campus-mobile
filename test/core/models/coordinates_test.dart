import 'package:campus_mobile_experimental/core/models/location.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shapes observed in the live QA dining payload (108 locations, 2026-12-01):
/// most send numeric strings, five omit `coords`, one sends nulls, and one
/// sends the 0.0/0.0 sentinel.
void main() {
  group('Coordinates.fromJson', () {
    test('parses the numeric strings the dining API actually sends', () {
      final coordinates = Coordinates.fromJson({"lat": "32.8747967762504", "lon": "-117.24203345207953"});

      expect(coordinates.lat, closeTo(32.8747967762504, 1e-9));
      expect(coordinates.lon, closeTo(-117.24203345207953, 1e-9));
      expect(coordinates.isUsable, isTrue);
    });

    test('accepts JSON numbers without throwing', () {
      final coordinates = Coordinates.fromJson({"lat": 32.88, "lon": -117.24});

      expect(coordinates.lat, 32.88);
      expect(coordinates.lon, -117.24);
    });

    test('treats null lat/lon as unknown instead of throwing', () {
      final coordinates = Coordinates.fromJson({"lat": null, "lon": null});

      expect(coordinates.lat, isNull);
      expect(coordinates.lon, isNull);
      expect(coordinates.isUsable, isFalse);
    });

    test('treats empty and whitespace-only strings as unknown', () {
      expect(Coordinates.fromJson({"lat": "", "lon": ""}).lat, isNull);
      expect(Coordinates.fromJson({"lat": "   ", "lon": "\t"}).lon, isNull);
    });

    test('treats non-numeric strings as unknown', () {
      final coordinates = Coordinates.fromJson({"lat": "n/a", "lon": "-117.24"});

      expect(coordinates.lat, isNull);
      expect(coordinates.lon, closeTo(-117.24, 1e-9));
      expect(coordinates.isUsable, isFalse);
    });

    test('ignores unexpected value types', () {
      final coordinates = Coordinates.fromJson({
        "lat": true,
        "lon": [1, 2],
      });

      expect(coordinates.lat, isNull);
      expect(coordinates.lon, isNull);
    });

    test('trims padding around a valid value', () {
      expect(Coordinates.fromJson({"lat": " 32.88 ", "lon": " -117.24 "}).lat, 32.88);
    });
  });

  group('Coordinates.isUsable', () {
    test('accepts a normal campus coordinate', () {
      expect(Coordinates(lat: 32.88, lon: -117.24).isUsable, isTrue);
    });

    test('rejects non-finite values on either axis', () {
      for (final value in [double.nan, double.infinity, double.negativeInfinity]) {
        expect(Coordinates(lat: value, lon: -117.24).isUsable, isFalse);
        expect(Coordinates(lat: 32.88, lon: value).isUsable, isFalse);
      }
    });

    test('rejects numeric strings that parse to non-finite values', () {
      for (final value in ['NaN', 'Infinity', '-Infinity', '1e309', '-1e309']) {
        expect(Coordinates.fromJson({'lat': value, 'lon': '-117.24'}).isUsable, isFalse);
        expect(Coordinates.fromJson({'lat': '32.88', 'lon': value}).isUsable, isFalse);
      }
    });

    test('rejects values outside geographic bounds', () {
      for (final latitude in [-90.01, 90.01]) {
        expect(Coordinates(lat: latitude, lon: -117.24).isUsable, isFalse);
      }
      for (final longitude in [-180.01, 180.01]) {
        expect(Coordinates(lat: 32.88, lon: longitude).isUsable, isFalse);
      }
    });

    test('accepts the geographic boundaries', () {
      for (final latitude in [-90.0, 90.0]) {
        for (final longitude in [-180.0, 180.0]) {
          expect(Coordinates(lat: latitude, lon: longitude).isUsable, isTrue);
        }
      }
    });

    test('rejects the 0.0/0.0 sentinel the dining API uses for un-geocoded entries', () {
      expect(Coordinates(lat: 0, lon: 0).isUsable, isFalse);
    });

    test('rejects a half-known pair', () {
      expect(Coordinates(lat: 32.88, lon: null).isUsable, isFalse);
      expect(Coordinates(lat: null, lon: -117.24).isUsable, isFalse);
      expect(Coordinates().isUsable, isFalse);
    });

    test('keeps a zero on one axis when the other is real', () {
      // Only the exact (0, 0) pair is a sentinel.
      expect(Coordinates(lat: 0, lon: -117.24).isUsable, isTrue);
    });
  });
}
