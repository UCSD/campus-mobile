import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
import 'package:campus_mobile_experimental/ui/common/action_button.dart';
import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ManageShuttleView extends StatefulWidget {
  _ManageShuttleViewState createState() => _ManageShuttleViewState();
}

class _ManageShuttleViewState extends State<ManageShuttleView> {
  /// PROVIDERS
  late ShuttleDataProvider _shuttleDataProvider;

  @override
  Widget build(BuildContext context) {
    _shuttleDataProvider = Provider.of<ShuttleDataProvider>(context);
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(50),
        child: CMAppBar(title: RouteTitles.TITLE_MAP[RoutePaths.MANAGE_SHUTTLE_VIEW]),
      ),
      body: Column(
        children: <Widget>[
          Expanded(child: buildLocationsList(context)),
          SafeArea(top: false, child: buildAddStopsButton(context)),
        ],
      ),
    );
  }

  Widget buildLocationsList(BuildContext context) {
    if (_shuttleDataProvider.stopsToRender.isEmpty) {
      return (Center(child: Text("No saved stops.")));
    } else {
      return ReorderableListView(
        header: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            "Hold and drag to reorder",
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 14),
          ),
        ),
        children: createList(context),
        onReorderItem: _onReorder,
      );
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    List<ShuttleStopModel?> newOrder = _shuttleDataProvider.stopsToRender;
    List<ShuttleStopModel> toRemove = [];

    newOrder.removeWhere((element) => toRemove.contains(element));
    ShuttleStopModel? item = newOrder.removeAt(oldIndex);
    newOrder.insert(newIndex, item);

    List<int?> orderedStopNames = [];
    for (ShuttleStopModel? item in newOrder) {
      orderedStopNames.add(item!.id);
    }
    _shuttleDataProvider.reorderStops(orderedStopNames);
  }

  List<Widget> createList(BuildContext context) {
    List<Widget> list = [];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? darkPrimaryColor2 : lightPrimaryColor;
    final mutedColor = isDark ? descriptiveTextColorDark : descriptiveTextColorLight;
    final dividerColor = isDark ? darkPrimaryColor2.withValues(alpha: 0.12) : lightPrimaryColor.withValues(alpha: 0.10);
    final stops = _shuttleDataProvider.stopsToRender;
    for (ShuttleStopModel model in stops) {
      list.add(
        Container(
          key: Key(model.id.toString()),
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: model == stops.last ? null : Border(bottom: BorderSide(color: dividerColor)),
          ),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            minLeadingWidth: 24,
            horizontalTitleGap: 12,
            minTileHeight: 56,
            minVerticalPadding: 12,
            title: Text(
              model.name,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                height: 1.25,
                color: textColor,
              ),
            ),
            leading: Icon(Icons.drag_handle, size: 22, color: isDark ? linkTextColorDark : linkTextColorLight),
            trailing: IconButton(
              icon: Icon(Icons.close, size: 22, color: mutedColor),
              tooltip: 'Remove ${model.name}',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () async {
                await _shuttleDataProvider.removeStop(model.id);
              },
            ),
          ),
        ),
      );
    }
    return list;
  }

  Widget buildAddStopsButton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          Text(
            '${_shuttleDataProvider.stopsToRender.length} of 5 stops saved',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 14),
          ),
          const SizedBox(height: 12),
          ActionButton(
            buttonText: 'ADD MORE STOPS',
            onPressed: () => Navigator.pushNamed(context, RoutePaths.ADD_SHUTTLE_STOPS_VIEW),
          ),
        ],
      ),
    );
  }
}
