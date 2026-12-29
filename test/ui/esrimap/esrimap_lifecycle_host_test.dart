import 'package:campus_mobile_experimental/ui/esrimap/esri_map_widgets/esrimap_lifecycle_host.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Session {
  int creations = 0;
  int disposals = 0;
  String camera = 'campus';
}

class _Map extends StatefulWidget {
  const _Map(this.session);
  final _Session session;

  @override
  State<_Map> createState() => _MapState();
}

class _MapState extends State<_Map> {
  @override
  void initState() {
    super.initState();
    widget.session.creations++;
  }

  @override
  void dispose() {
    widget.session.disposals++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  testWidgets('restart removes the old screen for a frame and never repeats automatically', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final session = _Session()..camera = 'user camera';
    Widget app(int token) =>
        EsriMapLifecycleHost(isActiveTab: true, restartToken: token, builder: (_) => _Map(session));
    await tester.pumpWidget(app(0));
    expect(session.creations, 1);
    await tester.pumpWidget(app(1));
    expect(session.disposals, 1);
    expect(session.creations, 1);
    await tester.pump();
    expect(session.creations, 2);
    expect(session.camera, 'user camera');
    await tester.pumpWidget(app(1));
    await tester.pump(const Duration(seconds: 30));
    expect(session.creations, 2);
    expect(session.disposals, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('memory pressure retains the map while active and while frames are paused', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final session = _Session()..camera = 'user camera';
    await tester.pumpWidget(EsriMapLifecycleHost(isActiveTab: true, builder: (_) => _Map(session)));
    tester.binding.handleMemoryPressure();
    await tester.pump();
    expect(session.disposals, 0, reason: 'An active map only evicts optional resources.');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleMemoryPressure();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(session.disposals, 0);
    expect(session.creations, 1, reason: 'Memory pressure must not destroy the map session.');
    await tester.pump();
    expect(session.creations, 1);
    expect(session.camera, 'user camera');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('first visit mounts once and tab switches retain the same screen', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final session = _Session();
    Widget app(bool active) => EsriMapLifecycleHost(isActiveTab: active, builder: (_) => _Map(session));
    await tester.pumpWidget(app(false));
    expect(session.creations, 0);
    await tester.pumpWidget(app(true));
    session.camera = 'user camera';
    expect(session.creations, 1);
    await tester.pumpWidget(app(false));
    expect(session.disposals, 0);
    await tester.pumpWidget(app(true));
    expect(session.creations, 1);
    expect(session.camera, 'user camera');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(session.disposals, 1);
  });

  testWidgets('notification shade and background transitions retain the mounted screen', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final session = _Session();
    await tester.pumpWidget(EsriMapLifecycleHost(isActiveTab: true, builder: (_) => _Map(session)));
    expect(session.creations, 0);
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.detached]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
      expect(session.creations, 0);
    }
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(session.creations, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(session.creations, 1);
    for (var cycle = 0; cycle < 5; cycle++) {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
        expect(session.disposals, 0, reason: 'The native map must survive $state.');
        expect(session.creations, 1);
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    expect(session.disposals, 1);
  });
}
