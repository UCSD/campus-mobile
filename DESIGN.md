# Esri Map Stabilization

Status: implementation plan. No map code has been changed for this plan.

Baseline: `dev-esri-map`, commit `721072906`.

## Goal and Scope

Keep the map viewport stable during startup. Initialize while Home is open. Show loading feedback until the initial basemap is usable. Preserve the native view during tab switches and retries.

Keep the existing `StatefulWidget`, controller, tab `IndexedStack`, local configuration loading, camera position, and zoom limits. Leave Google Maps, deep links, and disabled 3D scenes outside this change.

Implement the sections below in order.

## 1. Reserve the Viewport and Mount After Layout

Files: `lib/ui/esrimap/esrimap.dart`; new `lib/ui/esrimap/esri_map_widgets/esrimap_viewport.dart`.

1. Extract the native-view container into a small `EsriMapViewport` widget. Accept a map builder, loading flag, error message, retry callback, retry-pending flag, and active-tab flag. This also allows tests to supply a fake map.
2. Give the viewport a `Stack(fit: StackFit.expand)`. Put the map slot in `Positioned.fill`.
3. Initially put `SizedBox.expand()` in that slot. In `initState`, schedule one `addPostFrameCallback`; check `mounted`, then enable the map builder.
4. Keep that builder enabled for the rest of the viewport's lifetime. Tab changes, loading, and errors must never replace the map slot.
5. In `EsriMap.build`, replace the map's `Column` and `Expanded` wrapper with `Positioned.fill`. Set the inner scene `IndexedStack` to `StackFit.expand`.
6. Preserve the existing map semantics, tap listener, search controls, and panels. Use the enclosing layout constraints; do not calculate map dimensions from the full screen size.

## 2. Initialize and Attach Once

File: `lib/ui/esrimap/esrimap.dart`.

1. Keep `_fetchConfigThenInit()` in `initState` so configuration loading begins on Home.
2. Replace `_mapReadyCompleter` with explicit `_viewReady`, `_mapCreated`, and `_mapAttached` flags, initially `false`.
3. Guard configuration initialization with one stored in-flight future. Reuse it while pending; clear it in `finally` so a failed attempt can be retried.
4. In `_initMap`, return if `_mapCreated` is true. Construct and configure the map in a local variable. Assign the existing `late final _map` only after construction succeeds; then set `_mapCreated`.
5. Make `_onMapViewReady` synchronous. Check `mounted`, set `_viewReady`, and call a new `_attachMapIfReady()` method.
6. Also call `_attachMapIfReady()` after map construction. Return unless mounted, both prerequisites are ready, and `_mapAttached` is false. This handles either initialization order.
7. In that method, install authentication and event listeners before assigning `_mapViewController.arcGISMap`. Configure overlays and location display once; set `_mapAttached` before starting asynchronous loading.
8. Guard map gestures, search actions that move the camera, and layer controls until `_mapAttached`. Do not access `_map` or native-view methods before attachment.

## 3. Track Initial Loading and Failure

File: `lib/ui/esrimap/esrimap.dart`.

1. Add `_initialMapReady = false`. Replace `_hasNetworkError` with nullable `_startupError`; update its existing UI checks to use `_startupError != null`. Keep startup readiness separate from view creation.
2. Subscribe to `onDrawStatusChanged`, `onGeoModelErrorChanged`, and `onLayerViewStateChanged` during attachment. Store each subscription for cleanup.
3. Load `_map`, its selected basemap, and the default basemap's base layers. Catch failures and set the startup error. Optional layers must not block startup.
4. After each load or relevant SDK event, check readiness: required base layers are loaded, their initial layer-view states are active without errors, the geo-model error is null, and `drawStatus == DrawStatus.completed`.
5. Check current SDK state as well as events. A completion event may arrive before the load future returns.
6. When those checks pass, set `_initialMapReady = true` once. Do not show the startup spinner again during panning, zooming, or normal tab switches.
7. Pass loading to the viewport only when the Map tab is active, initial readiness is false, and no startup error exists. Render a centered indicator with `semanticsLabel: 'Loading map'` over the retained map.
8. Disable map actions while startup feedback is visible. Render an error and `Reload` button above the retained map on failure.
9. Add a 20-second startup wait timer while the Map tab is visible. Cancel it when ready, failed, hidden, or disposed. On expiry, show `Map is taking longer than expected. Try again.` Let later successful SDK events clear this timeout error. Confirm the duration during phone testing.

## 4. Retry Without Recreating the Native View

Files: `lib/ui/esrimap/esrimap.dart`; `lib/core/services/esri_map_services/esrimap_config_service.dart`.

1. Replace the current error branch that removes `ArcGISMapView` with the viewport's error overlay.
2. Add one retry method. Ignore repeated taps while a retry is pending; disable `Reload` during that attempt.
3. If configuration failed before map creation, rerun configuration initialization. In the config service, clear `_pending` when its fetch fails so `fetch()` can make another attempt.
4. If the map already exists, retain `_map`, `_mapViewController`, overlays, and subscriptions. Call `retryLoad()` on the failed map, basemap, or required base layers.
5. If loading is still pending, reuse the pending attempt. For a drawing timeout with loaded resources, resume readiness observation and restart the visible wait timer; do not reconstruct the map.
6. Clear the startup error when the retry begins. Reuse the readiness checks from section 3. Do not reset the camera or assign `late final _map` again.

## 5. Clean Up Callbacks and Location Tracking

File: `lib/ui/esrimap/esrimap.dart`.

1. Store the existing `locationDisplay.onLocationChanged` subscription instead of discarding it.
2. Return when `!mounted || _isDisposed` before native-controller access or `setState` in SDK callbacks. Check again after every startup, location, retry, or preload `await`.
3. In `dispose`, set the existing `_isDisposed` flag first. Cancel location, viewpoint, draw-status, geo-model-error, and layer-view subscriptions. Cancel the startup timer and existing timers.
4. Stop the location data source if started. Handle stop failures without updating disposed state.
5. Keep the existing text, focus, and sheet-controller cleanup. Let the ArcGIS view dispose its bound native controller; do not dispose it a second time.

## 6. Defer Optional Preloads

File: `lib/ui/esrimap/esrimap.dart`.

1. Remove `_preloadAlternateBasemaps()` and `_preloadHeavyLayers()` from `_onMapViewReady`.
2. Add `_optionalPreloadsStarted = false`. Start optional preloads once after `_initialMapReady` becomes true.
3. Preserve existing basemap and layer caches. Respect `MAP_ALTERNATE_BASEMAPS_ENABLED`, `MAP_OPERATIONAL_LAYERS_ENABLED`, and individual layer flags.
4. Reuse an in-flight layer load if the user enables that layer during preloading. Never add the same layer twice.
5. Keep optional preload errors local to the affected layer. They must not restore the startup spinner or hide a usable map.

## 7. Verify Each Increment

Files: new `test/ui/esrimap/esrimap_viewport_test.dart`; relevant existing Esri tests.

1. Test the extracted viewport with a fake stateful map at `320 x 568` and `430 x 932`. Verify no native-child creation on the first frame and one creation after the next frame.
2. Verify the fake map receives tight viewport constraints. Switch Home, Map, Home, then Map and confirm the same child state remains mounted.
3. Verify loading is hidden on Home, visible on an unready Map tab, and removed when ready. Verify the error overlay and retry keep the same map child.
4. Verify Reload is disabled while retry is pending. Dispose before the post-frame mount and confirm no map child is created. Use fake callbacks; do not require the native SDK for viewport tests.
5. After each implementation section, run `flutter analyze lib/ui/esrimap lib/core/services/esri_map_services` and the relevant tests. Before handoff, run `flutter test`.
6. On Android and iOS phones, test cold launch on Home, immediate Map opening, direct Map launch, repeated tab switches, keyboard opening, and background/resume. Confirm no startup size jump or camera reset.
7. Test slow and unavailable networks, basemap failure, the 20-second timeout, repeated Reload taps, and removal during loading. Confirm error feedback, one retry at a time, native-view retention, and listener cleanup.
8. Record time to first usable map before and after the change. Also check first activation of an optional layer. Treat viewport stability and startup speed as separate results.

## Implementation Plan

Follow these steps in order. Keep the existing stateful screen; add only the viewport widget and the tests described below.

1. **Establish the baseline.** Confirm `dev-esri-map` at `721072906`. Run `flutter pub get --enforce-lockfile`, then `flutter test test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`. Record existing failures and phone startup timing before changes.
2. **Create the viewport (section 1).** Add `lib/ui/esrimap/esri_map_widgets/esrimap_viewport.dart`. Define `EsriMapViewport` with `WidgetBuilder mapBuilder`, `bool isLoading`, `String? errorMessage`, `VoidCallback onRetry`, `bool isRetryPending`, and `bool isActiveTab`. Reserve tight bounds with an expanding stack. Mount the map after one post-frame callback and retain it thereafter. Put loading and error overlays above it.
3. **Test the viewport immediately.** Add `test/ui/esrimap/esrimap_viewport_test.dart`. Use a stateful fake map to count creations, record constraints, and compare state identity. Test both specified screen sizes, first-frame deferral, tab switches, loading, errors, repeated retry taps, and disposal before deferred mounting. Use explicit frame pumps rather than `pumpAndSettle` while the spinner runs.
4. **Wire the viewport into `EsriMap.build` (section 1).** Import the new widget. Replace the map's `Column`/`Expanded` wrapper with `Positioned.fill`; set the scene `IndexedStack` to `StackFit.expand`. Keep the existing semantics and pointer listener around `ArcGISMapView`. Remove the branch that replaces the native view with an error screen. Preserve the surrounding controls and panels.
5. **Make construction repeat-safe (section 2).** Replace `_mapReadyCompleter` with `_viewReady`, `_mapCreated`, and `_mapAttached`. Store one configuration future and clear it in `finally`. Keep `_fetchConfigThenInit()` in `initState`. Build and configure a local map before assigning `_map`; guard subsequent construction with `_mapCreated`.
6. **Attach once in either initialization order (section 2).** Make `_onMapViewReady()` synchronous. Call `_attachMapIfReady()` from it and from `_initMap()`. Require a live screen, a ready view, a constructed map, and no previous attachment. Register authentication and SDK listeners before assigning `arcGISMap`. Configure overlays and location once; set `_mapAttached` before asynchronous loading starts.
7. **Guard native actions (sections 2 and 3).** Add attachment checks to map taps, pointer handling, camera movement, basemap changes, layer toggles, and controller-dependent build helpers. Disable controls and block map pointer input during initial loading or startup error feedback. Prevent callbacks from bypassing those guards.
8. **Implement initial readiness (section 3).** Add `_initialMapReady` and nullable `_startupError`; replace every `_hasNetworkError` check. Store draw-status, geo-model-error, and layer-view subscriptions. Load the map, selected basemap, and required base layers through one stored startup future. After loads and SDK events, call `_checkInitialMapReady()`. Read current load statuses, `getLayerViewState(layer)`, `geoModelError`, and `drawStatus`. Mark ready once only when all section 3 conditions pass; route required-resource failures to `_startupError`.
9. **Connect visibility and the timeout (section 3).** Observe `BottomNavigationBarProvider` in `didChangeDependencies` and register one tab-change listener. Compare `currentIndex` with `NavigatorConstants.MAP_TAB`; pass the result to the viewport. Add `_syncStartupTimer()` and call it on tab, readiness, error, and retry changes. Run one 20-second timer only while Map is visible and startup is unresolved. Track timeout errors separately so later successful readiness checks can clear them.
10. **Allow configuration retry (section 4).** In `EsriMapConfigService.fetch()`, clear `_pending` when `_doFetch()` fails and propagate the failure. Preserve local asset loading and the background remote refresh. Add `test/core/services/esrimap_config_service_test.dart`: fail the first asset load, succeed on the next fetch, and verify concurrent fetches share one pending attempt.
11. **Implement retained-map retry (section 4).** Add `_retryStartup()` and one stored retry future. Clear the startup error and disable Reload until that future finishes. Before map creation, reuse configuration initialization. Afterwards, call `retryLoad()` only on failed required resources and reuse loads already pending. For drawing timeouts, rerun readiness observation and restart the visible timer. Keep the map, controller, camera, overlays, and subscriptions.
12. **Complete lifecycle cleanup (section 5).** Store the location subscription. Set `_isDisposed` first in `dispose`; remove the navigation listener, cancel all screen-owned subscriptions and timers, and stop any started location source. Check `mounted` and `_isDisposed` before native access and after relevant awaits, including location start/fallback and retry completion. If location start completes after disposal, stop that source. Retain existing controller cleanup and let the native view dispose its bound controller.
13. **Defer and share optional loads (section 6).** Move both preload calls out of `_onMapViewReady()`. Start them once after initial readiness, guarded by `_optionalPreloadsStarted`. Apply the master and individual feature flags. Share layer construction/loading futures between `_preloadHeavyLayers()` and `_toggleLayer()`; cache and add each layer once. Keep optional failures local.
14. **Verify each completed section (section 7).** Run `flutter analyze lib/ui/esrimap lib/core/services/esri_map_services` and the relevant tests after each section. Rerun viewport tests after integrating loading, retry, and visibility. Run the configuration retry test after section 4. Resolve new failures before proceeding; run `flutter test` after all changes.
15. **Verify native behavior on phones (section 7).** On Android and iOS, run every startup, tab-switch, keyboard, background/resume, network-failure, timeout, retry, and disposal case listed above. Check both configuration-before-view and view-before-configuration startup orders. Confirm one native view, no size jump, no camera reset, and no callbacks after disposal.
16. **Record the outcome.** Add verification results below this plan: device/OS, scenario, pass/fail, startup timing before/after, and first optional-layer activation time. Record unresolved failures explicitly. Check every completion criterion before marking implementation complete.

## Completion Criteria

- One native map view and controller per mounted Esri screen.
- Initial mount uses the available viewport dimensions.
- Loading feedback reflects initial basemap readiness and ends on success or failure.
- Tab switches and Reload preserve the map and camera.
- Callbacks and location tracking stop when the screen is disposed.
- Relevant automated checks pass; phone results are recorded before claiming native stabilization.
