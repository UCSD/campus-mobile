import 'dart:convert';

import 'package:campus_mobile_experimental/core/models/esri_map_models/map_search_result.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_config_service.dart';
import 'package:campus_mobile_experimental/core/services/esri_map_services/esrimap_search_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const buildingsByCode = {
    'APM': 'Applied Physics and Mathematics',
    'MALK': 'Brian C. Malk Hall',
    'CTL': 'Catalyst',
    'CENTR': 'Center Hall',
    'COA': 'Coalition',
    'CSB': 'Cognitive Science Building',
    'CICC': 'Copley International Conference Center',
    'FAH': 'Franklin Antonio Hall',
    'GH 242': 'Galbraith Hall',
    'HSS': 'Humanities and Social Sciences',
    'LEDDN': 'Patrick J. Ledden Auditorium',
    'MANDE': 'Mandeville Center',
    'MCGIL': 'McGill Hall',
    'MOS': 'Mosaic',
    'PCYNH': 'Pepper Canyon Hall',
    'PETER': 'Peterson Hall',
    'PODEM': 'Podemos',
    'PRICE': 'Price Center West',
    'RWAC': 'Ridge Walk Academic Building',
    'RBC': 'Robinson Building 2 - Auditorium',
    'SSB': 'Social Sciences Building',
    'SOLIS': 'Solis Hall',
    'WLH': 'Warren Lecture Hall',
    'YORK': 'York Hall',
    'WFH': 'Wells Fargo Hall',
    'PACIF': 'Pacific Hall',
    'UREY': 'Urey Hall',
    'MNDLR': 'Mandler Hall',
    'CCC': 'UCSD Cross Cultural Center',
    'TATA': 'Tata Hall',
    'JEANN': 'Jeannie Hall',
    'SEQUO': 'Sequoyah Hall',
    'QI': 'Qualcomm Institute Auditorium',
    'EBU3A': 'Powell-Focht Bioengineering Hall',
    'BSB': 'Biomedical Sciences Building',
    'ACTRI': 'Altman Clinical & Translational Research Institute',
    'HSEC': 'Health Sciences Education Center Auditorium',
    'EBU3B': 'Computer Science and Engineering Building',
    'EBU1': 'Jacobs Hall',
  };

  const auditoriumsWithoutCodes = [
    'Hojel Auditorium',
    'Price Center Theater',
    'Goldberg Hall',
    'Sumner Auditorium',
    'Mandeville Auditorium',
    'Beyster Auditorium',
    'Great Hall',
  ];

  test('Lecture Halls returns exactly the curated lecture halls and auditoriums without HTTP requests', () async {
    var requests = 0;
    await http.runWithClient(
      () async {
        final results = await EsriMapSearchService.fetchLectureHallResults();
        expect(
          results.map((result) => result.name),
          unorderedEquals([...buildingsByCode.values.toSet(), ...auditoriumsWithoutCodes]),
        );
        expect(results, hasLength(46));
        expect(results.every((result) => result.source == MapSearchSource.building), isTrue);
        expect(results.every((result) => result.latitude != 0 && result.longitude != 0), isTrue);
        expect(
          results
              .expand((result) => result.subtitle.split('/').map((code) => code.trim()))
              .where((code) => code.isNotEmpty),
          unorderedEquals(buildingsByCode.keys),
        );
        for (final name in auditoriumsWithoutCodes) {
          expect(results.singleWhere((result) => result.name == name).subtitle, isEmpty);
        }
        final hss = results.singleWhere((result) => result.name == 'Humanities and Social Sciences');
        final leddn = results.singleWhere((result) => result.name == 'Patrick J. Ledden Auditorium');
        expect(hss.subtitle, 'HSS');
        expect(leddn.subtitle, 'LEDDN');
        expect((leddn.latitude, leddn.longitude), isNot((hss.latitude, hss.longitude)));
      },
      () => MockClient((request) async {
        requests++;
        return http.Response('Unavailable', 503);
      }),
    );
    expect(requests, 0);
  });

  test('all supplied codes and lecture-hall or auditorium names resolve locally', () async {
    var requests = 0;
    await http.runWithClient(
      () async {
        for (final entry in buildingsByCode.entries) {
          final results = await EsriMapSearchService.fetchSearchResults(' ${entry.key.toLowerCase()} ');
          expect(results.map((result) => result.name), [entry.value], reason: entry.key);
        }
        for (final name in {...buildingsByCode.values, ...auditoriumsWithoutCodes}) {
          final results = await EsriMapSearchService.fetchSearchResults(name);
          expect(results.map((result) => result.name), [name]);
        }
        for (final query in ['GH', 'gh242', 'GH   242']) {
          final results = await EsriMapSearchService.fetchSearchResults(query);
          expect(results.map((result) => result.name), ['Galbraith Hall']);
        }
      },
      () => MockClient((request) async {
        requests++;
        return http.Response('Unavailable', 503);
      }),
    );
    expect(requests, 0);
  });

  test('unrelated text searches keep the building and POI backend requests', () async {
    final paths = <String>[];
    await http.runWithClient(
      () async {
        final results = await EsriMapSearchService.fetchSearchResults('bookstore');
        expect(results.map((result) => result.name), ['Bookstore']);
      },
      () => MockClient((request) async {
        paths.add(request.url.path);
        expect(request.url.queryParameters['q'], 'bookstore');
        return http.Response(
          jsonEncode({
            'results': request.url.path.endsWith('/buildings')
                ? [
                    {'name': 'Bookstore', 'latitude': 32.88, 'longitude': -117.23},
                  ]
                : [],
          }),
          200,
        );
      }),
    );
    expect(paths.where((path) => path.endsWith('/buildings')), hasLength(1));
    expect(paths.where((path) => path.endsWith('/poi')), hasLength(1));
  });

  test('bundled configuration includes Lecture Halls as the fifth quick search', () async {
    final json =
        jsonDecode(await rootBundle.loadString(EsriMapConfigService.ASSET_FALLBACK_PATH)) as Map<String, dynamic>;
    final categories = json['searchCategories'] as List;
    expect(categories.map((category) => category['label']), [
      'Food',
      'Study',
      'Parking',
      'Recreation',
      'Lecture Halls',
    ]);
    expect(categories.last['poiClass'], EsriMapSearchService.LECTURE_HALLS_CLASS);
    expect(categories.last['icon'], 'school');
  });
}
