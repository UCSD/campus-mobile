import 'package:campus_mobile_experimental/app_constants.dart';
import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:campus_mobile_experimental/ui/common/alert_dialog_widget.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ManageParkingView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final parking = Provider.of<ParkingDataProvider>(context);
    return ContainerView(
      title: RouteTitles.TITLE_MAP[RoutePaths.MANAGE_PARKING_VIEW],
      child: _buildBody(context, parking),
    );
  }

  Widget _buildBody(BuildContext context, ParkingDataProvider parking) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bodyStyle = isDark ? descriptiveTextSmallDark : descriptiveTextSmallLight;
    if (parking.error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('An error occurred, please try again.', style: bodyStyle),
            TextButton(
              onPressed: parking.fetchParkingData,
              child: Text('Retry', style: isDark ? notificationsTitleDark : notificationsTitleLight),
            ),
          ],
        ),
      );
    }
    if (parking.isLoading && parking.parkingModels.isEmpty) {
      return Center(child: CircularProgressIndicator(color: isDark ? secondaryColorDark : secondaryColorLight));
    }
    final groups = parking.getStructuresByNeighborhood();
    if (groups.isEmpty) return Center(child: Text('No parking structures available.', style: bodyStyle));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: cardPaddingInner),
      child: ListView(
        padding: EdgeInsets.zero,
        physics: const BouncingScrollPhysics(),
        children: [
          for (final entry in groups.entries) ...[
            if (entry.key != groups.keys.first)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: actionButtonHorizontalPadding),
                child: Divider(
                  height: cardPaddingInner,
                  color: isDark ? listTileDividerColorDark : listTileDividerColorLight,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                actionButtonHorizontalPadding,
                cardPaddingInner,
                actionButtonHorizontalPadding,
                0,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  entry.key,
                  style: isDark ? titleMediumDark.copyWith(color: darkPrimaryColor2) : titleMediumLight,
                ),
              ),
            ),
            for (final model in entry.value)
              ListTile(
                key: ValueKey(model.locationId),
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: actionButtonHorizontalPadding),
                title: Text(model.locationName, style: isDark ? parkingStructureTextDark : parkingStructureTextLight),
                trailing: CupertinoSwitch(
                  value: parking.parkingViewState[model.locationName] ?? false,
                  activeTrackColor: toggleActiveColor,
                  inactiveTrackColor: agnosticDisabled,
                  thumbColor: lightAccentColor,
                  onChanged: (value) {
                    final selectedCount = parking.parkingViewState.values.where((selected) => selected).length;
                    if (value && selectedCount >= ParkingDataProvider.MAX_SELECTED_LOTS) {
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
                      return;
                    }
                    parking.toggleLot(model.locationName, selectedCount);
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}
