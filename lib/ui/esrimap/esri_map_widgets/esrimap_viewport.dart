import 'package:flutter/material.dart';

/// Reserves the map's layout bounds and hosts its startup feedback.
class EsriMapViewport extends StatefulWidget {
  const EsriMapViewport({
    super.key,
    required this.mapBuilder,
    required this.isLoading,
    required this.errorMessage,
    required this.onRetry,
    required this.isRetryPending,
    required this.isActiveTab,
  });

  final WidgetBuilder mapBuilder;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onRetry;
  final bool isRetryPending;
  final bool isActiveTab;

  @override
  State<EsriMapViewport> createState() => _EsriMapViewportState();
}

class _EsriMapViewportState extends State<EsriMapViewport> {
  bool _mountMap = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _mountMap = true);
    });
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [Positioned.fill(child: _mountMap ? widget.mapBuilder(context) : const SizedBox.expand())],
  );
}
