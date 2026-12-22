# Esri Map Optimization Plan

Make the default map lightweight on every device, and load extra features only
when requested. A freeze on a Pixel 8 Pro warrants investigation of native
rendering and graphics synchronization as well as memory use; reducing memory
alone may not resolve the issue.

The reported logs show approximately 10.3 seconds of missed frame deadlines and
a GPU buffer completion fence that remained pending for at least three seconds.
These intervals may overlap. They indicate a rendering stall but do not establish
its cause or confirm a crash or ANR.

## Prioritized Changes

`DONE` records an implemented step with passing local regressions and analysis.
Physical-device crash, rendering, and memory acceptance remains pending until
the release-validation scenarios can be run on the affected devices.

### 1. Remove automatic optional-resource preloading — DONE

Automatic optional preloading has been removed from `lib/ui/esrimap/esrimap.dart`.
Alternate basemaps and layers load on selection, with at most two optional
operations in flight and sequential loading of their child layers. 3D remains
disabled.

Validation: 39 startup/lifecycle tests pass, including bounded concurrency,
failure recovery, shared loading, stale selections, and disposal. Targeted
analysis passes with no errors; its 10 existing warnings/infos remain unrelated
to this step. Formatting and `git diff --check` pass. Physical-device resource
measurements remain part of release validation below.

- Load each alternate basemap or optional layer when the user selects it.
- Limit concurrent optional loads to avoid bursts of resource demand.
- Keep 3D scenes disabled until device testing demonstrates acceptable behavior.

This is the first recommended change for the Android rendering/resource
investigation. For the reported iOS launch failure, follow the diagnostic order
in the iOS section below.

### 2. Initialize the map only on its first visit — DONE

`lib/ui/navigator/bottom.dart` now uses `FirstVisitTab` to keep an inert
placeholder until Map is selected, including an initial Map selection from
navigation. Later tab switches retain the visited tab's state.

Validation: 55 navigation, startup, and viewport tests pass, including no child
creation on Home, first-visit creation, initial Map selection, and state retention.
Targeted analysis passes with one existing info in `bottom.dart`; formatting and
`git diff --check` pass. This defers map-screen startup, not native plugin
registration; physical iOS launch diagnosis remains pending.

- Defer native map creation, configuration loading, and location startup until
  the map tab opens.
- Avoid competing with Home's startup work and retaining map resources before
  the user needs them.

### 3. Suspend work while the map is hidden — DONE

The visited map host now retains camera, basemap/layer selections, search results,
and selected-location state while releasing its native screen on hidden-tab or
non-resumed lifecycle rebuilds. The SDK handles native app-background suspension;
Flutter frames may stop while paused, so cleanup is not assumed to run immediately.
Location, controller actions, readiness, and optional work require an active Map
tab and resumed app; timers and location stop on lifecycle changes. Late config
completion cannot create a map while suspended, and resume can restart it.

Validation: 73 map UI/navigation tests and 42 final focused lifecycle/startup
regressions pass, including hidden-screen disposal, session-owner retention,
recreation, and suspended configuration completion. Analysis passes with nine
existing warnings/infos; formatting and diff checks pass. Native rendering and
memory effects require physical-device verification.

- Require both an active map tab and a resumed app before running location
  updates, refresh timers, or optional loads.
- Recheck those conditions after asynchronous operations complete, before
  applying results or starting more work.
- Use supported SDK/native lifecycle mechanisms to suspend rendering.
- If suspension is unavailable or unreliable, evaluate releasing the hidden
  native view while preserving camera position and user selections.

`IndexedStack`, `Offstage`, and `TickerMode` alone do not guarantee that native
graphics work stops. Measure the effect of the chosen lifecycle strategy.

### 4. Bound retained resources and handle memory pressure — DONE

Basemap switching retains Default and the selected basemap (a provisional
two-entry limit). Disabled operational layers detach and drop their cache entries.
Legend swatches are explicitly disposed on eviction/removal, with generation
checks and cleanup for late image conversion. Pressure evicts unused optional
resources, cancels unprotected optional loads, and invalidates queued/portal work.
A hidden or paused host releases its old screen before resumed reconstruction;
camera and selections remain in its session. Flutter's memory-pressure callback
is used on both mobile platforms.

Validation: 46 startup/lifecycle regressions pass, including retention bounds,
disabled-layer reloading, stale construction, portal invalidation, and paused-frame
release ordering. Analysis has no errors or new warnings; formatting/diff checks
pass. The cache limit and native/GPU memory reduction require device measurement;
dropping Dart references is not treated as proof of native resource release.

- Keep the current basemap and a small cache whose size is established by device
  measurements.
- Release unused basemaps, disabled layers, graphics, and image swatches using
  supported resource-lifecycle APIs where available.
- Handle Flutter's `didHaveMemoryPressure` and relevant Android memory callbacks.
- Under pressure, evict optional resources and release the hidden native map if
  necessary. Preserve camera position and user selections for reconstruction.
- Verify that native and GPU memory fall after cleanup. Removing Dart references
  does not guarantee immediate release.

### 5. Reduce work during interaction — DONE

The viewpoint listener now updates independent compass/scale notifiers only when
their displayed values change. Viewport-dependent lists, location arrows, loading
positions, and pin semantics update locally; screen-level `setState` is used only
when recenter flags actually change. GPS cache writes coalesce over two seconds,
never overlap, and use one Hive `putAll` after rechecking activity.

Native search and POI overlays each display at most 250 markers; full result lists
remain available, and dense results omit redundant footprint graphics. Detailed
features/markers and labels have scale cutoffs. SDK refresh intervals (milliseconds)
refresh existing feature/map-image layers and stop on suspension/removal; the
replacement timer has been removed.

Validation: 81 map UI/navigation/cache regressions pass, including independent
chrome rebuilds and GPS batching, failure recovery, and disposal. Analysis passes
with no errors/new warnings; formatting/diff checks pass. Rendering thresholds and
marker limits remain provisional pending device performance measurements.

- Update the compass and scale bar independently, and only when their displayed
  values change.
- Batch and throttle location-cache writes.
- Cap displayed search markers and simplify dense overlays.
- Use scale-dependent visibility for detailed features and labels.
- Refresh existing layers through supported APIs instead of repeatedly replacing
  them where possible.

### 6. Provide recovery and a usable fallback — DONE

Recoverable startup/rendering feedback now releases the native screen and shows
a separate search/list fallback. It retains existing results and offers Apple/
Google Maps links, with feedback if opening fails. New searches preserve the
latest query/results for reconstruction and ignore stale or removed-screen results.
Reload is user-triggered, coalesces repeated requests, and leaves a frame between
old-screen disposal and reconstruction. Recoverable Dart controller-construction
errors also reach the fallback; fatal native crashes remain outside Dart recovery.

Validation: 85 map/navigation/cache tests and 50 final focused regressions pass,
including a 500-result fallback on a small screen, search/external-map failures,
late completion, and reconstruction ordering without automatic retries. Analysis
passes with no errors/new warnings; formatting/diff checks pass. Native failure
and restoration behavior still require device testing.

- On recoverable rendering failures, allow controlled map recreation after
  releasing the old view.
- Avoid repeated automatic retries that multiply work or retained resources.
- Keep search results available as a list, with an option to open a location in an
  external maps app.
- Keep navigation and error feedback usable when map loading fails.

Restoration follow-up — DONE: reconstruction now retains route fields, completed
route geometry/symbol values, travel details, and transit visibility choices.
Pending routes become retryable failure state rather than restarting automatically.
Selected search locations stay within the marker budget while the full result list
remains available. List selection resolves pins by result metadata so footprint
graphics cannot shift the selected pin. New fallback searches clear old routes.
These values do not retain the old native view, controller, or graphics overlays.

Validation: 95 focused map/navigation/config/cache/selection tests pass. Two added
selection tests cover a selection beyond the marker limit and matching-result
replacement. Targeted analysis reports the same nine existing warnings/infos and
no errors; formatting and diff checks pass. Completed-route and transit-layer
restoration were reviewed in code and still require native-device acceptance.

A Dart timeout or `try/catch` cannot interrupt a blocked native thread or recover
a fatal native crash. Recovery behavior must distinguish load errors from native
rendering failures.

### 7. Add remotely configurable controls — DONE

Compile-time feature caps now combine with validated runtime controls from the
existing `/config` endpoint. Cached controls are read before map-state creation;
remote requests have a five-second timeout and refresh every five minutes only
while Map is active and the app is resumed. Valid controls persist locally;
malformed responses preserve the last valid configuration. Disabled layers detach,
alternate basemaps revert to Default, and location tracking stops. A map disable
uses the search fallback. Paused updates apply when the controller resumes.

Publish controls under `features.mapControls` in the existing config response:

```json
{
  "mapEnabled": true,
  "alternateBasemapsEnabled": true,
  "operationalLayersEnabled": true,
  "locationTrackingEnabled": true,
  "scenesEnabled": false,
  "layers": { "construction": false }
}
```

Optional preloading remains removed. Runtime controls cannot enable features
excluded by compile-time caps; 3D stays disabled. They cannot prevent native
plugin registration before Dart runs. No server configuration was changed here.

Validation: 92 map/config regressions, 54 final focused regressions, and eight
cache/host integration tests pass. The actual Map host reaches fallback with a
cached disable without constructing native map state. Analysis has no errors/new
warnings; formatting/diff checks pass. Real remote rollout and device behavior
remain part of release validation.

- Add runtime controls for optional preloading, individual layers, and advanced
  rendering features.
- Allow problematic features to be disabled without waiting for an app-store
  release.
- Start with conservative defaults rather than inferring capability solely from
  phone model or total RAM.

## Addressing the iOS Launch Crash

The reported iOS symptom is that the app does not open. It is not yet known
whether the process exits, iOS terminates it, or startup fails before displaying
the first screen. The Android stall logs do not explain this symptom. Treat Esri
as a hypothesis until iOS evidence identifies the failing phase and mechanism.

### 1. Capture the failure before choosing a fix

Instrumentation — DONE: native launch logs bracket plugin registration and the
Flutter delegate launch. Dart console milestones bracket Firebase, environment,
Hive/preferences initialization, the first frame, map state creation, native-view
readiness, initial drawing, and fallback. Startup error reporting checks Firebase
readiness so an early failure does not cause a second Crashlytics initialization
error. These logs contain stages/timing rather than user location or search data.

Validation: 48 focused map/cache/lifecycle tests pass; Dart analysis has no errors
or new warnings, and formatting/diff checks pass. Swift compilation and actual
iOS crash/termination capture remain PENDING: this workspace is Windows and no
iPhone report or Mac build host is available. The crash cause is still unknown.

- Record the affected iPhone model, iOS version, app version/build, installation
  source, and whether this is a fresh installation or an upgrade. Reproduce a
  cold launch with the existing app data before changing or reinstalling it.
- Obtain the device's `.ips` crash report or relevant termination/Jetsam report
  through Xcode's device logs or iOS Analytics Data. Preserve the matching archive
  and dSYMs, and symbolicate the app and available native framework frames.
- Inspect the exception, termination reason, triggered thread, and startup
  stack. For Jetsam reports, verify that this app was terminated and inspect its
  kill reason and footprint to distinguish an app memory-limit breach, system
  memory pressure, or another resource condition. A watchdog termination suggests
  a missed lifecycle deadline; a `dyld` failure suggests library loading; a native
  exception needs its actual stack and message. None of these alone proves that
  the map is responsible.
- If there is no process exit, inspect device console output and startup errors.
  `lib/main.dart` awaits Firebase, storage, and other initialization before
  `runApp`; an error there can prevent the first screen without a map crash.
- Add minimal launch diagnostics around plugin registration, entry into Dart
  `main`, pre-`runApp` initialization, first-screen display, map state creation,
  and map-view readiness. Use device/native logs as well as Crashlytics: failures
  before Firebase is ready and some OS terminations may not appear in Crashlytics.
  The last recorded milestone narrows the investigation but does not prove that
  the next operation caused the failure.

### 2. Distinguish native plugin startup from map-screen startup

Local framework inspection — DONE: bundled `Runtimecore` reports version 300.0.0,
build 4935, and minimum iOS 17, with arm64 device and arm64/x86_64 simulator slices.
The FFI shim has the same slice types; its generic 0.0.1 bundle version is not an
SDK build identifier. Inspecting these files does not validate the shipped app's
embedding, signing, or ABI. Physical iOS comparisons remain PENDING. The preserved
baseline is commit `85ec2ee10`; first-visit mounting is isolated in `568772998`.
Native dependency removal is conditional on evidence and has not been performed.

There were two relevant Esri startup paths in the implementation baseline:

- `ios/Runner/AppDelegate.swift` calls `GeneratedPluginRegistrant.register`,
  which registers `ArcGISMapsPlugin` before the Dart UI runs. In the locally
  installed `arcgis_maps` 300.0.0+4935 plugin, registration constructs a
  `TextureManager` that initializes Metal and a texture cache. Its failure paths
  call `fatalError` with `Failed to get metalDevice` or
  `Failed to create texture cache`. These are possible paths, not observed crash
  messages. Deferring `EsriMap` cannot prevent plugin registration or the loading
  of linked native frameworks.
- Before general step 2, `lib/ui/navigator/bottom.dart` mounted `EsriMap` alongside Home in an
  `IndexedStack`. Creating `_EsriMapState` immediately constructs the ArcGIS
  controller, graphics overlays, and location source; `initState` fetches map
  configuration. The viewport mounts the native map after one frame even when
  the tab is hidden. These operations can therefore occur during Home startup.
  They do not explain a failure before the bottom-navigation route is mounted.

On a macOS build host, compare controlled builds on the affected physical device:

1. Preserve the reported failing build and its reports. Build a reproducible
   baseline and variants from the same source revision, toolchain, and release
   configuration, apart from the intended experimental changes. Confirm the
   rebuilt baseline reproduces the reported failure signature. Preserve bundle
   identity and signing, record dependency/pod differences, and record first-run
   and onboarding preferences plus the initial route. Keep launch method and
   app-data conditions comparable; verify each comparison follows the same route.
   If a rebuild cannot reproduce the failure, label the comparison inconclusive.
2. Change only the tab's mounting behavior: use an inert placeholder until the
   first map visit, with no `EsriMap` state, controller, configuration fetch, or
   location source created beforehand. Keep Esri plugin registration unchanged.
   `Offstage`, a hidden `IndexedStack` child, or a one-frame delay is insufficient.
3. If the failure persists, or the report already points to plugin registration
   or framework loading, make a diagnostic build that removes the Esri dependency,
   imports, native pods, and generated registration consistently, and provides a
   working map placeholder. Merely hiding the map or changing Dart feature flags
   does not isolate native plugin startup.

Repeat comparable cold launches with the same device and app-data conditions.
Record build differences and reports. Improvement in the lazy-mount build
supports investigating map-screen startup; improvement only after native removal
supports investigating Esri integration. Either change can also alter timing or
memory use elsewhere, so corroborate the result with logs and traces. A successful
launch is not evidence that the eventual map visit is safe.

### 3. Apply the fix supported by the iOS evidence

General resource/lifecycle/recovery changes are implemented above. An iOS-specific
SDK, Metal, framework-packaging, or unrelated-startup fix remains PENDING until
the failing phase is identified. No speculative SDK upgrade or target change was
made, and first-visit deferral is not recorded as a confirmed iOS crash fix.

- If traces show map creation competing with Home startup or causing a resource
  peak, prioritize first-visit initialization (general step 2). If the same failure
  occurs on the first map visit, fix the operation or SDK issue identified by the
  report; deferral alone is a launch mitigation. Remove automatic optional
  preloading (general step 1) to reduce its resource demand, but it starts only
  after initial readiness and cannot explain an earlier failure. Load selected
  resources with bounded concurrency. Keep 3D disabled; it is already disabled
  by the current compile-time feature flags.
- For memory-related termination, measure the full process and native/graphics
  allocations with Xcode Instruments, not just the Dart heap. Reduce measured
  peaks, bound optional caches, and implement supported cleanup and memory-pressure
  handling. Do not rely on receiving a memory warning before iOS terminates the
  process, or on removing Dart references immediately freeing native resources.
- For watchdog or rendering stalls, capture launch timing and main-thread/native
  traces. Address the blocking operation identified by the trace; increasing a
  Dart timeout does not unblock native work or extend iOS lifecycle deadlines.
- For plugin/Metal or native SDK failures, match the report to the exact shipped
  SDK and investigate supported Esri fixes or a controlled SDK-version comparison.
  For library-loading failures, inspect the archived app's embedded frameworks,
  architecture, signing, dependencies, and run paths. The local Dart lockfile
  identifies 300.0.0+4935; the native podspecs use the corresponding version
  300.0.0.4935. The app and Flutter plugin target iOS 17. Verify the shipped
  artifact rather than assuming a mismatch or prescribing a deployment-target
  change without evidence.
- For unrelated initialization failures, fix the identified Firebase, storage,
  or other startup path. Keep the map optimizations as separate resource work.
- If a confirmed native Esri launch failure cannot be fixed promptly, evaluate
  shipping a build without that integration and with a usable list/external-map
  fallback. A remote flag cannot prevent a failure that occurs during native
  registration before the flag can be read. Dart `try/catch` and a reload button
  cannot recover a fatal native crash.

### 4. Validate launch and the eventual map visit

Physical iOS acceptance — PENDING. Local regressions do not establish native iOS
stability. Retain this gate before broad release, including standalone release
launches, first map visits, repeated reconstruction, and process/native/GPU memory.

Use profile builds for investigation and the actual release configuration for
acceptance, on the affected physical iPhone and representative supported iPhones.
Include standalone launches without a debugger attached; use attached runs for
diagnosis without assuming they reproduce OS termination behavior identically.

- Cover cold launches, upgrades with existing data, fresh installs, permission
  denial, offline startup, and ordinary Home navigation before visiting Map.
- For builds retaining Esri, exercise first map visits and map deep links,
  repeated tab switching, pan/zoom, rapid basemap/layer selection,
  background/resume, and reopening the map. Confirm Home-only launches create no
  map state or native view, then confirm the deferred map loads correctly on its
  first visit with usable error feedback.
- For a build shipping without native Esri, verify that the archived app no
  longer includes its generated registration or native framework dependencies.
  Test the list and external-map fallback, deep-link handling, offline/error
  feedback, background/resume, and ordinary app navigation.
- Inspect termination reports, startup timing, and full-process/native/graphics
  memory. Confirm resources do not grow persistently across repeated map use and
  that supported cleanup has a measured effect.

Choose and record repeat counts and startup/memory budgets before acceptance,
based on the affected scenario and device measurements. Require measured startup
times and memory peaks to meet the recorded per-device budgets, no observed
launch or map-use terminations in those runs, usable fallback for recoverable
failures, and preservation of expected navigation and, where supported, map state.
Record remaining uncertainties; a finite set of successful runs does not
guarantee a universal fix.

## Validation Before Broad Release

Test the full app in profile and release builds on older physical devices,
covering both Mali and Adreno GPUs. Include the Pixel 8 Pro to investigate the
original stall.

Exercise:

- Repeated tab switches and map reopening.
- Pan, zoom, and dense marker displays.
- Basemap and layer changes, including rapid selections.
- App backgrounding and resuming.
- Slow or unavailable networks.
- Memory-pressure handling and map reconstruction.

Measure Android process, native, and graphics memory as well as Dart heap usage.
Capture Perfetto traces for freezes to distinguish main-thread work, render-thread
blocking, and GPU synchronization waits. Track crashes, ANRs, and low-memory
process deaths separately.

Compare the full app with a simple-basemap configuration and optional preloading
disabled to isolate resource demand from rendering/composition problems.

Release criteria:

- No multi-second stalls in the tested scenarios.
- No sustained memory growth across repeated navigation and resource changes.
- Successful fallback when map loading fails.
- Successful restoration of camera position and user selections after controlled
  map recreation.

Record device models, OS versions, SDK versions, scenarios, and measured results
so that the supported device range is based on evidence.

### Repeatable native smoke tooling — DONE

`test/esri_map_smoke_app.dart` runs the real app with in-memory onboarding and GPS
preferences for repeatable testing. Only the Esri config request is intercepted;
other app and native networking remains active. The fixture does not reset stored
preferences or app data. `test_driver/esri_map_smoke_test.dart` checks Home-only
startup, five Map/Home cycles, native readiness, pan/zoom, camera scale retention,
and removal of the hidden map widget. Widget removal does not prove native/GPU
resource release; that requires memory measurement. A fallback-only result records
the fallback being shown and does not count as successful native-map validation
or a complete fallback interaction test.

The only dependency addition is the Dart-only `flutter_driver` SDK dev dependency
and its transitive packages. Production SDK versions remain unchanged. The
fixture and driver pass strict analysis, and the arm64 profile fixture APK builds
successfully (build number 2, approximately 203.6 MB). Native execution and memory
sampling remain PENDING.

For device runs, preserve the installed APK and app data, verify package identity
and matching signing certificates, then install with `adb install -r`. Do not use
automatic installation that might uninstall the existing app after an error.
Launch the fixture manually, forward its VM-service port, and run the Dart driver
with `VM_SERVICE_URL` set to that service. Restore the normal `lib/main.dart` APK
with the same signature check and replacement-only installation afterward.

An Android 17/API 37 Pixel 8 Pro was connected during setup. A matching-signature
smoke APK (package `edu.ucsd`, build number 2) was installed without uninstalling
or clearing data, but the phone disconnected before the scenarios ran. The
original APK was preserved in the host's temporary directory. No physical smoke
result, memory improvement, or native stability is claimed. Replacement with the
normal build remains PENDING until the phone reconnects.

### Implementation and rollback record

Each general step was validated locally and committed before the next step.
Use the isolated commits below to identify or revert a change; later commits may
depend on earlier ones, so validate any rollback as a separate build.

| Change | Commit |
| --- | --- |
| Reviewed plan and iOS diagnostic order | `85ec2ee10` |
| General step 1: optional-resource loading | `6d07a1464` |
| General step 2: first-visit initialization | `568772998` |
| General step 3: hidden-screen lifecycle | `d41be0318` |
| General step 4: resource retention and pressure | `ec0106ed6` |
| General step 5: interaction work | `5c93cd8f7` |
| General step 6: recovery and fallback | `7565bc578` |
| General step 7: runtime controls | `e1b5ba921` |
| iOS launch diagnostics and local framework inspection | `e0c5bcdf0` |
| Route, transit, and selected-pin restoration follow-up | `0cd3b3c71` |
| Native smoke tooling and validation record | `9b8c6c11a` |

Final local regressions: all 588 Flutter tests pass, including 95 focused
map/navigation/config/cache/selection tests. Full analysis has no errors and
reports the same 151 pre-existing warnings/infos with fatal warning/info handling
disabled. Strict analysis of the new selection and smoke files has no findings.
Formatting checks report 279 Dart files with zero changes; all six formatting
safety tests and pre-commit configuration validation pass. Flutter is 3.44.6,
Dart is 3.12.2, and ArcGIS remains 300.0.0+4935.

Android build validation — DONE: both the fixture and normal `lib/main.dart`
arm64 profile APKs build successfully with build number 2. The final artifact at
`build/app/outputs/flutter-apk/app-profile.apk` is the normal app, approximately
187.0 MB. Its `edu.ucsd` package identity and signing certificate were verified
against the preserved installation. The certificate SHA-256 is
`8c54397f83042d8139a96269b46fab2c70061c28fab02603d4f10c9456476062`.
The preserved original APK is
`C:/Users/leona/AppData/Local/Temp/campus-mobile-esri-existing-lqiz5zqqto.apk`.
The final device check still reported no connected devices, so the installed
smoke build has not been replaced. This remains a restoration task when the
Pixel reconnects; neither the original backup nor the app's data was deleted.

iOS compilation, failure capture, controlled physical comparisons, evidence-based
native fixes, and physical release acceptance remain PENDING. No crash report or
Mac/Xcode host is available. The completed local work does not confirm that the
reported iOS launch crash is fixed.
