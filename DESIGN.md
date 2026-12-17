# Manage Lots Design

## Goal

Clicking **Manage Lots** on the Parking Card opens one scrollable screen of parking structures grouped by neighborhood. Each section contains a noninteractive neighborhood heading and structure names with toggle switches. Dividers separate sections; every section is expanded.

Use the existing `ParkingModel.neighborhood`, `isStructure`, and `locationName` fields. Preserve saved selections, Parking Card updates, the global 10-lot limit, and light/dark styling. Switches save immediately; Done only navigates. No API changes are required.

## Implementation Plan

1. **Add structure grouping.** In `lib/core/providers/parking.dart`, add `getStructuresByNeighborhood()` returning `Map<String, List<ParkingModel>>`. Iterate over current `parkingModels`, retain only `isStructure == true`, and group by the trimmed neighborhood name. Use **Other** for blank names. Sort section names and each section's structures alphabetically, ignoring case. Build new collections so sorting does not change the Parking Card's order. Keep original model names and selection keys intact; do not modify preferences or fetch data in this helper.

2. **Replace the menu with sections.** In `lib/ui/parking/manage_parking_view.dart`, subscribe to `ParkingDataProvider` and call the grouping helper on each rebuild. Keep `ContainerView` and replace both navigation choices with one `ListView`. Flatten section headings, structure `ListTile` rows, and dividers into that list. Key structure rows by `locationId`, display `locationName`, and use the existing `CupertinoSwitch`, text styles, padding, and theme colors. Add one divider between adjacent sections, with none after the last section.

3. **Define screen states.** If the provider reports an error, show the existing generic error text and a Retry button calling `fetchParkingData()`. Otherwise, show a loading indicator when loading with no models, an empty message when there are no grouped structures, or the grouped list. Retain the list during loading when models are already available.

4. **Wire selection and enforce the limit.** Read switch values from `parkingViewState[locationName] ?? false`. In each switch callback, count all `true` values in the current `parkingViewState`, including selections outside the displayed sections. If an attempted selection would exceed `MAX_SELECTED_LOTS`, show the existing `AlertDialogWidget` with `ParkingConstants.LOT_MAX_TITLE` and `LOT_MAX_DESC`, then return without toggling. Otherwise call `toggleLot(locationName, selectedCount)`. Always allow deselection. Reuse the provider's persistence and notifications; keep no separate selection state in the screen.

5. **Enable direct navigation.** Keep the Parking Card's existing `MANAGE_PARKING_VIEW` action. In `lib/app_router.dart`, set `done: true` on this route's `changeTitle()` call and retain the **MANAGE LOTS** title. Use the existing Back action to pop the screen. Reuse the shared Done action, which selects Home and replaces the navigation stack with the bottom-navigation route; it does not commit selections.

6. **Remove the superseded flow.** Delete `neighborhoods_view.dart`, `neighborhood_lot_view.dart`, and `parking_structure_view.dart`. Remove their imports and route cases from `app_router.dart`, and their route constants and title entries from `app_constants.dart`. Search `lib` and `test` for remaining references before removing the old `getParkingMap()` and `getStructures()` helpers. Remove the unused `getLots()` helper and legacy `PARKING_LOTS_VIEW` constant/title only after confirming they have no callers.

7. **Add focused coverage.** Extend `test/core/providers/parking_test.dart` with fixtures covering multiple structures per neighborhood, alphabetical ordering, blank neighborhoods, non-structures, and grouping without changing selections or card order. Add `test/ui/parking/manage_parking_view_test.dart` to verify headings, switches, screen states, and navigation. Use at least 11 synthetic structures across two neighborhoods to verify the global limit and deselection at the limit. Verify that toggles use the provider and update the Parking Card, and that existing saved-selection and refresh tests still pass.

8. **Validate the finished change.** Format changed Dart files and analyze the affected source and tests. Run `flutter test --no-pub test/core/providers/parking_test.dart test/ui/parking/parking_card_test.dart test/ui/parking/manage_parking_view_test.dart`. Check the screen on a narrow phone in both themes: sections scroll together, names fit beside switches, saved selections appear on reopening, Back and Done return correctly, and the Parking Card reflects changes. Resolve failures before considering the goal complete.

## Validation

Implemented all eight steps. Each step passed its relevant tests before its local commit; no commits were pushed.

| Step | Commit | Passing tests |
| --- | --- | --- |
| 1. Structure grouping | `ddf2faab6` | 18 |
| 2. Grouped screen | `9aa31a13a` | 20 |
| 3. Screen states | `01b0c594f` | 25 |
| 4. Switches and limit | `08c190088` | 58 |
| 5. Direct navigation | `26f716f3e` | 60 |
| 6. Remove nested flow | `9d9e9c6fa` | 60 |
| 7. Persistence and card coverage | `1324b118c` | 64 |
| 8. Final validation | This commit | 66 |

Final checks: all affected Dart files are formatted; analysis of the six affected source/test files reports no issues; no obsolete parking references remain. Tests cover a real Hive save-and-reopen round trip, global selection limits, Parking Card updates, and Back/Done navigation. Reviewed 360 × 640 widget captures in both themes, with checks for names fitting beside switches and all sections scrolling together. Removed one pre-existing unused local variable to clear the analyzer warning.
