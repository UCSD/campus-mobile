import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:flutter/material.dart';

/// Offers explicit recovery after the native map screen has been released.
class EsriMapFallback extends StatelessWidget {
  const EsriMapFallback({super.key, required this.onRetry, required this.isRetryPending});

  final VoidCallback onRetry;
  final bool isRetryPending;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: const Text('The Campus Map could not load.\nPlease try again.', textAlign: TextAlign.center),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: actionButtonBackgroundColor,
                  foregroundColor: lightPrimaryColor,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: actionButtonHorizontalPadding),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  textStyle: const TextStyle(fontFamily: 'Brix Sans', fontSize: 18, fontWeight: FontWeight.w700),
                ),
                onPressed: isRetryPending ? null : onRetry,
                child: const Text('Reload map'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
