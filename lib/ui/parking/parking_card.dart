import 'dart:async';

import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_provider.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/parking.dart';
import 'package:campus_mobile_experimental/core/providers/bottom_nav.dart';
import 'package:campus_mobile_experimental/core/providers/cards.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/ui/common/action_button.dart';
import 'package:campus_mobile_experimental/ui/common/action_link.dart';
import 'package:campus_mobile_experimental/ui/common/card_container.dart';
import 'package:campus_mobile_experimental/ui/common/last_updated_widget.dart';
import 'package:campus_mobile_experimental/ui/parking/circular_parking_indicator.dart';
import 'package:dots_indicator/dots_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

class ParkingCard extends StatefulWidget {
  @override
  _ParkingCardState createState() => _ParkingCardState();
}

class _ParkingCardState extends State<ParkingCard> with WidgetsBindingObserver {
  static const CARD_ID = 'parking';
  static const _refreshInterval = Duration(seconds: 90);

  late ParkingDataProvider _parkingDataProvider;
  late CardsDataProvider _cardsDataProvider;
  late BottomNavigationBarProvider _bottomNavigationBarProvider;

  late final PageController _controller = PageController(
    viewportFraction: 0.92,
    onAttach: (_) => _controller.jumpToPage(_currentPage),
  );
  int _currentPage = 0;
  String? _currentLotId;
  Timer? _timer;
  AppLifecycleState? _lifecycleState;
  ModalRoute<dynamic>? _route;
  bool _isVisible = false;

  @override
  void initState() {
    super.initState();
    _lifecycleState = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
  }

  // if parking data provider changes (e.g in "Manage Spots"), this will be called.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parkingDataProvider = Provider.of<ParkingDataProvider>(context);
    _cardsDataProvider = Provider.of<CardsDataProvider>(context);
    _bottomNavigationBarProvider = Provider.of<BottomNavigationBarProvider>(context);
    _route = ModalRoute.of(context);
    _clampCurrentPage();
    if (_controller.hasClients && _controller.page?.round() != _currentPage) {
      _controller.jumpToPage(_currentPage);
    }
    _updatePolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;
    _updatePolling();
  }

  bool get _isActive =>
      mounted &&
      _isVisible &&
      (_route?.isCurrent ?? true) &&
      (_cardsDataProvider.cardStates[CARD_ID] ?? false) &&
      _bottomNavigationBarProvider.currentIndex == NavigatorConstants.HOME_TAB &&
      _lifecycleState == AppLifecycleState.resumed;

  void _updatePolling() {
    if (!_isActive) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    final timer = _timer = Timer.periodic(_refreshInterval, (_) {
      if (_isActive) _parkingDataProvider.refreshParkingLots(silent: true);
    });

    // Defer fetching until after build so provider notifications are safe.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isActive || _timer != timer) return;
      final lastUpdated = _parkingDataProvider.lastUpdated;
      if (lastUpdated == null || DateTime.now().difference(lastUpdated) >= _refreshInterval) {
        _parkingDataProvider.refreshParkingLots(silent: true);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _clampCurrentPage({int? page}) {
    final lots = _parkingDataProvider.parkingModels
        .where((model) => _parkingDataProvider.parkingViewState[model.locationName] == true)
        .toList();
    final index = page ?? lots.indexWhere((model) => model.locationId == _currentLotId);
    if (index >= 0) _currentPage = index;
    final int maxPage = lots.isEmpty ? 0 : lots.length - 1;
    if (_currentPage > maxPage) _currentPage = maxPage;
    _currentLotId = lots.isEmpty ? null : lots[_currentPage].locationId;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = CardContainer(
      cardId: CARD_ID,
      titleText: CardTitleConstants.TITLE_MAP[CARD_ID]!,
      isLoading: _parkingDataProvider.isLoading,
      reload: () => {_parkingDataProvider.fetchParkingData()},
      errorText: _parkingDataProvider.error,
      child: () => buildParkingCard(context),
      active: _cardsDataProvider.cardStates[CARD_ID] ?? false,
      hide: () => Provider.of<CardsDataProvider>(context, listen: false).toggleCard(CARD_ID),
      actionButtons: [
        ActionButton(
          buttonText: 'MANAGE SPOTS',
          onPressed: () {
            analytics.logEvent(name: '${CARD_ID}_card_action', parameters: {'action': 'manage_spots'});
            final bool isNotLoading = !_parkingDataProvider.isLoading;
            final bool hasNoError = _parkingDataProvider.error == null;
            if (isNotLoading && hasNoError) Navigator.pushNamed(context, RoutePaths.SPOT_TYPES_VIEW);
          },
        ),
        ActionLink(
          buttonText: 'MANAGE LOTS',
          onPressed: () {
            analytics.logEvent(name: '${CARD_ID}_card_action', parameters: {'action': 'manage_lots'});
            final bool isNotLoading = !_parkingDataProvider.isLoading;
            final bool hasNoError = _parkingDataProvider.error == null;
            if (isNotLoading && hasNoError) Navigator.pushNamed(context, RoutePaths.MANAGE_PARKING_VIEW);
          },
        ),
      ],
      footer: _parkingDataProvider.lastUpdated == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 24, right: 24, bottom: 16),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LastUpdatedWidget(time: _parkingDataProvider.lastUpdated!),
                    if (_parkingDataProvider.refreshFailed)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Unable to refresh. Showing last available data.',
                          style: Theme.of(context).brightness == Brightness.dark
                              ? descriptiveTextSmallDark
                              : descriptiveTextSmallLight,
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
    return VisibilityDetector(
      key: ObjectKey(this),
      onVisibilityChanged: (info) {
        _isVisible = info.visibleFraction > 0;
        _updatePolling();
      },
      child: card,
    );
  }

  Widget buildParkingCard(BuildContext context) {
    try {
      List<Widget> selectedLotsViews = [];
      for (ParkingModel model in _parkingDataProvider.parkingModels) {
        if (_parkingDataProvider.parkingViewState[model.locationName] == true)
          selectedLotsViews.add(CircularParkingIndicators(model: model));
      }

      if (selectedLotsViews.isEmpty) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final scale = CircularParkingIndicators.computeEmptyStateScale(constraints);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text("No Lots to Display", style: TextStyle(fontSize: 24 * scale)),
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text("Add a Lot via 'Manage Lots'", style: TextStyle(fontSize: 14 * scale)),
                ),
              ],
            );
          },
        );
      }

      // Turning lots off can leave the current page past the end
      if (_currentPage >= selectedLotsViews.length) _currentPage = selectedLotsViews.length - 1;

      return Column(
        children: <Widget>[
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: selectedLotsViews.length,
              physics: BouncingScrollPhysics(),
              onPageChanged: (index) {
                setState(() {
                  _clampCurrentPage(page: index);
                });
              },
              itemBuilder: (context, index) {
                return selectedLotsViews[index];
              },
            ),
          ),
          DotsIndicator(
            position: _currentPage.toDouble(),
            dotsCount: selectedLotsViews.length,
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
      print(e);
      return Container(
        width: double.infinity,
        child: Center(child: Container(child: Text('An error occurred, please try again.'))),
      );
    }
  }
}
