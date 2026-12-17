import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/ui/common/container_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ManageParkingView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final parking = Provider.of<ParkingDataProvider>(context);
    final groups = parking.getStructuresByNeighborhood();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ContainerView(
      child: Padding(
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
                      onChanged: null,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
