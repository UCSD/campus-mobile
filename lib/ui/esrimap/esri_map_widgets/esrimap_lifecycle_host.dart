import 'package:flutter/widgets.dart';

/// Releases the native screen while hidden; its owner retains user session data.
class EsriMapLifecycleHost extends StatefulWidget {
  const EsriMapLifecycleHost({super.key, required this.isActiveTab, required this.builder, this.restartToken = 0});

  final bool isActiveTab;
  final WidgetBuilder builder;
  final int restartToken;

  @override
  State<EsriMapLifecycleHost> createState() => _EsriMapLifecycleHostState();
}

class _EsriMapLifecycleHostState extends State<EsriMapLifecycleHost> with WidgetsBindingObserver {
  AppLifecycleState? _lifecycle;
  bool _releaseForPressure = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || _lifecycle == state) return;
    setState(() => _lifecycle = state);
  }

  @override
  void didUpdateWidget(EsriMapLifecycleHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.restartToken == oldWidget.restartToken) return;
    _releaseForPressure = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _releaseForPressure = false);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    if (!mounted || _releaseForPressure || (widget.isActiveTab && _lifecycle == AppLifecycleState.resumed)) return;
    setState(() => _releaseForPressure = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _releaseForPressure = false);
    });
  }

  @override
  Widget build(BuildContext context) =>
      !_releaseForPressure && widget.isActiveTab && _lifecycle == AppLifecycleState.resumed
      ? widget.builder(context)
      : const SizedBox.expand();
}
