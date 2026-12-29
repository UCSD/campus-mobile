import 'dart:async';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_location_cache_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('GPS bursts coalesce, writes never overlap, and disposal prevents queued writes', (tester) async {
    final writes = <(double, double)>[];
    final first = Completer<void>();
    final writer = EsriMapLocationCacheWriter(
      write: (lat, lng) async {
        writes.add((lat, lng));
        if (writes.length == 1) await first.future;
      },
    );
    writer.add(1, 2);
    for (var i = 0; i < 100; i++) {
      writer.add(i.toDouble(), 3);
    }
    await tester.pump(const Duration(seconds: 3));
    expect(writes, [(1.0, 2.0)]);
    first.complete();
    await tester.pump();
    expect(writes, [(1.0, 2.0), (99.0, 3.0)]);
    writer.add(4, 5);
    writer.dispose();
    await tester.pump(const Duration(seconds: 3));
    writer.add(6, 7);
    expect(writes, hasLength(2));
  });

  testWidgets('write failures are reported and later valid positions can still be saved', (tester) async {
    final errors = <Object>[];
    final writes = <(double, double)>[];
    final writer = EsriMapLocationCacheWriter(
      onError: errors.add,
      write: (lat, lng) async {
        writes.add((lat, lng));
        if (writes.length == 1) throw StateError('storage unavailable');
      },
    );
    writer.add(double.nan, 0);
    expect(writes, isEmpty);
    writer.add(1, 2);
    await tester.pump();
    writer.add(3, 4);
    await tester.pump(const Duration(seconds: 2));
    expect(errors, hasLength(1));
    expect(writes, [(1.0, 2.0), (3.0, 4.0)]);
    writer.dispose();
  });
}
