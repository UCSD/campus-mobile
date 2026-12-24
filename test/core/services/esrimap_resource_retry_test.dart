import 'dart:async';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_resource_retry.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fallback is replaced after recovery without any map-type action', () {
    fakeAsync((clock) {
      var requests = 0;
      var renderedDefault = false;
      final visibleLayers = ['fallback'];
      final retry = EsriMapResourceRetry(
        isActive: () => true,
        load: () async {
          requests++;
          if (requests < 3) return false;
          visibleLayers.add('default');
          renderedDefault = true;
          return true;
        },
      );
      retry.retryNow();
      clock.flushMicrotasks();
      expect(visibleLayers, ['fallback']);
      clock.elapse(const Duration(seconds: 5));
      clock.flushMicrotasks();
      expect(requests, 2);
      expect(renderedDefault, isFalse);
      clock.elapse(const Duration(seconds: 10));
      clock.flushMicrotasks();
      expect(renderedDefault, isTrue);
      expect(visibleLayers, ['fallback', 'default']);
      clock.elapse(const Duration(minutes: 5));
      expect(requests, 3);
      expect(clock.pendingTimers, isEmpty);
      retry.dispose();
    });
  });

  test('repeated failures back off and continue at a bounded interval', () {
    fakeAsync((clock) {
      final requestTimes = <int>[];
      final retry = EsriMapResourceRetry(
        isActive: () => true,
        load: () async {
          requestTimes.add(clock.elapsed.inSeconds);
          throw StateError('Service unavailable');
        },
      );
      retry.retryNow();
      clock.flushMicrotasks();
      for (final delay in [5, 10, 20, 30, 30]) {
        clock.elapse(Duration(seconds: delay));
        clock.flushMicrotasks();
      }
      expect(requestTimes, [0, 5, 15, 35, 65, 95]);
      retry.dispose();
      expect(clock.pendingTimers, isEmpty);
    });
  });

  test('requests never overlap, including immediate retries and long loads', () {
    fakeAsync((clock) {
      var requests = 0;
      final response = Completer<bool>();
      final retry = EsriMapResourceRetry(
        isActive: () => true,
        load: () {
          requests++;
          return response.future;
        },
      );
      retry.retryNow();
      retry.retryNow();
      clock.elapse(const Duration(minutes: 5));
      expect(requests, 1);
      response.complete(true);
      clock.flushMicrotasks();
      expect(clock.pendingTimers, isEmpty);
      retry.dispose();
    });
  });

  test('pausing cancels queued work and resuming retries immediately', () {
    fakeAsync((clock) {
      var active = true;
      var requests = 0;
      final retry = EsriMapResourceRetry(isActive: () => active, load: () async => ++requests > 1);
      retry.retryNow();
      clock.flushMicrotasks();
      active = false;
      retry.pause();
      clock.elapse(const Duration(minutes: 5));
      expect(requests, 1);
      active = true;
      retry.retryNow();
      clock.flushMicrotasks();
      expect(requests, 2);
      expect(clock.pendingTimers, isEmpty);
      retry.dispose();
    });
  });

  test('an in-flight failure cannot restart paused or disposed work', () {
    fakeAsync((clock) {
      for (final dispose in [false, true]) {
        var requests = 0;
        final response = Completer<bool>();
        final retry = EsriMapResourceRetry(
          isActive: () => true,
          load: () {
            requests++;
            return response.future;
          },
        );
        retry.retryNow();
        if (dispose) {
          retry.dispose();
        } else {
          retry.pause();
        }
        response.complete(false);
        clock.flushMicrotasks();
        clock.elapse(const Duration(minutes: 5));
        expect(requests, 1);
        expect(clock.pendingTimers, isEmpty);
        retry.dispose();
      }
    });
  });

  test('resume during a load still retries its failure without overlapping', () {
    fakeAsync((clock) {
      var requests = 0;
      final response = Completer<bool>();
      final retry = EsriMapResourceRetry(
        isActive: () => true,
        load: () => ++requests == 1 ? response.future : Future.value(true),
      );
      retry.retryNow();
      retry.pause();
      retry.retryNow();
      expect(requests, 1);
      response.complete(false);
      clock.flushMicrotasks();
      clock.elapse(const Duration(seconds: 5));
      clock.flushMicrotasks();
      expect(requests, 2);
      expect(clock.pendingTimers, isEmpty);
      retry.dispose();
    });
  });

  test('an explicit retry replaces a scheduled retry and inactive work never starts', () {
    fakeAsync((clock) {
      var requests = 0;
      var active = false;
      final retry = EsriMapResourceRetry(isActive: () => active, load: () async => ++requests > 1);
      retry.retryNow();
      expect(requests, 0);
      active = true;
      retry.retryNow();
      clock.flushMicrotasks();
      clock.elapse(const Duration(seconds: 2));
      retry.retryNow();
      clock.flushMicrotasks();
      clock.elapse(const Duration(minutes: 1));
      expect(requests, 2);
      expect(clock.pendingTimers, isEmpty);
      retry.dispose();
    });
  });
}
