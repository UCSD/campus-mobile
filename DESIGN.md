# Esri Map Stabilization

Status: implementation and available automated/emulator checks are complete; the Step 16 outcome is recorded below. Steps 1–15 are merged, with Step 15 explicitly recording deferred physical validation. The user authorized autonomous PR creation and merge into `dev-esri-map`, and explicitly deferred physical Android/iOS validation and startup timings. Native stabilization and startup-speed improvement are not claimed.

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
5. In `EsriMap.build`, replace the map's `Column` and `Expanded` wrapper with `Positioned.fill` directly beneath the enclosing `Stack`, with `Semantics` inside it. Set the inner scene `IndexedStack` to `StackFit.expand`.
6. Preserve the existing map semantics, tap listener, search controls, and panels. Use the enclosing layout constraints; do not calculate map dimensions from the full screen size.

## 2. Initialize and Attach Once

File: `lib/ui/esrimap/esrimap.dart`.

1. Keep `_fetchConfigThenInit()` in `initState` so configuration loading begins on Home.
2. Replace `_mapReadyCompleter` with explicit `_viewReady`, `_mapCreated`, and `_mapAttached` flags, initially `false`.
3. Guard configuration initialization with one stored in-flight future. Reuse it while pending; clear it in `finally` so a failed attempt can be retried.
4. In `_initMap`, return if `_mapCreated` is true. Create only the default basemap; defer alternate basemap construction to section 6. Construct and configure the map in a local variable. Assign the existing `late final _map` only after construction succeeds; then set `_mapCreated`.
5. Make `_onMapViewReady` synchronous. Check `mounted`, set `_viewReady`, and call a new `_attachMapIfReady()` method.
6. Also call `_attachMapIfReady()` after map construction. Return unless mounted, both prerequisites are ready, and `_mapAttached` is false. This handles either initialization order.
7. In that method, install authentication and event listeners, then configure overlays and location display. Set `_mapAttached` immediately before assigning `_mapViewController.arcGISMap`, which starts SDK loading automatically. Start location tracking after assignment succeeds. If setup or assignment throws, cancel new subscriptions, clear `_mapAttached`, and report a startup error so attachment can be retried.
8. Guard user actions and controller-dependent build helpers until `_mapAttached`. Initialization may access the constructed `_map` and ready controller to perform attachment. Block map gestures, search actions that move the camera, and layer controls until initial readiness or while startup error feedback is shown.

## 3. Track Initial Loading and Failure

File: `lib/ui/esrimap/esrimap.dart`.

1. Add `_initialMapReady = false`. Replace `_hasNetworkError` with nullable `_startupError`; update its existing UI checks to use `_startupError != null`. Keep startup readiness separate from view creation.
2. Subscribe to `onDrawStatusChanged`, `onGeoModelErrorChanged`, and `onLayerViewStateChanged` during attachment. Store each subscription for cleanup.
3. Load `_map`, the default basemap, and its base layers. These base layers are the required startup resources. Reuse load futures while pending; clear stored attempts when they settle. Report each failure immediately, without waiting for other pending loads. Optional basemaps and layers must not block startup.
4. After each load or relevant SDK event, check readiness: the map, basemap, and required base layers have `LoadStatus.loaded`; each required layer's non-null view state contains `LayerViewStatus.active`, does not contain `error`, and has no error unless associated with `warning`; the geo-model error is null; and `drawStatus == DrawStatus.completed`. Accept `active` plus `warning` as degraded but usable, including its associated `LayerViewState.error`; record warning diagnostics instead of treating them as startup failures. Treat required layer-view `error` status or an error without `warning` as startup failures, not only metadata-load failures. Confirm that partial content is acceptable during phone testing.
5. Check current SDK state as well as events. A completion event may arrive before the load future returns.
6. When those checks pass, set `_initialMapReady = true` once and clear startup feedback. After that, startup callbacks and load completions must not change startup readiness or errors. Keep viewpoint and location listeners active. Do not show the startup spinner again during panning, zooming, or normal tab switches.
7. Pass loading to the viewport only when the Map tab is active, initial readiness is false, and no startup error exists. Keep a non-visual `Semantics` live region labeled `Loading map` over the retained map; do not paint a startup spinner. This replaces the centered indicator at the user's request during Step 8 phone review. Readiness and action guards remain independent of the indicator's visibility.
8. Disable map actions until initial readiness or while startup error feedback is visible. Render an error and `Reload` button above the retained map on failure.
9. Add one 20-second startup wait timer while Map is selected and the app is resumed. Observe tab and app-lifecycle changes; initialize from `WidgetsBinding.instance.lifecycleState` and synchronize the timer immediately after observer registration. Treat null as not resumed until a lifecycle notification arrives. Cancel the timer when ready, failed, hidden, backgrounded, or disposed. Start a fresh wait when visibility returns; do not restart a running timer on SDK progress events. On expiry, show `Map is taking longer than expected. Try again.` Let later successful SDK events clear this timeout error. Confirm the duration during phone testing.

## 4. Retry Without Recreating the Native View

Files: `lib/ui/esrimap/esrimap.dart`; `lib/core/services/esri_map_services/esrimap_config_service.dart`; `lib/core/services/esri_map_services/esrimap_basemap_factory.dart`.

1. Replace the current error branch that removes `ArcGISMapView` with the viewport's error overlay.
2. Add one retry method. Ignore repeated taps while a retry is pending; disable `Reload` during that attempt.
3. If configuration failed before map creation, rerun configuration initialization. In the config service, clear `_pending` when its fetch fails. Also call `rootBundle.evict(ASSET_FALLBACK_PATH)` on asset load or parse failure; `loadString()` caches failed futures, so clearing `_pending` alone cannot recover.
4. If the map already exists, retain `_map`, `_mapViewController`, and overlays. If attachment failed, rerun `_attachMapIfReady()` first. Otherwise retain subscriptions and call `retryLoad()` on the failed map, basemap, or required base layers. Remove `_setupPersistentRetry()` and its calls from the basemap factory; Reload owns startup retries, and optional resources retry on user activation.
5. If loading is still pending, reuse the pending attempt. For a drawing timeout with loaded resources, resume readiness observation and restart the visible wait timer; do not reconstruct the map.
6. Clear the startup error when the retry begins. Reuse the readiness checks from section 3. Do not reset the camera or assign `late final _map` again.
7. Keep the retry wait separate from the underlying SDK load future. Release retry-pending on readiness, failure, or the visible wait timeout, even if a load remains pending. Keep that load future for reuse so Reload becomes available without starting duplicate loads.
8. `retryLoad()` does not reload already-loaded objects. For rendering errors in loaded resources, Reload can only resume observation and the visible wait; explain in error feedback that rendering recovery is unavailable in this implementation. Report a persisting rendering error rather than disguising it as a metadata retry or timeout. Any explicit rendering-recovery operation must be supported by the SDK and validated on Android and iOS while retaining the native view, map, and camera before enabling it; otherwise record this recovery limitation.

## 5. Clean Up Callbacks and Location Tracking

File: `lib/ui/esrimap/esrimap.dart`.

1. Store the existing `locationDisplay.onLocationChanged` subscription instead of discarding it.
2. Return when `!mounted || _isDisposed` before native-controller access or `setState` in SDK callbacks. Check again after every startup, location, retry, or preload `await`.
3. In `dispose`, set the existing `_isDisposed` flag first. Remove the navigation listener and app-lifecycle observer. Cancel location, viewpoint, draw-status, geo-model-error, and layer-view subscriptions. Cancel the startup timer and existing timers; complete any retry wait without updating disposed state. Track screen-owned SDK loadables before starting explicit or attachment-triggered loads, including the map, basemaps, layers, portal items, and temporary construction maps. Call `cancelLoad()` on pending owned resources during disposal and remove settled loads from tracking. Handle cancellation completions without updating disposed state; prevent construction from starting another load after disposal. Do not cancel shared configuration work or loads during ordinary tab switches.
4. Capture each location source and its original `start()` future before applying a timeout. Stop replaced and active sources during cleanup. On late start completion, stop the captured source if the screen is disposed or that source was replaced. Cleanup may stop captured sources after disposal without touching the controller or widget state. Handle stop failures without updating disposed state.
5. Keep the existing text, focus, and sheet-controller cleanup. Let the ArcGIS view dispose its bound native controller; do not dispose it a second time.

## 6. Defer Optional Preloads

File: `lib/ui/esrimap/esrimap.dart`.

1. Remove `_preloadAlternateBasemaps()` and `_preloadHeavyLayers()` from `_onMapViewReady`.
2. Add `_optionalPreloadsStarted = false`. Construct and preload eligible alternate basemaps once after `_initialMapReady` becomes true. Share cached construction with `_switchBasemap()` if the user selects one first. Start heavy-layer preloads at the same point.
3. Preserve existing basemap and layer caches. Respect `MAP_ALTERNATE_BASEMAPS_ENABLED`, `MAP_OPERATIONAL_LAYERS_ENABLED`, and individual layer flags.
4. Reuse an in-flight layer load if the user enables that layer during preloading. Never add the same layer twice.
5. Keep optional construction and preload errors local to the affected basemap or layer; continue other preloads. Clear failed in-flight cache entries so later user activation can retry; keep successfully created instances and retry failed metadata loads with `retryLoad()`. Load an alternate basemap successfully before assigning `_map.basemap`; retain the current basemap if it fails. Optional failures must not restore the startup spinner or hide a usable map.
6. Give every basemap selection a monotonically increasing request token, including reselecting the displayed basemap before returning early. After awaits, require a live screen and the latest token before assigning the basemap, updating the selected type, or showing selection errors. Shared load futures must not let an older selection overwrite a newer one.
7. Make `_buildLayerInstances()` propagate portal and temporary-map load failures instead of falling through to nullable construction. Reject empty or null-containing operational-layer results; cache only valid construction and clear failed in-flight entries so activation can retry. This does not reject intentionally empty style-based basemap configuration.

## 7. Verify Each Increment

Files: new `test/ui/esrimap/esrimap_viewport_test.dart` and `test/ui/esrimap/esrimap_startup_test.dart`; relevant existing Esri tests.

1. Test the extracted viewport with a fake stateful map at `320 x 568` and `430 x 932`. Verify no native-child creation on the first frame and one creation after the next frame.
2. Verify the fake map receives tight viewport constraints. Include the integrated `Stack`/`Positioned.fill`/`Semantics` wrapper and assert no parent-data exception. Switch Home, Map, Home, then Map and confirm the same child state remains mounted.
3. Verify loading semantics are absent on Home, present on an unready Map tab without a visible startup spinner, and removed when ready. Verify the error overlay and retry keep the same map child.
4. Verify Reload is disabled while retry is pending. Dispose before the post-frame mount and confirm no map child is created. Use fake callbacks; do not require the native SDK for viewport tests.
5. After each implementation section, run `flutter analyze lib/ui/esrimap lib/core/services/esri_map_services` and the relevant tests. Before handoff, run `flutter test`.
6. On Android and iOS phones, test cold launch on Home, immediate Map opening, direct Map launch, repeated tab switches, keyboard opening, and background/resume. Confirm no startup size jump or camera reset.
7. Test slow and unavailable networks, basemap failure, the 20-second timeout, repeated Reload taps, and removal during loading. Use a test proxy or controlled endpoint to delay/fail metadata separately from tile/style requests after metadata succeeds, and restore connectivity to check recovery. Use debug-only gates to delay configuration or view readiness independently and force both attachment orders; inject one attachment failure. Record the exact setup with each phone result. Confirm error feedback, one retry at a time, native-view retention, pending-load cancellation, and listener cleanup. Exercise `active` plus `warning` with partial content and loaded-resource rendering failure; record the warning policy and rendering-recovery outcome or limitation.
8. Record time to first usable map before and after the change. Also check first activation of an optional layer. Treat viewport stability and startup speed as separate results.
9. Verify Reload becomes available after timeout with a still-pending load, background time does not trigger a startup timeout, and optional failures after readiness do not hide the map. Verify attachment retry does not duplicate listeners and late location starts are stopped after disposal. Confirm the basemap factory no longer schedules autonomous retries.
10. Add controlled-event startup tests with minimal injectable load, attachment, and SDK-state callbacks, controlled futures, and fake time; do not require the native SDK. Cover both attachment orders and listener-before-assignment ordering, completion events before load futures, warning versus error readiness, immediate failure, retry deduplication with still-pending loads, current lifecycle initialization and tab/background timeout behavior, out-of-order basemap selections including reselecting the displayed basemap, construction failure followed by successful retry, and disposal during portal/temporary-map loads. Verify one successful attachment, subscription cleanup, pending-load cancellation, no new loads or state updates after disposal, and late location cleanup. Verify loaded-resource rendering errors are not reported as recovered by `retryLoad()`.

## Implementation Plan

Follow these steps in order. Keep the existing stateful screen; add only the viewport widget and the tests described below.

1. **DONE - Establish the baseline.** Confirm `dev-esri-map` at `721072906`. Run `flutter pub get --enforce-lockfile`, then `flutter test test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`. Record existing failures and phone startup timing before changes.
2. **DONE - Create the viewport (section 1).** Add `lib/ui/esrimap/esri_map_widgets/esrimap_viewport.dart`. Define `EsriMapViewport` with `WidgetBuilder mapBuilder`, `bool isLoading`, `String? errorMessage`, `VoidCallback onRetry`, `bool isRetryPending`, and `bool isActiveTab`. Reserve tight bounds with an expanding stack. Mount the map after one post-frame callback and retain it thereafter. Put loading and error overlays above it.
3. **DONE - Test the viewport immediately.** Add `test/ui/esrimap/esrimap_viewport_test.dart`. Use a stateful fake map to count creations, record constraints, and compare state identity. Test both specified screen sizes, first-frame deferral, tab switches, loading, errors, repeated retry taps, and disposal before deferred mounting. Use explicit frame pumps rather than `pumpAndSettle` while the spinner runs.
4. **DONE - Wire the viewport into `EsriMap.build` (section 1).** Import the new widget. Replace the map's `Column`/`Expanded` wrapper with `Positioned.fill` directly beneath `Stack`, with the existing `Semantics` inside it; set the scene `IndexedStack` to `StackFit.expand`. Keep the existing semantics and pointer listener around `ArcGISMapView`. Remove the branch that replaces the native view with an error screen. Preserve the surrounding controls and panels.
5. **DONE - Make construction repeat-safe (section 2).** Replace `_mapReadyCompleter` with `_viewReady`, `_mapCreated`, and `_mapAttached`. Store one configuration future and clear it in `finally`. Keep `_fetchConfigThenInit()` in `initState`. Create only the default basemap, then build and configure a local map before assigning `_map`; guard subsequent construction with `_mapCreated`.
6. **DONE - Attach once in either initialization order (section 2).** Make `_onMapViewReady()` synchronous. Call `_attachMapIfReady()` from it and from `_initMap()`. Require a live screen, a ready view, a constructed map, and no previous attachment. Register authentication and listeners; configure overlays and location display. Set `_mapAttached` before assigning `arcGISMap`, which starts loading. Start location afterwards. On synchronous failure, cancel new subscriptions, clear the flag, and report the error.
7. **DONE - Guard native actions (sections 2 and 3).** Add attachment checks to map taps, pointer handling, camera movement, basemap changes, layer toggles, and controller-dependent build helpers. Disable controls and block map pointer input during initial loading or startup error feedback. Prevent callbacks from bypassing those guards.
8. **DONE - Implement initial readiness (section 3).** Add `_initialMapReady` and nullable `_startupError`; replace every `_hasNetworkError` check. Store draw-status, geo-model-error, and layer-view subscriptions. Load the map, default basemap, and required base layers; reuse pending futures and clear settled attempts. After loads and SDK events, call `_checkInitialMapReady()` using section 3's exact conditions. Report required-resource failures immediately. Once ready, clear feedback and ignore further startup-state updates.
9. **DONE - Connect visibility and the timeout (section 3).** Observe `BottomNavigationBarProvider` in `didChangeDependencies`; replace its listener only if the provider instance changes. Compare `currentIndex` with `NavigatorConstants.MAP_TAB`. Register a `WidgetsBindingObserver` for app lifecycle and immediately read `WidgetsBinding.instance.lifecycleState`, using section 3's null-state policy. Add `_syncStartupTimer()` and call it immediately and on tab, lifecycle, readiness, error, and retry changes. Run one 20-second timer while Map is selected, the app is resumed, and startup is unresolved. Preserve a running timer across progress events. Track timeout errors separately for later recovery.
10. **DONE - Allow configuration retry (section 4).** Clear `_pending` when `_doFetch()` fails and evict the failed asset cache entry before propagating the error. Preserve local loading and background remote refresh. Add `test/core/services/esrimap_config_service_test.dart`: fail the first asset read, verify a second read succeeds, and verify concurrent fetches share one attempt. Stub background HTTP requests and evict the test asset cache during teardown.
11. **DONE - Implement retained-map retry (section 4).** Remove `_setupPersistentRetry()` and its calls from the basemap factory. Add `_retryStartup()` and a retry wait separate from SDK load futures. Clear the error and disable Reload until readiness, failure, or visible timeout ends that wait. Reuse configuration initialization before map creation; retry attachment if needed. Call `retryLoad()` only on failed required resources and reuse pending loads. For drawing timeouts, resume observation and restart the visible timer. Follow section 4's rendering-error limitation and validation requirement. Preserve the map and camera.
12. **DONE - Complete lifecycle cleanup (section 5).** Store the location subscription. Set `_isDisposed` first in `dispose`; remove navigation and lifecycle observers, cancel subscriptions and timers, finish retry waits, and cancel tracked pending screen-owned SDK loads, including portal items and temporary construction maps. Check `mounted` and `_isDisposed` before native access and after relevant awaits. Retain original location start futures; stop replaced and active sources, including after late completion. Cleanup must not touch disposed state or controllers. Let the native view dispose its bound controller.
13. **DONE - Defer and share optional loads (section 6).** Move both preload calls out of `_onMapViewReady()`. Construct and preload eligible alternate basemaps and heavy layers once after initial readiness. Apply feature flags. Share cached basemaps with `_switchBasemap()` and layer construction/loading futures with `_toggleLayer()`; add each layer once. Switch basemaps only after loading succeeds and the selection token is still current. Propagate construction failures and reject invalid operational-layer results before caching. Clear failed in-flight entries, retry failed metadata on activation, and keep optional failures local.
14. **DONE - Verify each completed section (section 7).** Run `flutter analyze lib/ui/esrimap lib/core/services/esri_map_services` and the relevant tests after each section. Rerun viewport tests after integrating loading, retry, and visibility. Add and run section 7's controlled-event startup tests alongside the affected sections. Run the configuration retry test after section 4. Resolve new failures before proceeding; run `flutter test` after all changes.
15. **DONE (physical validation DEFERRED) - Verify native behavior on phones (section 7).** On Android and iOS, run every scenario in section 7, including still-pending loads after timeout, attachment retry, optional failures after readiness, and late location starts. Check both configuration-before-view and view-before-configuration startup orders. Confirm one native view, no size jump, no camera reset, and no screen callbacks or autonomous layer retries after disposal.
16. **DONE (timings DEFERRED) - Record the outcome.** Add verification results below this plan: device/OS, scenario, pass/fail, startup timing before/after, and first optional-layer activation time. Record unresolved failures explicitly. Check every completion criterion before marking implementation complete.

## Baseline Verification (Step 1)

Recorded on 2026-11-29. Automated baseline checks passed. The user merged the baseline report and authorized continuation with phone startup timing still pending.

- Integration branch: `dev-esri-map` (used as `main` for the execution protocol, per user instruction).
- Verification branch: `step-01-esri-map-baseline`, created from `dev-esri-map` at `2bad13f108d3ec9bc88f8e66489056d522537d80`.
- Confirmed baseline commit: `7210729064a2f996a15a3ea8190df6f35110037f`. The three subsequent commits change only `DESIGN.md`; application code and tests match that baseline.
- Environment: Windows 10.0.26300.9974, Flutter 3.44.6 stable (framework `ee80f08bbf`), Dart 3.12.2, ArcGIS Maps 300.0.0+4935 from the lockfile.
- `flutter pub get --enforce-lockfile`: passed (exit code 0); `pubspec.lock` unchanged.
- `flutter test test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`: passed (exit code 0), 12 tests passed, no existing failures observed in this suite.
- `flutter devices`: initially Windows, Chrome, and Edge detected; subsequently the user started `emulator-5554`, Android 17 (API 37), `sdk_gphone64_x86_64`. No physical Android or iOS phone connected. Device/OS, network, launch scenario, and time to first usable map remain outstanding for native verification.
- Supplemental emulator smoke check: `flutter run -d emulator-5554 --no-pub` built, installed, and launched the unchanged baseline app in debug mode. This check did not measure time to first usable map. Firebase installation/messaging errors and a Classes Card `RangeError` appeared in the baseline logs; these are outside the viewport change.
- Step 1 introduces no new application behavior. The user approved applying the five-failing-tests requirement from Step 2. No application code or tests were changed for this verification.
- Human review completed: baseline report merged in `c6802b04e` (PR #2407), and the user explicitly instructed `continue`. Step 1 is marked DONE; phone timing remains pending and native stabilization is not claimed.

## Viewport Verification (Step 3)

Verification branch: `step-03-esri-map-viewport-tests`, created from `dev-esri-map` at `18f6ff4a0` after Step 2's merge and cleanup.

The five tests in `test/ui/esrimap/esrimap_viewport_test.dart` were added during Step 2 to follow the execution protocol. All five failed individually against the baseline layout scaffold before the viewport behavior was implemented. Step 3's coverage audit confirms:

- First-frame bounds are reserved without map-child creation at `320 x 568` and `430 x 932`; the next explicit frame creates one child, and later frames retain it.
- The stateful fake map receives tight local viewport constraints inside the `Stack` / `Positioned.fill` / `Semantics` wrapper. Home, Map, Home, Map transitions and a viewport resize preserve the same state without disposal or parent-data exceptions.
- Loading feedback is hidden on Home, centered and labeled `Loading map` on an unready Map tab, and removed when loading ends without replacing the map child.
- Error feedback takes precedence over loading; Reload invokes a fake callback, is disabled while retry is pending, ignores repeated pending taps, and becomes available afterwards. Error changes and retries preserve map-child state.
- Removing the viewport before the deferred frame creates no map child and raises no callback exception. A subsequent fresh viewport still mounts normally.

Verification results on the merged Step 2 implementation:

- `flutter test --no-pub test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`: passed, 17 tests, exit code 0.
- `flutter test --no-pub`: passed, 115 tests, exit code 0.
- `flutter analyze --no-pub lib/ui/esrimap/esri_map_widgets/esrimap_viewport.dart test/ui/esrimap/esrimap_viewport_test.dart`: passed, no issues, exit code 0.
- `flutter analyze --no-pub lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, 19 existing diagnostics (7 warnings and 12 informational diagnostics), all in unchanged files.
- Viewport tests use a stateful fake and explicit frame pumps, without `pumpAndSettle` or the native SDK. Application code and tests are unchanged in this verification branch. Native screen integration and phone verification remain pending.

The user approved verifying and documenting Step 3 without adding forced failures against already-implemented behavior. The report was merged in `684935249` (PR #2409), and the user explicitly instructed `continue`. Step 3 is marked DONE.

## Screen Integration Verification (Step 4)

Verification branch: `step-04-esri-map-viewport-integration`, created from `dev-esri-map` at `01e7445f3` after Step 3's merge and cleanup. The user merged Step 4 in `1b21cf91a` (PR #2410) and explicitly instructed `continue`. Step 4 is marked DONE; cleanup was pushed in `4d38e6a08`.

- Tests-first commit: `5e4a42820`. Five new integration tests define the expected production map-slot behavior. All five failed individually before viewport integration; the existing five viewport tests continued to pass against the extracted baseline layout in `e20454824`.
- Implementation commit: `e8c0d8fca`. `EsriMap.build` uses the testable `buildEsriMapViewport` layout: `Positioned.fill`, existing semantics, retained `EsriMapViewport`, and an expanding scene `IndexedStack`. The existing error message and Reload callback now use the viewport overlay. Controller callbacks, scene widgets, surrounding controls, and panels are preserved.
- The five integration tests cover deferred mounting at both specified screen sizes below app chrome, tight map and scene bounds, mounting behind an initial error and retention during Reload, state retention across tab changes and keyboard resizing, and preserved semantics/pointer callbacks with controls and panels above feedback. They exercise the production layout helper with a stateful fake map and explicit frame pumps.
- `flutter test --no-pub test/ui/esrimap/esrimap_viewport_test.dart`: passed, 10 tests, exit code 0.
- `flutter test`: passed, 120 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_viewport_test.dart`: passed, no issues, exit code 0.
- `flutter analyze lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, the same 19 pre-existing diagnostics (7 warnings and 12 informational diagnostics); no new diagnostics.
- Supplemental smoke check: `flutter run -d emulator-5554 --no-pub` built, installed, and launched the debug app on Android 17 / API 37 (`sdk_gphone64_x86_64`). Firebase installation/messaging errors and backend HTTP 500 responses appeared in the logs. This is a build/launch check; native viewport retention, phone scenarios, and startup timing are not verified by it.
- Readiness and retry-pending flags remain false in this increment; later implementation steps connect their state and replace the existing Reload callback. Physical Android/iOS verification and time to first usable map remain pending.

## Repeat-safe Construction Verification (Step 5)

Implementation branch: `step-05-esri-map-repeat-safe-construction`, created from `dev-esri-map` at `4d38e6a08` after Step 4's merge and cleanup. The user merged Step 5 in `43e353696` (PR #2411) and explicitly instructed `continue`. Step 5 is marked DONE; cleanup was pushed in `d8dac8a8d`.

- Tests-first commit: `e0e133406`, adding five tests in `test/ui/esrimap/esrimap_startup_test.dart`. The first run failed to compile because the injection seam did not exist. After extracting the existing initialization logic in `60d9acb77`, all five tests ran and failed against baseline behavior; all 10 viewport tests still passed.
- `EsriMapInitialization` is a small mixin in the existing `esrimap.dart`, shared by the stateful screen and the SDK-free test probe. It retains screen-owned map/cache state and uses injectable configuration, construction, and state-notification callbacks. It does not create another screen or controller.
- `e785cf372` replaced `_mapReadyCompleter` with explicit view-ready, map-created, and map-attached flags, and one configuration attempt future. The future is stored before invoking callbacks, reused while pending, and cleared in `finally`, including synchronous failures. At this increment, three startup tests passed and the two construction tests still failed.
- `a0ed81afd` guards `_initMap` after successful construction, creates only the default basemap, configures a local map, and publishes the map/cache only after configuration succeeds. The existing campus viewpoint, zoom limits, and extent are preserved. `_fetchConfigThenInit()` still starts in `initState` while Home is open.
- The five tests cover shared pending configuration before view readiness, asynchronous configuration failure followed by retry without an unhandled readiness error, synchronous failure without a stuck attempt, retained map/basemap/user camera after repeated successful startup requests, and retry after construction failure without publishing a partial map or constructing optional basemaps.
- `flutter test --no-pub test/ui/esrimap/esrimap_startup_test.dart test/ui/esrimap/esrimap_viewport_test.dart`: passed, 15 tests, exit code 0.
- `flutter test --no-pub`: passed, 125 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_startup_test.dart test/ui/esrimap/esrimap_viewport_test.dart`: passed, no issues, exit code 0.
- `flutter analyze --no-pub lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, the same 19 pre-existing diagnostics (7 warnings and 12 informational diagnostics); no new diagnostics. Formatting and final diff checks passed.
- Staged behavior: `_onMapViewReady` temporarily awaits the configuration attempt and records successful map assignment. Step 6 implements attachment from both initialization orders and attachment-failure recovery. The real configuration service's failed asset-cache recovery remains Step 10; these tests inject configuration failures rather than claim that recovery is implemented. Only the default basemap is cached now; deferred optional construction and activation remain Step 13. Native phone scenarios and startup timing remain pending.

## Attachment Verification (Step 6)

Implementation branch: `step-06-esri-map-attach-once`, created from `dev-esri-map` at `d8dac8a8d` after Step 5's merge and cleanup. The user merged Step 6 in `ea544f936` (PR #2412) and explicitly instructed `continue`. Step 6 is marked DONE; cleanup was pushed in `9e7779714`.

- Tests-first commit: `3205b0974`, adding five attachment tests to `test/ui/esrimap/esrimap_startup_test.dart`. The initial run failed to compile because the view-ready injection seam did not exist. After extracting the current attachment callbacks in `f35af0f74`, all five new tests ran and failed; the five construction tests and all 10 viewport tests still passed.
- `fe085c72d` made `_onMapViewReady()` synchronous and added `_attachMapIfReady()` calls from view readiness and `_initMap()`, including the retained-map path. Attachment requires a live screen, a ready view, a constructed map, and no successful or in-progress attachment. The in-progress guard handles reentrant setup callbacks. At this increment, three attachment tests passed and the two failure-recovery tests still failed.
- Authentication and the existing location/viewpoint listeners are registered before controller, overlay, and location-display setup. `_mapAttached` is set immediately before `arcGISMap` assignment so synchronous SDK events see the correct flag. Location starts only after successful assignment. The existing controller, map, overlays, and camera are retained.
- `6e642f3e5` added rollback for synchronous authentication, listener-registration, view-configuration, and assignment failures. Each newly registered subscription is tracked immediately, cancelled on failure, and removed from the owned list. The attachment flag is cleared and the existing error overlay is activated. Subscription cancellation errors are logged without preventing remaining cleanup. Successful subscriptions are retained and cancelled during disposal, extending the prior viewpoint cleanup to the location listener as required for attachment rollback.
- The five controlled-event tests cover map-before-view ordering, view-before-map attachment before configuration settles, listener-before-assignment ordering and synchronous events, repeated/reentrant callbacks without duplicate attachment, partial-setup rollback, assignment rollback, retained-map/camera retry, and rejection of a view-ready notification on a removed screen. Final review strengthened the setup-failure test to retry through initialization, exercising the existing Reload path.
- `flutter test --no-pub test/ui/esrimap/esrimap_startup_test.dart test/ui/esrimap/esrimap_viewport_test.dart`: passed, 20 tests, exit code 0. The final strengthened startup test file was rerun: all 10 tests passed.
- `flutter test --no-pub`: passed, 130 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_startup_test.dart test/ui/esrimap/esrimap_viewport_test.dart`: passed, no issues, exit code 0. The final startup test file also analyzes cleanly.
- `flutter analyze --no-pub lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, the same 19 pre-existing diagnostics (7 warnings and 12 informational diagnostics); no new diagnostics. Formatting and final diff checks passed.
- Staged behavior: native-action guards remain Step 7; required-resource subscriptions/readiness remain Step 8; full retry handling remains Step 11; complete callback, pending-load, and location-source cleanup remains Step 12. Existing optional preloads still start after attachment; Step 13 defers them until initial readiness. Physical Android/iOS scenarios and startup timing remain pending; these SDK-free tests do not establish native stabilization.

## Native-action Guard Verification (Step 7)

Implementation branch: `step-07-esri-map-native-action-guards`, created from `dev-esri-map` at `9e7779714` after Step 6's merge and cleanup. The user merged Step 7 in `03755a7ac` (PR #2413) and explicitly instructed `continue`. Step 7 is marked DONE; cleanup was pushed in `057ce1c14`.

- Tests-first commit: `a5450fc11`, adding three controlled-callback unit tests and two widget tests. After exposing the unguarded baseline seams in `584885fe8`, all five new tests ran and failed for the expected behaviors; all 20 earlier startup/viewport tests passed. No guard implementation preceded the tests commit.
- `e664fdd36` requires a live, attached screen for controller reads and additionally requires completed startup with no startup error for user actions. The shared guards inspect current state at invocation, including callbacks captured earlier. All 13 startup tests passed at this increment.
- `a73d2a499` blocks map pointer input with a retained `AbsorbPointer` wrapper. `buildEsriMapControls` uses `Semantics`, `ExcludeFocus`, and `AbsorbPointer` to reject pointer taps, existing/new keyboard focus, and semantic tap actions while retaining labels and control state. All 25 startup/viewport tests passed. The control test was strengthened to request focus programmatically and corrected to dispose its semantics handle before end-of-test verification.
- `578f0b92b` and `6341c5b1c` wire the guards into camera movement, rotation, basemap/scene selection, operational layers, points of interest, transit visibility, map taps, pointer handling, search/pin selection, route results, and AI callbacks. Search, map FABs, and legend controls are disabled during startup; layer/result panels and pin accessibility targets are suppressed while actions are blocked. Attachment setup remains allowed before the attached flag is set. Attached startup observation and preparation use the attachment guard, so they can still run while user actions are disabled.
- Camera animation dispatch uses the shared action boundary. Identify, search, layer construction/load, GPS, route-solving, animation completion, and captured UI callbacks recheck the current guard before native access or result application. Controller-dependent getters use the shared read boundary; build helpers avoid controller reads before attachment. The existing disposal flag is set first and included in liveness checks.
- Final review in `04241279b` also guards outgoing animated detail controls, location fallback continuations, and portal/temporary-map continuations. The read boundary permits a nullable SDK result as well as a blocked read. No pending-load cancellation or location-source stopping is claimed; those remain Step 12.
- `flutter test --no-pub test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`: passed, 37 tests, exit code 0.
- `flutter test --no-pub`: passed, 135 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_startup_test.dart test/ui/esrimap/esrimap_viewport_test.dart`: passed, no issues, exit code 0.
- `flutter analyze --no-pub lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, 18 pre-existing diagnostics (6 warnings and 12 informational diagnostics), with no new diagnostics. Using `_isDisposed` removes its former unused-field warning. Formatting and final diff checks passed.
- Staged behavior: the real screen's initial-loading gate remains closed, with Map-tab loading feedback and disabled actions, until Step 8 implements SDK readiness detection. The SDK-free probes explicitly provide readiness to verify that actions recover without recreating the map child. This intermediate branch does not yet provide a usable interactive map. Retry-pending, timeout behavior, full lifecycle cleanup, and readiness-triggered optional preloads remain later steps. Physical Android/iOS scenarios and startup timing remain pending; these tests do not establish native stabilization.

## Initial Readiness Verification (Step 8)

Implementation branch: `step-08-esri-map-initial-readiness`, created from `dev-esri-map` at `057ce1c14` after Step 7's merge and cleanup. The user merged Step 8, including its phone-feedback corrections, in `944d188ff` (PR #2414) and explicitly instructed `continue`. Step 8 is marked DONE; cleanup was pushed in `fefec1555`.

- Tests-first commit: `016086f7c`, adding five controlled-resource/readiness tests. The initial run failed to compile because the startup seam did not exist. With the unimplemented seam in `08c139b02`, all five new tests executed and failed; the 25 earlier startup/viewport tests passed. No readiness implementation preceded the tests commit.
- `EsriMapInitialReadiness` lives in the existing `esrimap.dart` and runs in both the stateful screen and the SDK-free probe. It owns `_initialMapReady`, nullable `_startupError`, and required-resource load attempts. `EsriMapInitialLayerState` carries the SDK's status flags and associated error without requiring native SDK objects in tests. Every `_hasNetworkError` check is replaced with startup-error state.
- `2caabfd7f` implements the exact readiness conditions: map, default basemap, and all required base layers loaded; each required layer has a non-null active view state without error status or an unwarned error; no geo-model error; completed drawing. Active plus warning, including an associated error, is accepted and logged once per required layer. Two new readiness tests passed at this increment; the three load-dependent tests remained red.
- `957c31ecc` starts required loads independently after attachment, stores each attempt before invoking the SDK, shares pending attempts by resource identity, and clears settled attempts. Each failure is reported immediately while other resources may remain pending. Successful map/basemap loads trigger a current-state check and discover any newly exposed base layers. Optional layers and basemaps are excluded from the startup barrier. All 30 startup/viewport tests passed after this increment.
- `2771b3f8d` wires actual ArcGIS load/state reads into the shared observer. Draw-status, geo-model-error, and layer-view subscriptions are registered before assignment and tracked in the existing attachment subscription list for rollback/disposal. Current SDK state is checked after successful attachment, relevant events, and load completions, including completion events that precede futures. Initial readiness clears feedback once and enables controls; later startup callbacks/futures cannot restore the spinner or change startup errors. Existing viewpoint and location listeners continue operating. Loading feedback is passed to the viewport only on an active, unready Map tab with no startup error, while pointer gating retains the full startup state.
- Final review strengthened the completion test in `1e20d7291`: an SDK event during an assignment that subsequently throws must not commit readiness. The test failed before `366b72646` added the shared successful-attachment prerequisite. Readiness is deferred during assignment and rechecked immediately after success, preserving synchronous-event ordering and attachment rollback. SDK read failures are caught and reported; removed-screen notifications and late futures skip native reads/state updates.
- The existing failure test was strengthened in `7122170b6` to reproduce repeated metadata/rendering events changing feedback twice on each notification. `d3f63568a` preserves rendering-error feedback until cleared or ready, while distinct failure diagnostics remain immediate. The strengthened test passed afterwards.
- `flutter test --no-pub test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`: passed, 42 tests, exit code 0.
- `flutter test --no-pub`: passed, 140 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_startup_test.dart test/ui/esrimap/esrimap_viewport_test.dart`: passed, no issues, exit code 0.
- `flutter analyze --no-pub lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, the same 18 pre-existing diagnostics (6 warnings and 12 informational diagnostics); no new diagnostics. Formatting and final diff checks passed.
- Staged behavior: visibility/lifecycle observation and the 20-second timeout remain Step 9. Reload still uses configuration initialization; failed native-resource retry and the rendering-recovery limitation remain Step 11. The basemap factory's existing autonomous retries are also removed in Step 11. Pending-load cancellation and location-source stopping remain Step 12; optional preloads still begin after attachment until Step 13 moves them to readiness. Physical Android/iOS scenarios, warning/partial-content acceptance, and startup timing remain pending. These SDK-free checks do not establish native stabilization.

### Phone Review: Blank Map Body (Step 8)

The user tested `step-08-esri-map-initial-readiness` on an iPhone and reported a blank Map body, with the header and bottom navigation visible but no map, controls, or loading feedback. No Flutter/Xcode errors were reported. The user had also observed this on earlier Esri branches. The iPhone model, iOS version, network conditions, launch scenario, and startup timings were not supplied; full phone validation remains pending. This correction addressed Step 8 human feedback before Step 9 began or Step 8 was marked DONE.

- The screen's `Scaffold` supplies loose body constraints. After positioning the map viewport and controls, the empty, non-positioned detail switcher can size the outer `Stack` to `0 x 0`. This produces the missing body without a Flutter exception. Earlier viewport tests used tight outer constraints or omitted that empty detail child, so they did not reproduce this screen layout.
- Tests-first commit `f64ff1c54` adds five SDK-free screen-layout regression tests in `test/ui/esrimap/esrimap_screen_layout_test.dart`. The initial run could not compile until the stack seam existed. `ff8866f48` extracts the unchanged production stack into `buildEsriMapStack`; all five tests then executed and failed with zero-sized viewports before the correction.
- `e256b5ae9` expanded the stack and made four tests pass. The fifth caught the expanded, disabled empty detail panel absorbing Reload taps. `1d59a8a83` instead reserves full body bounds with `SizedBox.expand` around the stack while retaining loose sizing for non-positioned overlays. The production screen uses this shared layout helper; the retained viewport, controller, map, and startup logic are preserved.
- The five tests use the navigation stack's default loose sizing, a nested map `Scaffold`, and the empty detail switcher. They cover both specified phone sizes and deferred mounting, Home-to-Map loading/state retention, visible error feedback and usable Reload, positioned controls, and keyboard/detail transitions without map recreation.
- `flutter test --no-pub test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`: passed, 47 tests, exit code 0.
- `flutter test --no-pub`: passed, 145 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_screen_layout_test.dart`: passed, no issues, exit code 0.
- Scoped production analysis reports the same 18 existing diagnostics (6 warnings, 12 informational), with no new diagnostics. Formatting and final diff checks passed.
- These tests establish the Flutter layout correction. The subsequent phone review below confirmed map rendering on the iPhone.

### Phone Review: Startup Spinner and Map Types (Step 8)

The user confirmed that the map now renders on the iPhone and the centered startup spinner disappears after a few seconds. The user requested hiding that spinner because map content is already visible. The Map types panel opens, but selecting another type does nothing. The user explicitly chose to keep type-selection work in Step 13 instead of bringing it forward into this feedback correction. Step 8 was subsequently merged as recorded above.

- `98f453dac` updates four existing viewport/screen-layout tests and adds one deferred-mounting test. All five changed/new behavior tests failed against the centered-spinner implementation before any production change; the other 13 tests in those files passed.
- `1d4e92932` replaces only the viewport's visible startup indicator with non-visual, live-region loading semantics. Initial readiness, disabled actions during startup, error/Reload feedback, and the retained map are preserved. All 18 viewport/screen-layout tests pass after the correction.
- The lack of type switching is explained by the default-only construction introduced in Step 5: `_switchBasemap()` returns when the requested alternate basemap is absent from `_basemaps`. On-demand construction/loading and selection tokens remain Step 13 by explicit user instruction. This known limitation is not considered fixed in Step 8.
- A temporary, uncommitted diagnostic entry point ran the actual `EsriMap` on `emulator-5554`, Android 17 / API 37 (`sdk_gphone64_x86_64`), with its own Hive directory and no app sign-in. Five-second samples before the spinner change showed readiness initially false, then true with completed drawing, loaded required resources, and both required base layers active. The cache contained only the default basemap. This supports the readiness diagnosis but is not an iPhone result or a precise startup timing.
- `flutter test --no-pub`: passed, 146 tests, exit code 0. Scoped production/test analysis reports the same 18 existing diagnostics (6 warnings, 12 informational), with no new diagnostics. Formatting and final diff checks passed.
- `flutter build apk --debug --no-pub --target-platform android-x64`: passed; the normal app entry point was restored and installed on the emulator after the diagnostic run. Missing local x64 ArcGIS binaries were restored from the matching diagnostic APK. The all-architecture build remains unavailable on this workstation because its arm64 ArcGIS binaries are absent; this is a local SDK installation limitation. No iOS build or phone validation was performed here.
- Updated phone validation remains pending; the centered indicator requirement above now reflects the user's requested behavior.

## Visibility and Timeout Verification (Step 9)

Implementation branch: `step-09-esri-map-visibility-timeout`, created from `dev-esri-map` at `fefec1555` after Step 8's merge and cleanup. The user merged Step 9 in `8feb36dad` (PR #2415) and explicitly instructed `continue`. Step 9 is marked DONE; cleanup was pushed in `8806c8513`.

- Tests-first commit: `299a223f8`, adding five controlled-event widget tests to `test/ui/esrimap/esrimap_startup_test.dart`. The initial run failed to compile because the visibility seam did not exist. With the unimplemented seam in `2087f3cc1`, all five new tests executed and failed; all 36 earlier startup/viewport/layout tests passed. No visibility or timeout implementation preceded the tests commit.
- `89f333b09` adds `EsriMapStartupVisibility` in the existing `esrimap.dart`. It registers a lifecycle observer once and immediately reads the current lifecycle state; null and every non-resumed state prevent a startup wait. Navigation observation replaces its listener only when the provider instance changes. One 20-second timer runs only while Map is selected, the app is resumed, and startup is unresolved without error. Progress and repeated notifications preserve its deadline; leaving Map or backgrounding cancels it, and returning starts a full fresh wait. One new test passed at this increment; four remained red.
- `3eed3c216` tracks timeout feedback separately from required-resource and rendering failures, with the message `Map is taking longer than expected. Try again.` Expiry rechecks current eligibility and leaves SDK load attempts intact. Later exact SDK readiness clears timeout feedback once; metadata/rendering failures replace its timeout classification. Feedback clearing through the existing initialization/Reload path synchronizes the timer without replacing the map or camera. All 41 startup/viewport/layout tests passed at this increment.
- `dc3198e8b` connects the real screen to the shared visibility logic: initialization in `initState`, provider observation in `didChangeDependencies`, synchronization on readiness/error/initialization changes, and idempotent observer/listener/timer removal after setting `_isDisposed`. The timer reads only screen startup state, not native SDK state. The centered startup spinner remains hidden as requested.
- The five tests cover immediate lifecycle initialization, Home/background cancellation and fresh return deadlines, progress without deadline extension, provider replacement and idempotent cleanup, and timeout recovery on later SDK readiness. They also cover retained pending loads, metadata/rendering failures, existing initialization retry, disposal, and late completion without native map/camera replacement.
- `flutter test --no-pub test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart`: passed, 53 tests, exit code 0.
- `flutter test --no-pub`: passed, 151 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_startup_test.dart`: passed, no issues, exit code 0.
- Scoped production/test analysis reports the same 18 existing diagnostics (6 warnings and 12 informational), with no new diagnostics. Formatting and final implementation diff checks passed.
- Staged behavior: failed configuration asset-cache recovery remains Step 10; retained-resource retry, retry-pending release, autonomous factory retry removal, and loaded-resource rendering-recovery feedback remain Step 11. Complete pending-load and location-source cleanup remain Step 12. Alternate map-type selection and readiness-triggered optional preloads remain Step 13 by explicit user instruction. No native build or device validation was performed for Step 9. Physical Android/iOS timeout/background scenarios, confirmation of the 20-second duration, and startup timings remain pending; these SDK-free tests do not establish native stabilization.

## Configuration Retry Verification (Step 10)

Implementation branch: `step-10-esri-map-config-retry`, created from `dev-esri-map` at `8806c8513` after Step 9's merge and cleanup. The user merged Step 10 in `0dbfef6d4` (PR #2416) and explicitly instructed `continue`. Step 10 is marked DONE; cleanup was pushed in `d47e4a31b`.

- Tests-first commit: `25ddc8f7a`, adding exactly five unit tests in `test/core/services/esrimap_config_service_test.dart`. The first run failed to compile because the isolated-service constructor did not exist. `693e208df` adds only an annotated testing constructor that preserves the production fetch path; all five tests then executed and failed against the unchanged fetching behavior. The 53 earlier Esri tests passed with that seam. No retry implementation preceded the tests commit.
- `d079b091a` catches local asset-read, JSON-decode, and configuration-parse failures, evicts `ASSET_FALLBACK_PATH` from `rootBundle`, clears `_pending`, and rethrows the original failure. This releases both the service's failed future and Flutter's cached asset string/future before a caller can retry. Successful fetches remain shared; local loading and background remote cache refresh retain their existing behavior.
- The five tests cover a missing asset followed by a successful read, malformed JSON followed by corrected JSON, invalid configuration data followed by another failure and eventual recovery, concurrent callers sharing both a failed attempt and one fresh retry, and recovered local data becoming usable before a controlled background refresh completes. They verify no HTTP request on local failure, one background request on recovery, retained successful caching, and remote cache updates without mutating the local result.
- Asset reads use the test binary messenger and the real `rootBundle` cache. Background HTTP uses a zone-scoped `MockClient`; no live backend is contacted. Controlled futures verify concurrency and refresh ordering. During implementation, remote-request assertions were corrected to await the mock request-start signal because HTTP dispatch can occur after the local future settles; the recovery expectations were retained. Each test evicts the asset cache and removes its messenger handler during teardown; the held refresh response is released during cleanup.
- `flutter test --no-pub test/core/services/esrimap_config_service_test.dart`: passed, all five tests, exit code 0.
- `flutter test --no-pub test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart test/core/services/esrimap_config_service_test.dart`: passed, 58 tests, exit code 0.
- `flutter test --no-pub`: passed, 156 tests, exit code 0.
- `flutter analyze --no-pub lib/core/services/esri_map_services/esrimap_config_service.dart test/core/services/esrimap_config_service_test.dart`: passed, no issues, exit code 0.
- `flutter analyze --no-pub lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, the same 18 existing diagnostics (6 warnings and 12 informational), with no new diagnostics. Formatting and final implementation diff checks passed.
- Staged behavior: native-resource and attachment retry, retry-pending release, autonomous factory retry removal, and loaded-resource rendering-recovery feedback remain Step 11. Full SDK-load and location-source cleanup remain Step 12. Map-type selection and deferred/shared optional loads remain Step 13 by explicit user instruction; the centered startup spinner remains hidden. No device or native-build validation was performed for Step 10; phone scenarios and startup timings remain pending.

## Retained-map Retry Verification (Step 11)

Implementation branch: `step-11-esri-map-retained-retry`, created from `dev-esri-map` at `d47e4a31b` after Step 10's merge and cleanup. Merged in `33fc8392f` (PR #2417); DONE-marker cleanup was pushed in `7a6198073`.

- Tests-first commit: `4ba242062`, adding five controlled-event widget tests to `test/ui/esrimap/esrimap_startup_test.dart`. The initial run could not compile before the retry seams existed. `2e94f692c` exposes unimplemented retry coordination, a shared attachment entry point, an injectable SDK retry callback, and an unconnected viewport retry-pending parameter. All five new tests then executed and failed; all 41 earlier startup/viewport/layout tests passed. No retry implementation preceded the tests commit.
- `f094442f8` implements `EsriMapStartupRetry` in the existing screen file. It publishes one retry wait before callbacks, shares that wait across repeated Reload calls, and releases it on readiness, failure, or timeout independently of configuration and SDK futures. Configuration initialization is reused before map creation; an existing map retries attachment directly. Awaited configuration continuations check liveness and wait identity. Disposal releases the retry wait without updating removed-screen state. One new test passed at this increment; four remained red.
- `cce60236a` adds explicit `retryLoad()` dispatch only for failed required resources; loaded resources are observed and pending attempts are reused. All scheduled attempts are published before SDK calls so synchronous events cannot mistake other queued retries' old failed statuses for new failures. Readiness can complete the retry wait before load futures return. Rendering feedback is tracked separately and, when metadata is loaded, Reload explains that rendering recovery is unavailable in this version. Four new tests passed after this increment; the viewport integration test remained red.
- `912e3770a` connects the actual screen to retry coordination and propagates retry-pending to the viewport and action guards. Reload uses `_retryStartup()`; successful reattachment observes required resources through the same retry path. Map, controller, overlays, subscriptions, and camera are retained. The basemap factory's `_setupPersistentRetry`, all three calls, and its unused async import are removed. Source inspection confirms no retry listener, delay, or timer remains in that factory. All 63 relevant Esri tests passed at this increment.
- Final review strengthened two existing tests in `fe96cdc98`; both failed before the correction. `4433c447b` clears unstarted load placeholders if scheduling fails and limits unavailable-rendering-recovery feedback to errors with loaded required metadata. The attachment test also verifies that successful reattachment retries failed metadata without fetching configuration again. All 28 startup tests passed afterwards.
- The five tests cover shared configuration retry, attachment rollback/retry with retained map/camera/listeners, failed map/basemap/base-layer retry, synchronous SDK events and late load failures, viewport retry state and native-child retention, repeated Reload with still-pending loads, visible timeout release, Home/background/resume wait behavior, loaded-resource drawing retry, immediate retry failure, disposal and late completion, scheduling failure followed by recovery, and persistent geo-model/layer-view rendering errors. The tests use fake resources, controlled futures, fake time, and the shared production helpers; no native SDK calls are required.
- `flutter test --no-pub test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart test/core/services/esrimap_config_service_test.dart`: passed, 63 tests, exit code 0.
- `flutter test --no-pub`: passed, 161 tests, exit code 0.
- `flutter analyze --no-pub test/ui/esrimap/esrimap_startup_test.dart`: passed, no issues, exit code 0.
- `flutter analyze --no-pub lib/ui/esrimap lib/core/services/esri_map_services`: exit code 1, the same 18 existing diagnostics (6 warnings and 12 informational), with no new diagnostics. Formatting and final diff checks passed.
- Staged behavior: the independent retry wait is now cleaned up on disposal, but full SDK-load cancellation and location-source cleanup remain Step 12. Map-type selection and deferred/shared optional loads remain Step 13 by explicit user instruction; the centered startup spinner remains hidden. No explicit loaded-resource rendering-recovery operation is enabled: Reload resumes observation, and only actual SDK readiness clears a persisting rendering failure. No device or native-build validation was performed for Step 11. Phone retry/timeout/network scenarios, confirmation of native retention, and startup timings remain pending.

## Lifecycle Cleanup Verification (Step 12)

Branch: `step-12-esri-map-lifecycle-cleanup`, from integration commit `7a6198073`. PR #2418 merged in `d2055441c` after its `precommit` check passed; DONE-marker cleanup was pushed in `37101a9ee`.

- Tests-first commit `d095ac31f` adds five controlled lifecycle tests. After unimplemented seams in `459ea34ed`, all five executed and failed while the 46 prior startup/viewport/layout tests passed.
- `ee8c19b78` implements shared owned load attempts, cancellation, portal/temporary-map construction, and attachment subscription cleanup. Four new tests passed; the location test remained red. `e0aeed528` retains original location start futures, stops replaced/active sources, and stops captured sources again after late completion. All 33 startup tests then passed.
- `4e23978b9` connects the screen to those helpers. Resources are owned before explicit or attachment-triggered loads; settled resources are pruned. Disposal marks the screen removed first, releases retry waits, removes observers/listeners/timers, cancels pending loads, and stops captured sources without controller access or state updates. The native view retains controller-disposal ownership. All remaining screen SDK load calls use the owned adapter. Portal-item and basemap-factory dependencies are tracked too.
- Relevant Esri tests: 68 passed. Full suite: 166 passed. Startup test analysis: clean. Scoped production analysis: the same 18 existing diagnostics (6 warnings, 12 info), no new diagnostics. Formatting and final diff checks passed.
- Optional construction validation and deferred/shared preloads remain Step 13. Physical-phone scenarios and startup timings are explicitly deferred by user authorization; automated results do not establish native stabilization.

## Deferred Optional Loading Verification (Step 13)

Branch: `step-13-esri-map-optional-loads`, from integration commit `37101a9ee`. PR #2419 merged in `c38c019a1` after its `precommit` check passed; DONE-marker cleanup was pushed in `4477c0b7b`.

- Tests-first commit `c9be2eda8` adds five controlled optional-loading tests. The first run could not compile before the seams existed. After unimplemented seams in `0b8874695`, all five executed and failed.
- `323f54138` shares construction attempts, validates operational layers before caching, attaches each instance once, and starts independent optional preloads once after readiness with master and individual flags. Three tests passed; the two selection tests remained red.
- `7fe3721b9` loads before assignment and uses a monotonically increasing selection token, including reselecting the displayed type. Older results and errors cannot override a newer request. All 38 startup tests passed.
- `08bc48bb7` wires readiness, map types, and layer activation to the shared helpers. Attachment no longer launches optional preloads. Successful constructed instances survive metadata failures; failed construction attempts are cleared. Activation retries failed metadata, including alternate basemap base/reference layers. Portal and temporary-map failures propagate instead of falling through to nullable construction. Optional errors stay local and leave the usable map and startup feedback intact. The existing map, controller, zoom bounds, and viewpoint are preserved.
- The same five tests cover readiness deferral, both master flags and individual layer flags, independent preload failure, shared construction/load attempts, basemap construction failure followed by recovery, metadata retry without reconstruction, latest selection including displayed-type reselection, stale-error suppression, valid layer caching, rejection of empty/null-containing lists, duplicate insertion, and removal during construction/selection. SDK-free adapters use the actual shared production helpers and owned-load coordinator.
- Relevant Esri tests: 73 passed. Full suite: 171 passed. Scoped production plus startup-test analysis: the same 18 existing diagnostics (6 warnings, 12 info), no new diagnostics. Formatting and final diff checks passed.
- Physical Android/iOS validation and startup/first-layer activation timings are deferred by explicit user authorization. The centered startup spinner remains hidden; the nonvisual loading semantics remain intact.

## Final Automated Verification (Step 14)

Verification branch: `step-14-esri-map-final-tests`, from integration commit `4477c0b7b`. PR #2420 merged in `668cf45f6` after its `precommit` check passed; DONE-marker cleanup was pushed in `bdf27ff2e`. This step verifies existing behavior and introduces no production code or manufactured failing tests.

- `flutter test test/ui/esrimap test/core/services/esrimap_basemap_factory_test.dart test/core/services/esrimap_config_service_test.dart`: 73 passed, exit 0.
- `flutter test`: 171 passed, exit 0.
- `flutter analyze lib/ui/esrimap lib/core/services/esri_map_services`: exit 1, the same 18 existing diagnostics (6 warnings, 12 info), no new diagnostics. Analysis of the viewport, all Esri UI tests, and configuration retry tests is clean, exit 0.
- Viewport coverage includes both prescribed sizes, tight local constraints, first-frame deferral, integrated parent-data layout, retained child state across tabs/errors/retries and keyboard resizing, hidden visual spinner, loading semantics, blocked input, disabled pending Reload, and removal before deferred mounting.
- Controlled startup coverage includes both attachment orders, listener-before-assignment ordering, partial-listener rollback, repeated/reentrant attachment, current SDK completion before load futures, active-plus-warning readiness, immediate metadata/rendering failures, and no post-readiness startup mutation.
- Retry/visibility coverage includes configuration cache eviction and concurrent retry, failed-resource `retryLoad`, independent retry-wait release, repeated Reload with pending loads, loaded-resource rendering-recovery limitations, current/null lifecycle state, Home/background timeout cancellation, resumed fresh deadlines, and SDK progress preserving an existing deadline.
- Cleanup/optional coverage includes owned pending-load cancellation, settled-load removal, portal/temporary-map disposal, late location starts after replacement/timeout/removal, observer/subscription cleanup, no late native reads or new work, flagged deferred preloads, shared construction/loading, invalid-layer rejection, failed construction and metadata retry, single insertion, and out-of-order selection including displayed-type reselection.
- Final diff checks passed. Source inspection confirms the basemap factory has no autonomous retry listeners/timers and the screen does not dispose the native controller. The only production files changed from the baseline are the planned screen, viewport, configuration service, and basemap factory.
- These checks exercise SDK-free adapters and fake native children. Physical rendering, partial-content acceptance, timeout suitability, camera retention on actual devices, and network/rendering recovery still require the explicitly deferred phone scenarios.

## Native Validation and Deferral (Step 15)

Verification branch: `step-15-esri-map-native-validation`, from integration commit `bdf27ff2e`. PR #2421 merged in `84abb63b8` after its `precommit` check passed; DONE-marker cleanup was pushed in `a81bf615f`, retaining the explicit physical-validation deferral in the marker. No production changes were needed for these checks. The user explicitly authorized deferring physical Android/iOS testing and startup timings; completing this step means recording that revised validation scope, not passing phone scenarios.

Setup on November 30, 2026:

- Connected mobile target: `emulator-5554`, `sdk_gphone64_x86_64`, Android 17/API 37, x86_64. Display: 1280 x 2856 physical pixels, density 480. No physical Android or iOS device was connected; no iOS build was available on this Windows host.
- Network: emulator-reported validated Wi-Fi (`AndroidWifi`) and cellular routes through the host. No traffic shaping, test proxy, or controlled metadata/tile/style failure endpoint was used.
- `flutter build apk --debug --target-platform android-x64 --no-pub`: passed, exit 0. `adb install -r` passed. APK SHA-256: `B54CD73E8955EFC193C41B3B4466858F99745BD405D09658514AECA02B70A661`. This establishes an x64 debug build only; ARM64 and iOS builds were not validated.
- Launch: force-stop the existing installed `edu.ucsd` app without clearing its saved data, then start `edu.ucsd/.MainActivity`. The app opened Home, then Map was selected through the bottom navigation. This was a process-cold launch with existing app data, not a clean installation or measured startup benchmark.
- Evidence: ADB UI hierarchies, screenshots, APK hash, and bounded process logcat captures stored locally under the system temporary directory with the `campus-mobile-step15-` prefix. Screenshots of Home may contain account information and are not committed.

| Emulator scenario | Observed result |
| --- | --- |
| Home launch, then Map | PASS for eventual rendering: the campus basemap filled the retained viewport; map controls became available. First-frame transition stability and first-usable-map seconds were not measured. |
| Startup feedback | PASS: the first Map hierarchy exposed nonvisual `Loading map` semantics, the captured map had no centered startup spinner, and the later ready hierarchy removed the loading label. |
| Map types | PASS for selection and eventual rendering of Default, Dark, Light, Satellite, and Blueprint. Selected tile semantics matched the displayed type. Blueprint briefly showed its empty grid before tiles arrived; metadata readiness is not a tile-delivery timing guarantee. |
| Panning and three Home/Map cycles | PASS: before/after screenshots were byte-identical, SHA-256 `53B77B2F1019EB843C5046C36C60075233C6268402F377E472523A41E5948587`, preserving the panned Dark map and its scale in this run. |
| Background/resume | PASS for retained visible state: Android Home became foreground, then bringing the existing task forward restored the panned Dark map and selection in the same app process. This did not test backgrounding during unresolved startup. |
| Search/keyboard | Search focus PASS. Visible soft-keyboard resize NOT VERIFIED: Android reported the IME shown, but captures did not show a keyboard or reduced map bounds. Temporarily enabling `show_ime_with_hard_keyboard` did not establish a visible resize; its original value `0` was restored. |
| First optional Construction activation | NOT VERIFIED: its tile showed local loading during the observation; successful metadata/feature rendering was not established. Basemap selection remained usable and the startup spinner did not return. No activation timing was measured. |
| Runtime diagnostics | No map-startup, attachment, optional-resource failure, unhandled Flutter exception, or fatal marker was found in the sampled map-validation logs. Home logs did contain Firebase Installations service-unavailable and unrelated HTTP 500 responses. This is bounded log evidence, not a claim that every app service or native scenario passed. |

Explicitly deferred on both physical Android and iOS phones:

- Cold launch on Home, immediate Map opening, direct Map launch, repeated tab switches, real keyboard resize, background/resume, startup size transitions, and exact camera/native-view retention.
- Slow/unavailable networks, failed basemap metadata versus delayed/failed tiles/styles, connectivity restoration, the 20-second wait, repeated Reload, timeout with still-pending loads, and background time during unresolved startup.
- Independently delayed configuration/view readiness to exercise both attachment orders, injected attachment failure and retry, removal during pending portal/temporary-map loads, native listener cleanup, and late location starts after replacement/disposal.
- Active-plus-warning partial content acceptance, suitability of the timeout duration, loaded-resource rendering failures/recovery limits, optional failures after readiness, and first optional-layer activation.
- Before/after seconds to the first usable map and first optional-layer activation time. No baseline or post-change timing values are inferred from build times, ADB activity launch output, screenshots, or emulator observations.

Automated tests cover the controlled logic for these deferred cases as recorded in Step 14. Physical results are still required before claiming native stabilization.

## Final Outcome (Step 16)

Outcome branch: `step-16-esri-map-outcome`, from integration commit `a81bf615f`. The final production implementation is unchanged from Step 13 commit `08bc48bb7`; Steps 14–16 record verification and authorized deferrals. All implementation sections have been completed in order. Each behavior increment used tests-first commits and observed failing tests; verification-only steps reused working tests. Subsequent PRs were merged into `dev-esri-map` only after their commit checks passed, using the user's authorization to continue autonomously.

The retained viewport, repeat-safe default construction, attachment in either prerequisite order, native-action guards, startup readiness and feedback, visible lifecycle-aware timeout, retained-map retry, owned-load/location cleanup, and deferred/shared optional loading are implemented. The centered startup spinner remains hidden while loading semantics remain available. Map types load metadata before assignment and only the newest selection can update the map. Optional failures remain local to the affected resource.

Automated outcome: all 73 relevant tests and all 171 full-suite tests pass. The viewport and affected tests analyze cleanly. Scoped production analysis has the same 18 existing diagnostics (6 warnings, 12 info) and no new diagnostics; its exit code remains 1. The x64 Android debug build and emulator installation pass. Step 15 records native rendering and selection observations, including panned-state retention across three tab cycles, independently from the automated results.

Timing outcome:

| Target / device and OS | Network and launch scenario | Before: seconds to first usable map | After: seconds to first usable map | First optional-layer activation time |
| --- | --- | --- | --- | --- |
| Physical Android phone: no model/OS recorded; none connected | Controlled network setup and cold Home/immediate Map/direct Map scenarios deferred | DEFERRED | DEFERRED | DEFERRED |
| Physical iOS phone: no model/OS recorded; none connected | Controlled network setup and cold Home/immediate Map/direct Map scenarios deferred | DEFERRED | DEFERRED | DEFERRED |
| Android emulator `sdk_gphone64_x86_64`, Android 17/API 37 | Host-backed validated network; process-cold launch with existing app data to Home, then Map | Not measured at baseline | DEFERRED; rendering observed without a benchmark | DEFERRED; Construction activation remained unverified |

There is no before/after timing comparison. Automated state/layout checks and emulator screenshots establish their documented behavior only; they do not establish startup-speed improvement.

Completion-criteria audit:

| Criterion | Evidence and remaining limit |
| --- | --- |
| One native map view/controller per mounted screen | Repeat-safe construction and retained viewport/attachment tests pass; screen code retains the map/controller and leaves controller disposal to the view. Exact native instance counts on physical Android/iOS remain deferred. |
| Initial mount uses available viewport dimensions | Tight-constraint, both-size, deferred-frame, and integrated parent-data tests pass. Emulator map fills the body below app chrome. Physical startup transition verification remains deferred. |
| Initial loading feedback ends on success/failure | Controlled readiness/failure tests and nonvisual loading-semantic tests pass; emulator loading label clears without a visible centered spinner. Physical warning/partial-content acceptance and timeout suitability remain deferred. |
| Tab switches and Reload preserve map/camera | Controlled retry and retained-child/camera tests pass. Emulator panned screenshots are identical across three Home/Map cycles; background/resume retains the visible scene. Phone retry/failure retention remains deferred. |
| Callbacks and location tracking stop on disposal | Controlled listener/observer/timer cleanup, pending cancellation, no-new-work/native-read, and late captured-location tests pass. Physical location hardware and native disposal behavior remain deferred. |
| Relevant automated checks pass; phone results precede native stabilization claims | Relevant/full tests pass and no new analysis diagnostics were introduced. Emulator results and physical deferrals are recorded. Native stabilization is not claimed because phone scenarios remain unverified. |

Unresolved limits are explicit: physical-phone scenarios in Step 15, all requested timing measurements, visible keyboard resize on the emulator, and successful first Construction activation. A final Step 16 emulator hierarchy still showed `Construction, loading`; successful feature rendering was not observed. These are not marked PASS. The earlier phone blank-map report requires a final physical retest before it can be considered independently verified. Firebase Installations availability and unrelated Home HTTP 500 responses were present in emulator logs and are outside this implementation's scope.

Loaded-resource rendering recovery remains intentionally unavailable: Reload resumes observation and retries failed metadata; it does not claim to repair a loaded resource's rendering error. Physical rendering-failure and partial-content experiments remain deferred. The revised authorized implementation/reporting work is complete; the original physical stabilization criteria remain open validation work.

## Completion Criteria

- One native map view and controller per mounted Esri screen.
- Initial mount uses the available viewport dimensions.
- Loading feedback reflects initial basemap readiness and ends on success or failure.
- Tab switches and Reload preserve the map and camera.
- Callbacks and location tracking stop when the screen is disposed.
- Relevant automated checks pass; phone results are recorded before claiming native stabilization.
