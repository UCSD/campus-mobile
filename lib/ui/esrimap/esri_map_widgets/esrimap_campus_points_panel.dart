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
        maxWidth: math.max(0, math.min(240, viewport.width - 92)),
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
    final isDark = theme.brightness == Brightness.dark;
    final foreground = isDark ? Colors.white : Colors.grey[900]!;
    final secondary = isDark ? Colors.white60 : Colors.black54;
    final accent = isDark ? const Color(0xFFFFCD00) : const Color(0xFF00629B);
    return SizedBox(
      width: 240,
      child: Card(
        margin: EdgeInsets.zero,
        color: theme.scaffoldBackgroundColor,
        elevation: 4,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
        ),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Campus Points',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: foreground),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close Campus Points',
                        onPressed: onClose,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                        icon: Icon(Icons.close, size: 18, color: foreground),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  contentPadding: const EdgeInsets.only(left: 6),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: Text(
                    'Show on map',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: foreground),
                  ),
                  activeThumbColor: accent,
                  activeTrackColor: accent.withValues(alpha: 0.35),
                  inactiveThumbColor: isDark ? Colors.grey[400] : Colors.grey[600],
                  inactiveTrackColor: isDark ? Colors.white24 : Colors.black12,
                  value: showOnMap,
                  onChanged: onShowChanged,
                ),
                Divider(height: 8, color: isDark ? Colors.white12 : Colors.black12),
                ListTileTheme(
                  data: theme.listTileTheme.copyWith(horizontalTitleGap: 8, minLeadingWidth: 22, minVerticalPadding: 2),
                  child: RadioGroup<String>(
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
                            minTileHeight: 32,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            radioScaleFactor: 0.85,
                            fillColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.selected) ? accent : secondary,
                            ),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            selected: selectedKey == entry.key,
                            selectedTileColor: accent.withValues(alpha: isDark ? 0.12 : 0.08),
                            title: Text(
                              entry.value.label,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.25,
                                color: foreground,
                                fontWeight: selectedKey == entry.key ? FontWeight.w600 : FontWeight.normal,
                              ),
                            ),
                            secondary: CircleAvatar(
                              radius: 11,
                              backgroundColor: colorFromHex(entry.value.color),
                              child: Icon(iconDataForName(entry.value.icon ?? 'place'), size: 15, color: Colors.white),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (loading)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Semantics(
                      liveRegion: true,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                          ),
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
                        Semantics(
                          liveRegion: true,
                          child: Text("Couldn't load points.", style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: onRetry,
                          style: TextButton.styleFrom(foregroundColor: accent),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                else if (empty)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Semantics(liveRegion: true, child: Text('No points found', style: TextStyle(fontSize: 12))),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                  child: Text(
                    'One point layer at a time',
                    style: TextStyle(fontSize: 10.5, height: 1.25, color: secondary),
                  ),
                ),
              ],
            ),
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                ),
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
