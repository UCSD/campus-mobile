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
    return ContainerView(child: _buildBody(context, parking));
  }

  Widget _buildBody(BuildContext context, ParkingDataProvider parking) {
    if (parking.error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('An error occurred, please try again.'),
            TextButton(onPressed: parking.fetchParkingData, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (parking.isLoading && parking.parkingModels.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final groups = parking.getStructuresByNeighborhood();
    if (groups.isEmpty) return const Center(child: Text('No parking structures available.'));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListView(
        physics: const BouncingScrollPhysics(),
        children: [
          for (final entry in groups.entries) ...[
            if (entry.key != groups.keys.first)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Divider(color: isDark ? listTileDividerColorDark : listTileDividerColorLight),
              ),
            ListTile(
              title: Semantics(
                header: true,
                child: Text(entry.key, style: isDark ? textSubheaderDark : textSubheaderLight),
              ),
            ),
            for (final model in entry.value)
              ListTile(
                key: ValueKey(model.locationId),
                title: Text(model.locationName, style: Theme.of(context).textTheme.bodyMedium),
                trailing: Transform.scale(
                  scale: 0.9,
                  child: CupertinoSwitch(
                    value: parking.parkingViewState[model.locationName] ?? false,
                    activeTrackColor: toggleActiveColor,
                    inactiveTrackColor: Colors.grey.shade400,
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
              ),
          ],
        ],
      ),
    );
  }
}
