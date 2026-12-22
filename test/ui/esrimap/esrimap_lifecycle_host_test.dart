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

  testWidgets('pressure while frames are paused releases the old screen before resumed reconstruction', (tester) async {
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
    expect(session.disposals, 1);
    expect(session.creations, 1, reason: 'The old screen must be removed before a new one mounts.');
    await tester.pump();
    expect(session.creations, 2);
    expect(session.camera, 'user camera');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hidden tab releases its screen and returning recreates it with the same session', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final session = _Session();
    Widget app(bool active) => EsriMapLifecycleHost(isActiveTab: active, builder: (_) => _Map(session));
    await tester.pumpWidget(app(false));
    expect(session.creations, 0);
    await tester.pumpWidget(app(true));
    session.camera = 'user camera';
    expect(session.creations, 1);
    await tester.pumpWidget(app(false));
    expect(session.disposals, 1);
    await tester.pumpWidget(app(true));
    expect(session.creations, 2);
    expect(session.camera, 'user camera');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(session.disposals, 2);
  });

  testWidgets('only a resumed active tab creates a screen and repeated resume does not duplicate it', (tester) async {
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
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(session.disposals, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(session.creations, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
