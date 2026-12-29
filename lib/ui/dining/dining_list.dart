import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/dining.dart' as dining_model;
import 'package:campus_mobile_experimental/core/providers/dining.dart';
import 'package:campus_mobile_experimental/core/utils/dining_search.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:campus_mobile_experimental/ui/common/directions_helper.dart';
import 'package:campus_mobile_experimental/ui/common/time_range_widget.dart';
import 'package:campus_mobile_experimental/ui/dining/payment_filter_button.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DiningList extends StatefulWidget {
  const DiningList({Key? key, this.listSize, this.showSearch = false}) : super(key: key);

  final listSize;
  final bool showSearch;

  @override
  State<DiningList> createState() => _DiningListState();
}

class _DiningListState extends State<DiningList> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Using Provider's filteredDiningModels so that the list respects the filters
    List<dining_model.DiningModel> data = Provider.of<DiningDataProvider>(context).filteredDiningModels;
    List<dining_model.DiningModel> searchedData = searchDiningModels(data, _searchQuery);

    return buildDiningList(searchedData, context, noFilterMatches: data.isEmpty);
  }

  Widget buildDiningList(
    List<dining_model.DiningModel> listOfDiners,
    BuildContext context, {
    bool noFilterMatches = false,
  }) {
    final List<Widget> diningTiles = [];

    // Message to show when the list is empty
    final String emptyMessage = noFilterMatches
        ? 'No dining locations match your filters.'
        : 'No dining locations match your search.';

    // Show at most listSize items, but never more than we actually have
    int size = listOfDiners.length;
    if (widget.listSize != null && widget.listSize < size) size = widget.listSize;

    if (widget.listSize != null) {
      for (var i = 0; i < size; i++) {
        final dining_model.DiningModel item = listOfDiners[i];
        final tile = buildDiningTile(item, context);
        diningTiles.add(tile);
      }
    }

    // Home card: show a small message instead of an empty list
    if (widget.listSize != null && listOfDiners.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(emptyMessage, style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
      );
    }

    return widget.listSize != null
        ? ListView(
            physics: NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            children: ListTile.divideTiles(
              tiles: diningTiles,
              context: context,
              color: Theme.of(context).brightness == Brightness.dark
                  ? listTileDividerColorDark
                  : listTileDividerColorLight,
            ).toList(),
          )
        : Stack(
            children: [
              ContainerView(
                title: RouteTitles.TITLE_MAP[RoutePaths.DINING_VIEW_ALL_DINING_OPTIONS],
                child: ListView.separated(
                  // Leave the final row above the floating payment filter.
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
                  itemCount: (listOfDiners.isEmpty ? 1 : listOfDiners.length) + (widget.showSearch ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (widget.showSearch && index == 0) return buildSearchField(context);
                    if (listOfDiners.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          emptyMessage,
                          style: Theme.of(context).textTheme.bodyLarge,
                          textAlign: TextAlign.center,
                        ),
                      );
                    }
                    return buildDiningTile(listOfDiners[index - (widget.showSearch ? 1 : 0)], context);
                  },
                  separatorBuilder: (context, index) {
                    if (widget.showSearch && index == 0) return const SizedBox.shrink();
                    return Divider(
                      height: 1,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? listTileDividerColorDark
                          : listTileDividerColorLight,
                    );
                  },
                ),
              ),
              Positioned(bottom: 24, right: 24, child: PaymentFilterButton()),
            ],
          );
  }

  Widget buildSearchField(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16, top: 16),
    child: TextField(
      controller: _searchController,
      focusNode: _searchFocus,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search dining locations',
        prefixIcon: Icon(
          Icons.search,
          color: Theme.of(context).brightness == Brightness.dark ? listTileDividerColorDark : listTileDividerColorLight,
        ),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                icon: Icon(
                  Icons.clear,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? listTileDividerColorDark
                      : listTileDividerColorLight,
                ),
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  _updateSearchQuery('');
                },
              ),
        border: WidgetStateInputBorder.resolveWith(
          (states) => OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(
              color: Theme.of(context).brightness == Brightness.dark
                  ? listTileDividerColorDark
                  : listTileDividerColorLight,
            ),
          ),
        ),
      ),
      onChanged: _updateSearchQuery,
    ),
  );

  void _updateSearchQuery(String query) {
    if (query == _searchQuery) return;
    setState(() {
      _searchQuery = query;
    });
  }

  Widget textClosed(BuildContext context, {String? nextOpenDay, String? nextOpenTime}) {
    String closedText = 'Closed';
    if (nextOpenDay != null && nextOpenTime != null) closedText += '. Opens $nextOpenDay at $nextOpenTime.';
    return Text(closedText, style: Theme.of(context).textTheme.bodySmall);
  }

  Widget getHoursForToday(dining_model.RegularHours hours, BuildContext context) {
    int weekday = DateTime.now().weekday;
    String? dayHours;

    switch (weekday) {
      case 1:
        if (hours.mon != null)
          dayHours = hours.mon;
        else
          return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
        break;
      case 2:
        if (hours.tue != null)
          dayHours = hours.tue;
        else
          return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
        break;
      case 3:
        if (hours.wed != null)
          dayHours = hours.wed;
        else
          return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
        break;
      case 4:
        if (hours.thu != null)
          dayHours = hours.thu;
        else
          return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
        break;
      case 5:
        if (hours.fri != null)
          dayHours = hours.fri;
        else
          return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
        break;
      case 6:
        if (hours.sat != null)
          dayHours = hours.sat;
        else
          return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
        break;
      case 7:
        if (hours.sun != null)
          dayHours = hours.sun;
        else
          return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
        break;
      default:
        return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
    }
    if (RegExp(r"\b[0-9]{2}").allMatches(dayHours!).length != 2) {
      if (dayHours == 'Closed-Closed')
        return textClosed(context, nextOpenDay: findNextOpenDay(hours), nextOpenTime: findNextOpenTime(hours));
      if (dayHours == 'Invalid Date-Invalid Date')
        return Text("Unknown hours", style: Theme.of(context).textTheme.bodySmall);

      return Text(dayHours, style: Theme.of(context).textTheme.bodySmall);
    }

    return Text(
      formattedTimeRange(dayHours) ?? dayHours,
      style: TextStyle(
        fontSize: 17.0,
        fontWeight: FontWeight.w400,
        color: Theme.of(context).brightness == Brightness.light ? descriptiveTextColorLight : descriptiveTextColorDark,
      ),
    );
  }

  Widget buildDiningTile(dining_model.DiningModel data, BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      // Vendor Logo
      minLeadingWidth: 0, // Reduce minimum width
      leading: ExcludeSemantics(
        child: SizedBox(
          width: 48,
          height: 48,
          child: data.vendorLogo != null
              ? Container(
                  decoration: Theme.of(context).brightness == Brightness.dark
                      ? BoxDecoration(color: lightTextColor, borderRadius: BorderRadius.circular(8))
                      : null,
                  child: Image.network(data.vendorLogo!, width: 48, height: 48),
                )
              : Icon(
                  Icons.restaurant,
                  size: 32,
                  color: Theme.of(context).brightness == Brightness.light ? lightPrimaryColor : darkPrimaryColor2,
                ),
        ),
      ),
      // Vendor Name
      title: Semantics(
        label: 'Dining Location Name: ${data.name}',
        excludeSemantics: true,
        child: Text(
          data.name,
          textAlign: TextAlign.start,
          style: Theme.of(context).brightness == Brightness.dark ? textButtonSmallDark : textButtonSmallLight,
        ),
      ),
      // Vendor Hours
      subtitle: Semantics(
        label:
            'Business Hours: ${getHoursForToday(data.regularHours, context) is Text ? (getHoursForToday(data.regularHours, context) as Text).data : 'See details for hours'}',
        excludeSemantics: true,
        child: Padding(padding: EdgeInsets.only(top: 6), child: getHoursForToday(data.regularHours, context)),
      ),
      // Vendor's Distance and Directions
      trailing: buildIconWithDistance(data, context),
      onTap: () {
        // if (data.id != null) Provider.of<DiningDataProvider>(context, listen: false).fetchDiningMenu(data.id!);
        Navigator.pushNamed(context, RoutePaths.DINING_OPTION_DETAIL_VIEW, arguments: data);
      },
    );
  }

  // Builds the Right side of the ListTile containing the icon and distance
  Widget buildIconWithDistance(dining_model.DiningModel data, BuildContext context) {
    final hasCoordinates = data.coordinates?.isUsable == true;
    String distanceText = !hasCoordinates
        ? 'Directions not available.'
        : data.distance != null
        ? 'This dining location is ${num.parse(data.distance!.toStringAsFixed(1))} miles away from you. Click here to get directions.'
        : 'Get directions';
    return Semantics(
      label: distanceText,
      excludeSemantics: true,
      child: Tooltip(
        message: hasCoordinates ? '' : 'Directions not available.',
        child: TextButton(
          style: TextButton.styleFrom(foregroundColor: linkColorLight, fixedSize: const Size.fromWidth(72)),
          onPressed: !hasCoordinates
              ? null
              : () async {
                  final coordinates = data.coordinates;
                  // MA-772: a few dining locations carry no usable coordinates. Without
                  // this guard the call throws inside the catch block and the button
                  // silently does nothing when tapped.
                  if (coordinates == null || !coordinates.isUsable) return;
                  try {
                    await DirectionsHelper.openDirections(coordinates.lat!, coordinates.lon!);
                  } catch (e) {
                    // an error occurred, do nothing
                  }
                },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                hasCoordinates ? Icons.directions_walk : Icons.directions_off,
                size: 28,
                color: !hasCoordinates
                    ? Theme.of(context).disabledColor
                    : Theme.of(context).brightness == Brightness.light
                    ? linkColorLight
                    : linkColorDark,
              ),
              Text(
                !hasCoordinates
                    ? '--.- mi'
                    : data.distance != null
                    ? (num.parse(data.distance!.toStringAsFixed(1)).toString() + ' mi')
                    : '--',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: !hasCoordinates
                      ? Theme.of(context).disabledColor
                      : Theme.of(context).brightness == Brightness.light
                      ? linkColorLight
                      : linkColorDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String? findNextOpenDay(dining_model.RegularHours hours) {
  final days = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  final now = DateTime.now();
  for (int i = 1; i <= 7; i++) {
    int nextDay = (now.weekday + i - 1) % 7;
    String? value;
    switch (nextDay + 1) {
      case 1:
        value = hours.mon;
        break;
      case 2:
        value = hours.tue;
        break;
      case 3:
        value = hours.wed;
        break;
      case 4:
        value = hours.thu;
        break;
      case 5:
        value = hours.fri;
        break;
      case 6:
        value = hours.sat;
        break;
      case 7:
        value = hours.sun;
        break;
    }
    if (value != null && value != 'Closed-Closed') return days[nextDay][0].toUpperCase() + days[nextDay].substring(1);
  }
  return null;
}

String? findNextOpenTime(dining_model.RegularHours hours) {
  final days = [hours.mon, hours.tue, hours.wed, hours.thu, hours.fri, hours.sat, hours.sun];
  final now = DateTime.now();
  for (int i = 1; i <= 7; i++) {
    int nextDay = (now.weekday + i - 1) % 7;
    String? range = days[nextDay];
    if (range != null && range != 'Closed-Closed') return formattedTimeRange(range)?.split('-').first.trim();
  }
  return null;
}
