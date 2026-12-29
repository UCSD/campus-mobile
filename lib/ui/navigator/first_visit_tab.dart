import 'package:flutter/widgets.dart';

/// Defers a tab's state and native resources until its first selection.
class FirstVisitTab extends StatefulWidget {
  const FirstVisitTab({super.key, required this.isActive, required this.builder});

  final bool isActive;
  final WidgetBuilder builder;

  @override
  State<FirstVisitTab> createState() => _FirstVisitTabState();
}

class _FirstVisitTabState extends State<FirstVisitTab> {
  late bool _visited = widget.isActive;

  @override
  void didUpdateWidget(FirstVisitTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited = _visited || widget.isActive;
  }

  @override
  Widget build(BuildContext context) => _visited ? widget.builder(context) : const SizedBox.expand();
}
