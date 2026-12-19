import 'package:campus_mobile_experimental/core/models/dining.dart';
import 'package:campus_mobile_experimental/core/providers/dining.dart';
import 'package:flutter_test/flutter_test.dart';

DiningModel model(String name, {double? distance, bool withCoordinates = true}) {
  final json = <String, dynamic>{
    "id": name,
    "name": name,
    "description": "",
    "location": "",
    "address": "",
    "tel": "",
    "paymentOptions": <String>[],
    "paymentFilterTypes": "",
    "regularHours": <String, dynamic>{},
  };
  if (withCoordinates) {
    json["coords"] = {"lat": "32.88", "lon": "-117.24"};
  }
  final diningModel = DiningModel.fromJson(json);
  diningModel.distance = distance;
  return diningModel;
}

void main() {
  group('DiningModel.fromJson coordinates', () {
    test('survives a location with no coords key', () {
      final diningModel = DiningModel.fromJson({
        "id": "1",
        "name": "Fairbanks Coffee",
        "regularHours": <String, dynamic>{},
      });

      expect(diningModel.coordinates, isNull);
    });

    test('survives empty coordinate strings instead of throwing', () {
      final diningModel = DiningModel.fromJson({
        "id": "2",
        "name": "Empty Coords",
        "regularHours": <String, dynamic>{},
        "coords": {"lat": "", "lon": ""},
      });

      expect(diningModel.coordinates?.isUsable, isFalse);
    });
  });

  group('compareDiningByDistance', () {
    test('orders by ascending distance', () {
      final near = model("Near", distance: 0.2);
      final far = model("Far", distance: 3.4);
      final middle = model("Middle", distance: 1.1);

      final sorted = [far, near, middle]..sort(compareDiningByDistance);

      expect(sorted.map((m) => m.name), ["Near", "Middle", "Far"]);
    });

    test('sorts locations without a distance last', () {
      final unknownA = model("Audrey's Cafe", withCoordinates: false);
      final known = model("Known", distance: 5.0);
      final unknownB = model("Cecil's at Faculty Club", withCoordinates: false);

      final sorted = [unknownA, known, unknownB]..sort(compareDiningByDistance);

      expect(sorted.first.name, "Known");
      expect(sorted.skip(1).map((m) => m.name), ["Audrey's Cafe", "Cecil's at Faculty Club"]);
    });

    test('is transitive for a mixed list and gives a repeatable order', () {
      final entries = [
        model("e", distance: null, withCoordinates: false),
        model("b", distance: 1.0),
        model("d", distance: null, withCoordinates: false),
        model("a", distance: 0.5),
        model("c", distance: 2.0),
      ];

      final firstPass = List<DiningModel>.from(entries)..sort(compareDiningByDistance);
      final secondPass = List<DiningModel>.from(entries.reversed)..sort(compareDiningByDistance);

      expect(firstPass.map((m) => m.name), ["a", "b", "c", "d", "e"]);
      expect(secondPass.map((m) => m.name), firstPass.map((m) => m.name));
    });

    test('breaks distance ties by name so ordering is stable', () {
      final first = model("Zeta", distance: 1.0);
      final second = model("Alpha", distance: 1.0);

      final sorted = [first, second]..sort(compareDiningByDistance);

      expect(sorted.map((m) => m.name), ["Alpha", "Zeta"]);
    });
  });
}
