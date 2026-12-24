import 'dart:math' as math;
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_config.dart';
import 'package:campus_mobile_experimental/core/models/esri_map_models/esrimap_search_category.dart';
import 'package:flutter/material.dart';

/// Keeps the chooser aligned with its FAB and inside the available map bounds.
Widget positionCampusPointsPanel({
  required double topPadding,
  required Size viewport,
  required bool hasTransit,
  required Widget child,
}) {
  final top = topPadding + 68 + (hasTransit ? 58 : 0);
  return Positioned(
    key: const Key('esri_map_points_panel'),
    top: top,
    left: 76,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: math.max(0, math.min(260, viewport.width - 92)),
        maxHeight: math.max(0, viewport.height - top - 16),
      ),
      child: child,
    ),
  );
}

class EsriCampusPointsPanel extends StatelessWidget {
  const EsriCampusPointsPanel({
    super.key,
    required this.entries,
    required this.selectedKey,
    required this.showOnMap,
    required this.onSelected,
    required this.onShowChanged,
    required this.onClose,
    required this.onRetry,
    this.loading = false,
    this.error = false,
    this.empty = false,
  });

  final List<MapEntry<String, LayerEntry>> entries;
  final String? selectedKey;
  final bool showOnMap;
  final bool loading;
  final bool error;
  final bool empty;
  final ValueChanged<String> onSelected;
  final ValueChanged<bool> onShowChanged;
  final VoidCallback onClose;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 260,
      child: Card(
        margin: EdgeInsets.zero,
        color: theme.scaffoldBackgroundColor,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Campus Points', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                    IconButton(
                      tooltip: 'Close Campus Points',
                      onPressed: onClose,
                      icon: const Icon(Icons.close, size: 20),
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.only(left: 6),
                dense: true,
                title: const Text('Show on map', style: TextStyle(fontSize: 13)),
                value: showOnMap,
                onChanged: onShowChanged,
              ),
              const Divider(height: 12),
              RadioGroup<String>(
                groupValue: selectedKey,
                onChanged: (key) {
                  if (key != null) onSelected(key);
                },
                child: Column(
                  children: [
                    for (final entry in entries)
                      RadioListTile<String>(
                        key: ValueKey('campus_points_${entry.key}'),
                        value: entry.key,
                        controlAffinity: ListTileControlAffinity.trailing,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        selected: selectedKey == entry.key,
                        selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.1),
                        title: Text(
                          entry.value.label,
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.colorScheme.onSurface,
                            fontWeight: selectedKey == entry.key ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                        secondary: CircleAvatar(
                          radius: 13,
                          backgroundColor: colorFromHex(entry.value.color),
                          child: Icon(iconDataForName(entry.value.icon ?? 'place'), size: 17, color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
              if (loading)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Semantics(
                    liveRegion: true,
                    child: Row(
                      children: [
                        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        SizedBox(width: 8),
                        Expanded(child: Text('Loading points…', style: TextStyle(fontSize: 12))),
                      ],
                    ),
                  ),
                )
              else if (error)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(liveRegion: true, child: Text("Couldn't load points.", style: TextStyle(fontSize: 12))),
                      TextButton(onPressed: onRetry, child: const Text('Retry')),
                    ],
                  ),
                )
              else if (empty)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Semantics(liveRegion: true, child: Text('No points found', style: TextStyle(fontSize: 12))),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                child: Text(
                  'One point layer at a time',
                  style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EsriCampusPointsChip extends StatelessWidget {
  const EsriCampusPointsChip({super.key, required this.entry, required this.hidden, this.suppressed = false});
  final LayerEntry entry;
  final bool hidden;
  final bool suppressed;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      elevation: 3,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(shape: BoxShape.circle, color: colorFromHex(entry.color)),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                '${entry.label}${hidden
                    ? ' · Hidden'
                    : suppressed
                    ? ' · Hidden during search'
                    : ''}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget positionCampusPointsChip({
  required Size viewport,
  required LayerEntry entry,
  required bool hidden,
  required bool suppressed,
  double textScale = 1,
}) => Positioned(
  key: const Key('esri_campus_points_chip'),
  left: 12,
  bottom: 16,
  child: ConstrainedBox(
    // Reserve the scale bar's 100px ruler, padding, and a gap between surfaces.
    constraints: BoxConstraints(maxWidth: math.max(0, viewport.width - math.max(108, 70 * textScale + 8) - 36)),
    child: EsriCampusPointsChip(entry: entry, hidden: hidden, suppressed: suppressed),
  ),
);
