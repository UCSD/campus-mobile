import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:campus_mobile_experimental/core/providers/parking.dart';
import 'package:campus_mobile_experimental/core/providers/user.dart';
import 'package:campus_mobile_experimental/core/models/user_profile.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('structure grouping is empty before loading and does not fetch', () {
    final provider = ParkingDataProvider();
    addTearDown(provider.dispose);
    expect(provider.getStructuresByNeighborhood(), isEmpty);
    expect(provider.lastUpdated, isNull);
  });

  test('groups structures alphabetically without changing models or preferences', () async {
    await _withParking((fixture) async {
      fixture.lots = [
        _Lot('Z', 'zebra', neighborhood: ' alpha '),
        _Lot('B', 'Beta', neighborhood: 'Zulu'),
        _Lot('A', ' Alpha ', neighborhood: 'alpha'),
        _Lot('O', 'Unnamed neighborhood', neighborhood: '   '),
        _Lot('L', 'Surface lot', neighborhood: 'Excluded', isStructure: false),
      ];
      fixture.user.userProfileModel.selectedParkingLots = {'zebra': true, 'Surface lot': true};
      await fixture.fetch();
      final models = fixture.provider.parkingModels;
      final selections = Map<String, bool>.from(fixture.provider.parkingViewState);
      final groups = fixture.provider.getStructuresByNeighborhood();

      expect(groups.keys, ['alpha', 'Other', 'Zulu']);
      expect(groups['alpha']!.map((model) => model.locationName), [' Alpha ', 'zebra']);
      expect(groups['Other']!.single.locationId, 'O');
      expect(groups['Zulu']!.single.locationId, 'B');
      expect(fixture.provider.parkingModels, orderedEquals(models));
      expect(models.first.neighborhood, ' alpha ');
      expect(fixture.provider.parkingViewState, selections);
      expect(fixture.user.userProfileModel.selectedParkingLots, {'zebra': true, 'Surface lot': true});
      expect(fixture.provider.selectedLots, 2);
      expect(fixture.statusRequestCount, 1);
      expect(fixture.spotRequestCount, 1);
    });
  });

  test('non-structures do not create empty sections', () async {
    await _withParking((fixture) async {
      fixture.lots = [_Lot('L', 'Surface lot', isStructure: false)];
      await fixture.fetch();
      expect(fixture.provider.getStructuresByNeighborhood(), isEmpty);
      expect(fixture.provider.parkingModels, hasLength(1));
    });
  });

  test('toggling persists through a Hive close and reopen and a full reload', () async {
    await _withProfileCache(
      () => _withParking((fixture) async {
        fixture.user.userProfileModel.selectedParkingLots = {'Athena': false, 'Scholars': false};
        await fixture.fetch();
        fixture.provider.toggleLot('Scholars', 0);
        await fixture.user.pendingSave;
        expect(fixture.provider.selectedLots, 1);
        expect(fixture.user.userProfileModel.selectedParkingLots, {'Athena': false, 'Scholars': true});

        await Hive.box<UserProfileModel?>('UserProfileModel').close();
        final reopened = await Hive.openBox<UserProfileModel?>('UserProfileModel');
        final saved = reopened.get('UserProfileModel')!;
        expect(saved.selectedParkingLots, {'Athena': false, 'Scholars': true});
        await fixture.user.updateUserProfileModel(saved);
        await fixture.fetch();
        expect(fixture.provider.parkingViewState, {'Athena': false, 'Scholars': true});
        expect(fixture.provider.selectedLots, 1);
        expect(fixture.provider.getStructuresByNeighborhood().values.single, hasLength(2));
      }),
    );
  });

  test('real provider enforces the global limit and persists deselection and replacement', () async {
    await _withProfileCache(
      () => _withParking((fixture) async {
        fixture.lots = [for (var i = 0; i < 11; i++) _Lot('Lot $i', 'Lot $i', neighborhood: i < 6 ? 'North' : 'South')];
        fixture.user.userProfileModel.selectedParkingLots = {for (var i = 0; i < 11; i++) 'Lot $i': i < 10};
        await fixture.fetch();
        fixture.provider.toggleLot('Lot 10', 10);
        await fixture.user.pendingSave;
        expect(fixture.provider.parkingViewState['Lot 10'], isFalse);
        expect(fixture.provider.selectedLots, 10);
        fixture.provider.toggleLot('Lot 0', 10);
        await fixture.user.pendingSave;
        expect(fixture.provider.selectedLots, 9);
        fixture.provider.toggleLot('Lot 10', 9);
        await fixture.user.pendingSave;
        expect(fixture.provider.selectedLots, 10);
        final saved = Hive.box<UserProfileModel?>('UserProfileModel').get('UserProfileModel')!;
        expect(saved.selectedParkingLots!['Lot 0'], isFalse);
        expect(saved.selectedParkingLots!['Lot 10'], isTrue);
        expect(fixture.provider.getStructuresByNeighborhood().keys, ['North', 'South']);
      }),
    );
  });

  test('full load fetches lots and spot types once and applies defaults', () async {
    await _withParking((fixture) async {
      await fixture.fetch();

      expect(fixture.statusRequestCount, 1);
      expect(fixture.spotRequestCount, 1);
      expect(fixture.provider.error, isNull);
      expect(fixture.provider.refreshFailed, isFalse);
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.provider.lastUpdated, isNotNull);
      expect(fixture.provider.parkingModels.map((model) => model.locationName), ['Athena', 'Scholars']);
      expect(fixture.provider.parkingViewState, {'Athena': true, 'Scholars': false});
      expect(fixture.provider.selectedLots, 1);
      expect(fixture.provider.spotTypesState, {'A': true, 'B': true, 'S': true});
      expect(fixture.provider.spotTypeMap.keys, unorderedEquals(['A', 'B', 'S']));
      expect(fixture.provider.selectedSpots, 3);
    });
  });

  test('silent refresh updates numbers without resetting selections or spot filters', () async {
    await _withParking((fixture) async {
      await fixture.fetch();
      final lastUpdated = fixture.provider.lastUpdated;

      // A poll must not re-apply stored preferences; it only keeps the live state.
      fixture.user.userProfileModel.selectedParkingLots = {'Athena': false, 'Scholars': true};
      fixture.lots.first.open = 55;

      await fixture.refresh(silent: true);

      expect(fixture.statusRequestCount, 2);
      expect(fixture.spotRequestCount, 1, reason: 'occupancy refreshes never refetch spot types');
      expect(fixture.provider.parkingViewState, {'Athena': true, 'Scholars': false});
      expect(fixture.provider.selectedLots, 1);
      expect(fixture.provider.spotTypesState, {'A': true, 'B': true, 'S': true});
      expect(fixture.provider.selectedSpots, 3);
      expect(fixture.provider.getApproxNumOfOpenSpots('Athena')['Open'], 165, reason: '55 open per spot type');
      expect(fixture.provider.lastUpdated!.isAfter(lastUpdated!), isTrue);
    });
  });

  test('manual reload reapplies saved lot and spot selections', () async {
    await _withParking((fixture) async {
      await fixture.fetch();
      fixture.user.userProfileModel.selectedParkingLots = {'Scholars': true};
      fixture.user.userProfileModel.selectedParkingSpots = {'A': true, 'S': false};

      await fixture.fetch();

      expect(fixture.provider.parkingViewState, {'Athena': false, 'Scholars': true});
      expect(fixture.provider.selectedLots, 1);
      expect(fixture.provider.spotTypesState, {'A': true, 'B': false, 'S': false});
      expect(fixture.provider.selectedSpots, 1);
    });
  });

  test('automatic parking refreshes are limited to once a minute and manual reloads bypass the limit', () async {
    var now = DateTime(2026, 1, 1, 12);
    await _withParking((fixture) async {
      await fixture.fetch(force: false);
      expect(fixture.statusRequestCount, 1);
      expect(fixture.spotRequestCount, 1);

      now = now.add(const Duration(seconds: 59));
      await fixture.fetch(force: false);
      await fixture.refresh(silent: true, force: false);
      expect(fixture.statusRequestCount, 1);
      expect(fixture.spotRequestCount, 1);

      now = now.add(const Duration(seconds: 1));
      await fixture.refresh(silent: true, force: false);
      expect(fixture.statusRequestCount, 2);
      expect(fixture.spotRequestCount, 1);

      await fixture.refresh(silent: true, force: false);
      expect(fixture.statusRequestCount, 2);

      await fixture.fetch(force: true);
      expect(fixture.statusRequestCount, 3);
      expect(fixture.spotRequestCount, 2);

      await fixture.refresh(silent: true, force: false);
      expect(fixture.statusRequestCount, 3);
      expect(fixture.spotRequestCount, 2);
    }, clock: () => now);
  });

  test('failed silent refresh keeps the last good data and reports a soft failure until recovery', () async {
    await _withParking((fixture) async {
      await fixture.fetch();
      final firstModel = fixture.provider.parkingModels.first;
      final lastUpdated = fixture.provider.lastUpdated;

      fixture.statusCode = 503;
      await fixture.refresh(silent: true);

      expect(fixture.provider.refreshFailed, isTrue);
      expect(fixture.provider.error, isNull);
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.provider.parkingModels.first, same(firstModel));
      expect(fixture.provider.lastUpdated, same(lastUpdated));
      expect(fixture.provider.selectedLots, 1);

      fixture.statusCode = 200;
      await fixture.refresh(silent: true);
      expect(fixture.provider.refreshFailed, isFalse);
      expect(fixture.provider.lastUpdated!.isAfter(lastUpdated!), isTrue);
    });
  });

  test('failed manual refresh surfaces the error instead of dropping cached lots', () async {
    await _withParking((fixture) async {
      await fixture.fetch();
      fixture.statusCode = 503;

      await fixture.refresh();

      expect(fixture.provider.error, isNotNull);
      expect(fixture.provider.refreshFailed, isTrue);
      expect(fixture.provider.isLoading, isFalse);
      expect(fixture.provider.parkingModels.map((model) => model.locationName), ['Athena', 'Scholars']);
    });
  });

  test('initial failure reports an error and leaves no timestamps behind', () async {
    await _withParking((fixture) async {
      fixture.statusCode = 503;

      await fixture.fetch();

      expect(fixture.provider.error, isNotNull);
      expect(fixture.provider.refreshFailed, isTrue);
      expect(fixture.provider.lastUpdated, isNull);
      expect(fixture.provider.parkingModels, isEmpty);
      expect(fixture.provider.selectedLots, 0);
      expect(fixture.provider.isLoading, isFalse);
    });
  });

  for (final useSavedSelection in [false, true]) {
    test('silent recovery after an initial failure applies ${useSavedSelection ? 'saved' : 'default'} lots', () async {
      await _withParking((fixture) async {
        if (useSavedSelection) fixture.user.userProfileModel.selectedParkingLots = {'Scholars': true};
        fixture.statusCode = 503;
        await fixture.fetch();
        expect(fixture.provider.error, isNotNull);
        expect(fixture.provider.lastUpdated, isNull);

        fixture.statusCode = 200;
        await fixture.refresh(silent: true);

        expect(fixture.provider.error, isNull);
        expect(fixture.provider.refreshFailed, isFalse);
        expect(fixture.provider.lastUpdated, isNotNull);
        expect(fixture.provider.parkingViewState, {'Athena': !useSavedSelection, 'Scholars': useSavedSelection});
        expect(fixture.provider.selectedLots, 1);
        expect(fixture.provider.spotTypesState, {'A': true, 'B': true, 'S': true});
        expect(fixture.spotRequestCount, 1);
      });
    });
  }

  test('silent recovery after a failed reload clears the error and preserves live selections', () async {
    await _withParking((fixture) async {
      fixture.user.userProfileModel.selectedParkingSpots = {'A': true};
      await fixture.fetch();
      final lastUpdated = fixture.provider.lastUpdated;
      fixture.user.userProfileModel.selectedParkingLots = {'Scholars': true};
      fixture.statusCode = 503;
      await fixture.fetch();
      expect(fixture.provider.error, isNotNull);

      fixture.statusCode = 200;
      fixture.lots.first.open = 55;
      await fixture.refresh(silent: true);

      expect(fixture.provider.error, isNull);
      expect(fixture.provider.refreshFailed, isFalse);
      expect(fixture.provider.lastUpdated!.isAfter(lastUpdated!), isTrue);
      expect(fixture.provider.parkingViewState, {'Athena': true, 'Scholars': false});
      expect(fixture.provider.selectedLots, 1);
      expect(fixture.provider.spotTypesState, {'A': true, 'B': false, 'S': false});
      expect(fixture.provider.selectedSpots, 1);
      expect(fixture.provider.getApproxNumOfOpenSpots('Athena')['Open'], 165);
      expect(fixture.spotRequestCount, 2);
    });
  });

  test('silent lot recovery preserves an unresolved spot type error', () async {
    await _withParking((fixture) async {
      fixture.statusCode = fixture.spotStatusCode = 503;
      await fixture.fetch();
      final spotError = fixture.provider.error;
      expect(spotError, isNotNull);

      fixture.statusCode = 200;
      await fixture.refresh(silent: true);

      expect(fixture.provider.error, spotError);
      expect(fixture.provider.refreshFailed, isFalse);
      expect(fixture.provider.lastUpdated, isNotNull);
      expect(fixture.spotRequestCount, 1);
    });
  });

  test('refreshes drop lots the API stops returning and add new lots unselected', () async {
    await _withParking((fixture) async {
      await fixture.fetch();
      fixture.lots = [_Lot('Athena', 'Athena'), _Lot('Gilman', 'Gilman')];

      await fixture.refresh(silent: true);

      expect(fixture.provider.parkingViewState, {'Athena': true, 'Gilman': false});
      expect(fixture.provider.selectedLots, 1);
      expect(fixture.provider.parkingModels.map((model) => model.locationName), ['Athena', 'Gilman']);
    });
  });

  for (final firstSilent in [false, true]) {
    for (final secondSilent in [false, true]) {
      test(
        'overlapping ${firstSilent ? 'silent' : 'manual'} and ${secondSilent ? 'silent' : 'manual'} refreshes use one request',
        () async {
          await _withParking((fixture) async {
            await fixture.fetch();

            fixture.requestStarted = Completer<void>();
            fixture.responseGate = Completer<void>();
            final first = fixture.refresh(silent: firstSilent);
            await fixture.requestStarted!.future.timeout(const Duration(seconds: 5));

            final second = fixture.refresh(silent: secondSilent);
            final loadingBeforeResponse = fixture.provider.isLoading;
            fixture.responseGate!.complete();
            await Future.wait([first, second]);

            expect(fixture.statusRequestCount, 2);
            expect(loadingBeforeResponse, !firstSilent);
            expect(fixture.provider.isLoading, isFalse);
            expect(fixture.provider.parkingViewState, {'Athena': true, 'Scholars': false});

            // Once the active request finishes, a new refresh must be accepted.
            fixture.lots.first.open = 44;
            await fixture.refresh(silent: secondSilent);
            expect(fixture.statusRequestCount, 3);
            expect(fixture.provider.getApproxNumOfOpenSpots('Athena')['Open'], 132);
          });
        },
      );
    }
  }
}

// Use loopback HTTP to exercise the real services without production endpoints.
// Flutter otherwise blocks test HTTP.
class _LocalHttpOverrides extends HttpOverrides {}

Future<void> _withParking(Future<void> Function(_ParkingFixture) verify, {DateTime Function()? clock}) =>
    HttpOverrides.runZoned(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      dotenv.testLoad(
        fileInput:
            'DEFAULT_TIMEOUT=5000\n'
            'PARKING_SERVICE_API_ENDPOINT=http://127.0.0.1:${server.port}/parking\n'
            'SPOT_TYPES_ENDPOINT=http://127.0.0.1:${server.port}/spots',
      );
      final user = _SavingUser();
      final fixture = _ParkingFixture(ParkingDataProvider(clock: clock)..userDataProvider = user, user);
      server.listen((request) async {
        final path = request.uri.path;
        if (path == '/parking/status') {
          fixture.statusRequestCount++;
          final started = fixture.requestStarted;
          if (started != null && !started.isCompleted) started.complete();
          await fixture.responseGate?.future;
          request.response.statusCode = fixture.statusCode;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            fixture.statusCode == 200
                ? jsonEncode(fixture.lots.map((lot) => lot.toJson()).toList())
                : jsonEncode({'error': 'unavailable'}),
          );
        } else if (path == '/spots') {
          fixture.spotRequestCount++;
          request.response.statusCode = fixture.spotStatusCode;
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'spots': [
                for (final key in ['A', 'B', 'S'])
                  {
                    'key': key,
                    'name': 'Spot $key',
                    'logo_background_color': '#000000',
                    'logo_text': key,
                    'logo_text_color': '#FFFFFF',
                  },
              ],
            }),
          );
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
      try {
        await verify(fixture);
      } finally {
        await user.pendingSave;
        fixture.provider.dispose();
        user.dispose();
        await server.close(force: true);
        dotenv.clean();
      }
    }, createHttpClient: (context) => _LocalHttpOverrides().createHttpClient(context));

class _ParkingFixture {
  _ParkingFixture(this.provider, this.user);

  final ParkingDataProvider provider;
  final _SavingUser user;
  int statusCode = 200;
  int spotStatusCode = 200;
  int statusRequestCount = 0;
  int spotRequestCount = 0;
  List<_Lot> lots = [_Lot('Athena', 'Athena'), _Lot('Scholars', 'Scholars')];
  Completer<void>? requestStarted;
  Completer<void>? responseGate;

  Future<void> fetch({bool force = true}) =>
      provider.fetchParkingData(force: force).timeout(const Duration(seconds: 5));

  Future<void> refresh({bool silent = false, bool force = true}) =>
      provider.refreshParkingLots(silent: silent, force: force).timeout(const Duration(seconds: 5));
}

class _Lot {
  _Lot(this.locationId, this.locationName, {this.neighborhood = 'Test Neighborhood', this.isStructure = true});

  final String locationId;
  final String locationName;
  final String neighborhood;
  final bool isStructure;
  int open = 10;
  int total = 100;

  Map<String, dynamic> toJson() => {
    'LocationId': locationId,
    'LocationName': locationName,
    'LocationContext': 'Test Context',
    'LocationProvider': 'Indect',
    'neighborhood': neighborhood,
    'isStructure': isStructure,
    'Availability': {
      for (final spot in ['A', 'B', 'S']) spot: {'Open': open, 'Total': total},
    },
  };
}

Future<void> _withProfileCache(Future<void> Function() verify) async {
  final directory = await Directory.systemTemp.createTemp('parking_profile_test_');
  Hive.init(directory.path);
  if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(UserProfileModelAdapter());
  try {
    await verify();
  } finally {
    await Hive.close();
    await directory.delete(recursive: true);
  }
}

class _SavingUser extends UserDataProvider {
  Future? pendingSave;

  @override
  Future postUserProfile(UserProfileModel profile) => pendingSave = super.postUserProfile(profile);
}
