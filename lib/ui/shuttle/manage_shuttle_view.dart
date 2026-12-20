import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/models/shuttle_stop.dart';
import 'package:campus_mobile_experimental/core/providers/shuttle.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:campus_mobile_experimental/ui/common/action_button.dart';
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
    return Stack(
      children: <Widget>[
        ContainerView(child: buildLocationsList(context)),
        buildAddStopsButton(context),
      ],
    );
  }

  Widget buildLocationsList(BuildContext context) {
    if (_shuttleDataProvider.stopsToRender.isEmpty) {
      return (Center(child: Text("No saved stops.")));
    } else {
      return ReorderableListView(
        header: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            "Hold and drag to reorder",
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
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
    for (ShuttleStopModel? model in _shuttleDataProvider.stopsToRender) {
      if (model != null) {
        list.add(
          Card(
            key: Key(model.id.toString()),
            elevation: 2.0,
            margin: EdgeInsets.fromLTRB(cardMargin, 5, cardMargin, 5),
            child: ListTile(
              title: Text(model.name, style: Theme.of(context).textTheme.bodyMedium),
              leading: Icon(
                Icons.drag_handle,
                color: Theme.of(context).brightness == Brightness.dark ? linkTextColorDark : linkTextColorLight,
              ),
              trailing: IconButton(
                icon: Icon(Icons.close),
                tooltip: 'Remove ${model.name}',
                onPressed: () async {
                  await _shuttleDataProvider.removeStop(model.id);
                },
              ),
            ),
          ),
        );
      }
    }
    return list;
  }

  Widget buildAddStopsButton(BuildContext context) {
    return Positioned(
      bottom: 50.0,
      left: 0,
      right: 0,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ActionButton(
          buttonText: 'ADD MORE STOPS',
          onPressed: () => Navigator.pushNamed(context, RoutePaths.ADD_SHUTTLE_STOPS_VIEW),
        ),
      ),
    );
  }
}
