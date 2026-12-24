import 'package:flutter/widgets.dart';

/// Creates the map on its first visible visit and retains it for the app session.
/// The ArcGIS platform view handles pausing and resuming its native surface.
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
  bool _hasMountedScreen = false;
  bool _restartPending = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    _mountIfReady();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || _lifecycle == state) return;
    setState(() {
      _lifecycle = state;
      _mountIfReady();
    });
  }

  @override
  void didUpdateWidget(EsriMapLifecycleHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _mountIfReady();
    if (widget.restartToken == oldWidget.restartToken) return;
    _restartPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _restartPending = false);
    });
  }

  void _mountIfReady() {
    if (widget.isActiveTab && _lifecycle == AppLifecycleState.resumed) _hasMountedScreen = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _hasMountedScreen && !_restartPending ? widget.builder(context) : const SizedBox.expand();
}
