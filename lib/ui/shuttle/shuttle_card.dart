import 'dart:math' as math;

import 'package:dots_indicator/dots_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_provider.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_arrival.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
// import 'package:campus_mobile_experimental/ui/common/action_button.dart';
import 'package:campus_mobile_experimental/ui/common/action_link.dart';
import 'package:campus_mobile_experimental/ui/common/card_container.dart';
import 'package:campus_mobile_experimental/ui/shuttle/shuttle_display.dart';

// import 'package:url_launcher/url_launcher.dart';

const String cardId = 'shuttle';

class ShuttleCard extends StatefulWidget {
  @override
  _ShuttleCardState createState() => _ShuttleCardState();
}

class _ShuttleCardState extends State<ShuttleCard> {
  /// STATES
  List<ArrivingShuttle>? arrivals;

  /// PROVIDERS
  ShuttleDataProvider _shuttleCardDataProvider = ShuttleDataProvider();

  late final PageController _controller = PageController(onAttach: (_) => _controller.jumpToPage(_currentPage));
  int _currentPage = 0;
  final Map<int, double> _pageHeights = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shuttleCardDataProvider = Provider.of<ShuttleDataProvider>(context);
    final page = _effectivePage(_shuttleCardDataProvider.stopsToRender.length);
    if (page != _currentPage) {
      _currentPage = page;
      if (_controller.hasClients) _controller.jumpToPage(page);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _resetPage() {
    setState(() => _currentPage = 0);
    if (_controller.hasClients) _controller.jumpToPage(0);
  }

  Widget build(BuildContext context) {
    // final shuttleCardConfig = context.select((CardsDataProvider p) => p.availableCards[cardId]);
    // final externalLinkURL = shuttleCardConfig?.externalLinkURL.trim() ?? '';
    // final externalLinkText = shuttleCardConfig?.externalLinkText ?? '';
    final actionButtonChildren = <Widget>[
      // if (externalLinkURL.isNotEmpty) ...[
      //   ActionButton(
      //     buttonText: externalLinkText,
      //     trailingIcon: Icons.open_in_new,
      //     onPressed: () {
      //       analytics.logEvent(name: '${cardId}_card_action', parameters: {'action': 'view_live_transit_map'});
      //       try {
      //         launchUrl(Uri.parse(externalLinkURL), mode: LaunchMode.inAppBrowserView);
      //       } catch (e) {
      //         // an error occurred, do nothing
      //       }
      //     },
      //   ),
      //   const SizedBox(height: 16),
      // ],
      ActionLink(
        buttonText: 'MANAGE SHUTTLE STOPS',
        onPressed: () {
          analytics.logEvent(name: '${cardId}_card_action', parameters: {'action': 'manage_stops'});
          _resetPage();
          Navigator.pushNamed(context, RoutePaths.MANAGE_SHUTTLE_VIEW);
        },
      ),
    ];

    return CardContainer(
      cardId: cardId,
      active: context.select((CardsDataProvider p) => p.cardStates[cardId] ?? false),
      hide: () => Provider.of<CardsDataProvider>(context, listen: false).toggleCard(cardId),
      reload: () {
        _resetPage();
        Provider.of<ShuttleDataProvider>(context, listen: false).fetchStops(true, force: true);
      },
      isLoading: _shuttleCardDataProvider.isLoading,
      titleText: CardTitleConstants.TITLE_MAP[cardId]!,
      errorText: _shuttleCardDataProvider.error,
      child: () => buildShuttleCard(_shuttleCardDataProvider.stopsToRender, _shuttleCardDataProvider.arrivalsToRender),
      actionButtons: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: actionButtonChildren,
          ),
        ),
      ],
    );
  }

  int _effectivePage(int pageCount) {
    if (pageCount <= 1) return 0;
    return _currentPage.clamp(0, pageCount - 1);
  }

  Widget buildShuttleCard(List<ShuttleStopModel> stopsToRender, Map<int, List<ArrivingShuttle>> arrivalsToRender) {
    try {
      final stopIds = stopsToRender.map((stop) => stop.id).toSet();
      _pageHeights.removeWhere((id, _) => !stopIds.contains(id));
      if (stopsToRender.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [Text('Add a stop to view real-time bus arrivals.', textAlign: TextAlign.center)],
          ),
        );
      }

      final int currentPage = _effectivePage(stopsToRender.length);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final page = _controller.hasClients && _controller.position.hasContentDimensions
                  ? _controller.page ?? currentPage.toDouble()
                  : currentPage.toDouble();
              final firstPage = page.floor().clamp(0, stopsToRender.length - 1);
              final lastPage = page.ceil().clamp(0, stopsToRender.length - 1);
              // Both visible pages must fit until the swipe settles on one page.
              final height = math.max(
                _pageHeights[stopsToRender[firstPage].id] ?? cardContentMinHeight,
                _pageHeights[stopsToRender[lastPage].id] ?? cardContentMinHeight,
              );
              return AnimatedContainer(
                duration: firstPage == lastPage ? const Duration(milliseconds: 200) : Duration.zero,
                curve: Curves.easeOutCubic,
                height: height,
                child: child,
              );
            },
            child: PageView.builder(
              controller: _controller,
              itemCount: stopsToRender.length,
              onPageChanged: (index) => setState(() => _currentPage = index),
              itemBuilder: (context, index) {
                final stop = stopsToRender[index];
                return OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: _ShuttlePageSize(
                    key: ValueKey(stop.id),
                    onChange: (size) {
                      if (!mounted || _pageHeights[stop.id] == size.height) return;
                      setState(() => _pageHeights[stop.id] = size.height);
                    },
                    child: ShuttleDisplay(stop: stop, arrivingShuttles: arrivalsToRender[stop.id]),
                  ),
                );
              },
            ),
          ),
          if (stopsToRender.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DotsIndicator(
                position: currentPage.toDouble(),
                dotsCount: stopsToRender.length,
                decorator: DotsDecorator(
                  color: dotsUnselectedColor,
                  activeColor: Theme.of(context).brightness == Brightness.dark
                      ? dotsSelectedColorDark
                      : dotsSelectedColorLight,
                  activeSize: const Size(22.0, 22.0),
                  size: const Size(10.0, 10.0),
                ),
              ),
            ),
        ],
      );
    } catch (e) {
      return Container(
        width: double.infinity,
        child: Center(child: Text('An error occurred, please try again. ${e.toString()}')),
      );
    }
  }
}

class _ShuttlePageSize extends SingleChildRenderObjectWidget {
  const _ShuttlePageSize({super.key, required this.onChange, required super.child});

  final ValueChanged<Size> onChange;

  @override
  _ShuttlePageSizeRenderObject createRenderObject(BuildContext context) => _ShuttlePageSizeRenderObject(onChange);

  @override
  void updateRenderObject(BuildContext context, _ShuttlePageSizeRenderObject renderObject) {
    renderObject.onChange = onChange;
  }
}

class _ShuttlePageSizeRenderObject extends RenderProxyBox {
  _ShuttlePageSizeRenderObject(this.onChange);

  ValueChanged<Size> onChange;
  Size? _previousSize;

  @override
  void performLayout() {
    super.performLayout();
    if (_previousSize == size) return;
    _previousSize = size;
    final measuredSize = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChange(measuredSize));
  }
}
