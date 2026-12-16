import 'dart:async';

import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_provider.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/speed_test.dart';
import 'package:campus_mobile_experimental/ui/common/action_button.dart';
import 'package:campus_mobile_experimental/ui/common/action_link.dart';
import 'package:campus_mobile_experimental/ui/common/alert_dialog_widget.dart';
import 'package:campus_mobile_experimental/ui/common/card_container.dart';
import 'package:flutter/material.dart';
import 'package:liquid_progress_indicator_v2/liquid_progress_indicator.dart';
import 'package:provider/provider.dart';

class WiFiCard extends StatelessWidget {
  const WiFiCard({super.key});

  static const String cardId = 'speed_test';

  @override
  Widget build(BuildContext context) => Consumer<SpeedTestProvider>(
    builder: (context, speedTestProvider, _) => CardContainer(
      cardId: cardId,
      active: context.select<CardsDataProvider, bool>((provider) => provider.cardStates[cardId] ?? false),
      hide: () => Provider.of<CardsDataProvider>(context, listen: false).toggleCard(cardId),
      reload: () => speedTestProvider.init(),
      isLoading: speedTestProvider.isLoading,
      titleText: CardTitleConstants.TITLE_MAP[cardId]!,
      errorText: null,
      child: () => Padding(
        padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
        child: _buildStateWidget(context, speedTestProvider),
      ),
    ),
  );

  Widget _buildStateWidget(BuildContext context, SpeedTestProvider provider) {
    final state = provider.state;
    if (state is SpeedTestRunning) return _speedTestState(context, state);
    if (state is SpeedTestSuccess) {
      return _finishedState(
        context,
        provider,
        download: _formatSpeed(state.downloadMbps),
        upload: _formatSpeed(state.uploadMbps),
      );
    }
    if (state is SpeedTestTimeout) {
      return _finishedState(
        context,
        provider,
        download: state.downloadCompleted ? _formatSpeed(state.downloadMbps) : 'N/A (Timed Out)',
        upload: 'N/A (Timed Out)',
      );
    }
    if (state is SpeedTestUnavailable) return _unavailableState(context, provider);
    if (state is SpeedTestSimulated) return _simulatedState(context);
    if (state is SpeedTestFailure) return _errorState(context, provider);
    return _initialState(context, provider);
  }

  Widget _initialState(BuildContext context, SpeedTestProvider provider) => Column(
    mainAxisAlignment: MainAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.wifi_sharp,
            color: Theme.of(context).brightness == Brightness.light ? lightPrimaryColor : darkPrimaryColor2,
            size: 38,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Help identify campus WiFi issues.',
                style: TextStyle(
                  fontSize: 22,
                  color: Theme.of(context).brightness == Brightness.light
                      ? descriptiveTextColorLight
                      : descriptiveTextColorDark,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 50),
      _actionRow(context, provider, canReport: false),
    ],
  );

  Widget _speedTestState(BuildContext context, SpeedTestRunning state) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final phaseLabel = state.phase == SpeedTestPhase.upload ? 'Testing upload...' : 'Testing download...';
    final progress = _safeProgress(state.overallProgress);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(phaseLabel, style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 26)),
              ),
              const SizedBox(width: 8),
              Icon(Icons.wifi, size: 28, color: Theme.of(context).colorScheme.secondary),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: LiquidLinearProgressIndicator(
            backgroundColor: Colors.white,
            borderColor: Colors.black,
            borderWidth: 0.5,
            borderRadius: 4,
            center: Text(_formatProgress(progress), style: const TextStyle(color: Colors.grey)),
            direction: Axis.horizontal,
            value: progress,
            valueColor: AlwaysStoppedAnimation(isDark ? Theme.of(context).colorScheme.secondary : lightPrimaryColor),
          ),
        ),
      ],
    );
  }

  Widget _finishedState(
    BuildContext context,
    SpeedTestProvider provider, {
    required String download,
    required String upload,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _speedRow(context, 'Download speed:', download),
      const SizedBox(height: 20),
      _speedRow(context, 'Upload speed:', upload),
      const SizedBox(height: 20),
      _actionRow(context, provider, canReport: true),
    ],
  );

  Widget _actionRow(BuildContext context, SpeedTestProvider provider, {required bool canReport}) => Wrap(
    spacing: 10,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      ActionButton(
        buttonText: 'TEST SPEED',
        onPressed: () {
          _logAction('test_speed');
          unawaited(provider.startSpeedTest());
        },
      ),
      ActionLink(
        buttonText: 'REPORT ISSUE',
        onPressed: () {
          _logAction('report_issue');
          if (!canReport) {
            _showReportDialog(context, success: false);
            return;
          }
          unawaited(_reportIssue(context, provider));
        },
      ),
    ],
  );

  Future<void> _reportIssue(BuildContext context, SpeedTestProvider provider) async {
    final sent = await provider.reportIssue();
    if (!context.mounted) return;
    _showReportDialog(context, success: sent);
  }

  Widget _speedRow(BuildContext context, String label, String value) {
    final labelStyle = TextStyle(
      fontSize: 26,
      color: Theme.of(context).brightness == Brightness.light ? descriptiveTextColorLight : descriptiveTextColorDark,
      fontWeight: FontWeight.w400,
    );
    final valueStyle = TextStyle(
      fontSize: 24.0,
      fontWeight: FontWeight.w700,
      color: Theme.of(context).brightness == Brightness.light ? lightPrimaryColor : darkPrimaryColor2,
    );

    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(1);
          final shouldStack = constraints.maxWidth < 300 || textScale > 1.3;
          if (shouldStack) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: labelStyle),
                const SizedBox(height: 4),
                Text(value, style: valueStyle),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: Text(label, style: labelStyle)),
              Expanded(flex: 4, child: Text(value, style: valueStyle)),
            ],
          );
        },
      ),
    );
  }

  Widget _unavailableState(BuildContext context, SpeedTestProvider provider) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
        child: Text(
          'Connect to a UCSD Network',
          style: TextStyle(fontSize: 25, color: Theme.of(context).textTheme.bodyMedium?.color),
          textAlign: TextAlign.center,
        ),
      ),
      const SizedBox(height: 50),
      ActionButton(
        buttonText: 'TRY AGAIN',
        onPressed: () {
          _logAction('try_again');
          unawaited(provider.init());
        },
      ),
    ],
  );

  Widget _simulatedState(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
        child: Text(
          'Sorry',
          style: TextStyle(fontSize: 25, color: Theme.of(context).textTheme.bodyMedium?.color),
          textAlign: TextAlign.center,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
        child: Text(
          'This feature is only available on physical devices.',
          style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodyMedium?.color),
          textAlign: TextAlign.center,
        ),
      ),
    ],
  );

  Widget _errorState(BuildContext context, SpeedTestProvider provider) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
        child: Text(
          'Unable to complete the speed test.',
          style: TextStyle(fontSize: 25, color: Theme.of(context).textTheme.bodyMedium?.color),
          textAlign: TextAlign.center,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
        child: Text(
          'Check your connection and try again.',
          style: TextStyle(fontSize: 13, color: Theme.of(context).textTheme.bodyMedium?.color),
          textAlign: TextAlign.center,
        ),
      ),
      const SizedBox(height: 40),
      ActionButton(
        buttonText: 'TRY AGAIN',
        onPressed: () {
          _logAction('try_again');
          unawaited(provider.init());
        },
      ),
    ],
  );

  void _showReportDialog(BuildContext context, {required bool success}) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialogWidget(
        type: success ? MessageTypeConstants.SUCCESS : MessageTypeConstants.ERROR,
        icon: success ? Icons.check_circle_outline_sharp : Icons.block_flipped,
        title: success ? WifiConstants.WIFI_ISSUE_SUCCESS_TITLE : WifiConstants.WIFI_ISSUE_FAILED_TITLE,
        description: success ? WifiConstants.WIFI_ISSUE_SUCCESS_DESC : WifiConstants.WIFI_ISSUE_FAILED_DESC,
        onClose: () => Navigator.of(context).pop(),
      ),
    );
  }

  void _logAction(String action) {
    try {
      analytics
          .logEvent(name: '${cardId}_card_action', parameters: {'action': action})
          .then<void>((_) {}, onError: (Object _) {});
    } catch (_) {
      // Analytics must never block the speed test controls.
    }
  }

  String _formatProgress(double progress) => '${(progress * 100).toStringAsFixed(1)} %';

  String _formatSpeed(double speed) {
    if (!speed.isFinite || speed < 0) return 'N/A';
    return '${speed.toStringAsPrecision(3)} Mbps';
  }

  double _safeProgress(double progress) {
    if (!progress.isFinite) return 0.0;
    return progress.clamp(0.0, 1.0);
  }
}
