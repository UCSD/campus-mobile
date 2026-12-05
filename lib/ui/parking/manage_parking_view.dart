import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/ui/common/alert_dialog_widget.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// One list of every parking structure and lot, each with an on/off switch.
class ManageParkingView extends StatefulWidget {
  @override
  _ManageParkingViewState createState() => _ManageParkingViewState();
}

class _ManageParkingViewState extends State<ManageParkingView> {
  late ParkingDataProvider parkingDataProvider;
  bool showedScaffold = false;

  @override
  Widget build(BuildContext context) {
    parkingDataProvider = Provider.of<ParkingDataProvider>(context);
    return ContainerView(child: buildLocationsList(context));
  }

  Widget buildLocationsList(BuildContext context) {
    final structures = parkingDataProvider.getStructures()..sort();
    final lots = parkingDataProvider.getLots()..sort();
    final selectedLots = parkingDataProvider.parkingViewState.values.where((on) => on).length;

    final List<Widget> listTiles = [
      if (structures.isNotEmpty) buildHeader(context, "Parking Structures"),
      for (final name in structures) buildSwitchTile(context, name, selectedLots),
      if (lots.isNotEmpty) buildHeader(context, "Parking Lots"),
      for (final name in lots) buildSwitchTile(context, name, selectedLots),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: ListView(
        physics: const BouncingScrollPhysics(),
        shrinkWrap: true,
        children: ListTile.divideTiles(
          tiles: listTiles,
          context: context,
          color: Theme.of(context).brightness == Brightness.dark ? listTileDividerColorDark : listTileDividerColorLight,
        ).toList(),
      ),
    );
  }

  Widget buildHeader(BuildContext context, String title) => ListTile(
    title: Text(title, style: Theme.of(context).brightness == Brightness.dark ? textSubheaderDark : textSubheaderLight),
  );

  Widget buildSwitchTile(BuildContext context, String name, int selectedLots) {
    final bool isOn = parkingDataProvider.parkingViewState[name] ?? false;
    return ListTile(
      title: Text(name, style: Theme.of(context).textTheme.bodyMedium),
      trailing: Transform.scale(
        scale: 0.9,
        child: CupertinoSwitch(
          value: isOn,
          activeTrackColor: toggleActiveColor,
          inactiveTrackColor: Colors.grey.shade400,
          onChanged: (bool newValue) {
            if (selectedLots == ParkingDataProvider.MAX_SELECTED_LOTS && !isOn && !showedScaffold) {
              showDialog(
                context: context,
                builder: (context) => AlertDialogWidget(
                  type: MessageTypeConstants.ERROR,
                  icon: Icons.block_flipped,
                  title: ParkingConstants.LOT_MAX_TITLE,
                  description: ParkingConstants.LOT_MAX_DESC,
                  onClose: () => Navigator.of(context).pop(),
                ),
              );
              showedScaffold = true;
            } else {
              parkingDataProvider.toggleLot(name, selectedLots);
            }
          },
        ),
      ),
    );
  }
}
