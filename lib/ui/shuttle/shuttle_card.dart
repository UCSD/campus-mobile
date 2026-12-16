import 'package:dots_indicator/dots_indicator.dart';
import 'package:flutter/material.dart';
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

  int _currentPage = 0;
  double _dragOffset = 0;

  static const double _swipeThreshold = 40;
  static const double _swipeVelocityThreshold = 250;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shuttleCardDataProvider = Provider.of<ShuttleDataProvider>(context);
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
          setState(() {
            _currentPage = 0;
            _dragOffset = 0;
          });
          Navigator.pushNamed(context, RoutePaths.MANAGE_SHUTTLE_VIEW);
        },
      ),
    ];

    return CardContainer(
      cardId: cardId,
      active: context.select((CardsDataProvider p) => p.cardStates[cardId] ?? false),
      hide: () => Provider.of<CardsDataProvider>(context, listen: false).toggleCard(cardId),
      reload: () {
        setState(() {
          _currentPage = 0;
          _dragOffset = 0;
        });
        Provider.of<ShuttleDataProvider>(context, listen: false).fetchStops(true);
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

  void _changePage(int targetPage, int pageCount) {
    final int nextPage = targetPage.clamp(0, pageCount - 1);
    if (nextPage == _effectivePage(pageCount)) return;
    setState(() {
      _currentPage = nextPage;
    });
  }

  void _handleHorizontalDragEnd(DragEndDetails details, int pageCount) {
    final double velocity = details.primaryVelocity ?? 0;
    final int currentPage = _effectivePage(pageCount);
    var targetPage = currentPage;
    // A fast release determines direction, even when the drag started the other way.
    if (velocity < -_swipeVelocityThreshold) {
      targetPage = currentPage + 1;
    } else if (velocity > _swipeVelocityThreshold) {
      targetPage = currentPage - 1;
    } else if (_dragOffset < -_swipeThreshold) {
      targetPage = currentPage + 1;
    } else if (_dragOffset > _swipeThreshold) {
      targetPage = currentPage - 1;
    }
    _dragOffset = 0;
    _changePage(targetPage, pageCount);
  }

  Widget buildShuttleCard(List<ShuttleStopModel> stopsToRender, Map<int, List<ArrivingShuttle>> arrivalsToRender) {
    try {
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
      if (_currentPage != currentPage) {
        _currentPage = currentPage;
      }
      final ShuttleStopModel currentStop = stopsToRender[currentPage];

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _dragOffset = 0,
            onHorizontalDragUpdate: (details) => _dragOffset += details.delta.dx,
            onHorizontalDragEnd: (details) => _handleHorizontalDragEnd(details, stopsToRender.length),
            onHorizontalDragCancel: () => _dragOffset = 0,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topCenter,
                  children: <Widget>[...previousChildren, if (currentChild != null) currentChild],
                ),
                child: KeyedSubtree(
                  key: ValueKey(currentStop.id),
                  child: ShuttleDisplay(stop: currentStop, arrivingShuttles: arrivalsToRender[currentStop.id]),
                ),
              ),
            ),
          ),
          if (stopsToRender.length > 1)
            DotsIndicator(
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
