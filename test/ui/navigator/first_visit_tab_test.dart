import 'package:campus_mobile_experimental/ui/navigator/first_visit_tab.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Probe {
  int creations = 0;
  int disposals = 0;
  State? state;
}

class _Child extends StatefulWidget {
  const _Child(this.probe);
  final _Probe probe;

  @override
  State<_Child> createState() => _ChildState();
}

class _ChildState extends State<_Child> {
  @override
  void initState() {
    super.initState();
    widget.probe.creations++;
    widget.probe.state = this;
  }

  @override
  void dispose() {
    widget.probe.disposals++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  testWidgets('Home creates no child and first map visit retains state on later tab switches', (tester) async {
    final probe = _Probe();
    Widget app(bool active) => Directionality(
      textDirection: TextDirection.ltr,
      child: IndexedStack(
        index: active ? 1 : 0,
        children: [
          const SizedBox.expand(),
          FirstVisitTab(isActive: active, builder: (_) => _Child(probe)),
        ],
      ),
    );
    await tester.pumpWidget(app(false));
    await tester.pump();
    expect(probe.creations, 0);
    await tester.pumpWidget(app(true));
    final original = probe.state;
    expect(probe.creations, 1);
    for (final active in [false, true, false, true]) {
      await tester.pumpWidget(app(active));
      expect(probe.state, same(original));
      expect(probe.creations, 1);
      expect(probe.disposals, 0);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    expect(probe.disposals, 1);
  });

  testWidgets('initial Map selection creates the child immediately for deep links', (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(FirstVisitTab(isActive: true, builder: (_) => _Child(probe)));
    expect(probe.creations, 1);
  });

  testWidgets('removing an unvisited tab never creates its child', (tester) async {
    final probe = _Probe();
    await tester.pumpWidget(FirstVisitTab(isActive: false, builder: (_) => _Child(probe)));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(probe.creations, 0);
    expect(probe.disposals, 0);
  });
}
