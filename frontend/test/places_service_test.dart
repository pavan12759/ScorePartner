import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scorepatner/core/theme/app_theme.dart';
import 'package:scorepatner/data/services/places_service.dart';
import 'package:scorepatner/presentation/widgets/places_autocomplete_field.dart';

Widget _wrapWidget(Widget child) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    minTextAdapt: true,
    builder: (context, _) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    PlacesService.instance.clearCache();
  });

  test('searchPlaces uses ArcGIS fast suggest + findAddressCandidates and supplements with Nominatim', () async {
    var arcgisSuggestHits = 0;
    var arcgisDetailsHits = 0;
    var nominatimHits = 0;
    var photonHits = 0;

    final client = MockClient((request) async {
      if (request.url.host == 'geocode.arcgis.com' &&
          request.url.path.endsWith('/suggest')) {
        arcgisSuggestHits++;
        expect(request.url.queryParameters['countryCode'], 'IND');
        final category = request.url.queryParameters['category'];
        if (category == 'Sports and Recreation') {
          return http.Response(
            jsonEncode({
              'suggestions': [
                {
                  'text': 'Wankhede Stadium, Churchgate, Mumbai, Maharashtra, IND',
                  'magicKey': 'key-wankhede',
                  'isCollection': false,
                },
                {
                  'text': 'Sports Complex Category',
                  'magicKey': 'key-collection',
                  'isCollection': true,
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'suggestions': [
              {
                'text': 'Brabourne Stadium, Churchgate, Mumbai, Maharashtra, IND',
                'magicKey': 'key-brabourne',
                'isCollection': false,
              },
            ],
          }),
          200,
        );
      }

      if (request.url.host == 'geocode.arcgis.com' &&
          request.url.path.endsWith('/findAddressCandidates')) {
        arcgisDetailsHits++;
        expect(request.url.queryParameters['magicKey'], 'key-wankhede');
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'address': 'Wankhede Stadium, Churchgate, Mumbai, Maharashtra, IND',
                'location': {'x': 72.8257489, 'y': 18.9388528},
              },
            ],
          }),
          200,
        );
      }

      if (request.url.host == 'nominatim.openstreetmap.org') {
        nominatimHits++;
        expect(request.url.queryParameters['countrycodes'], 'in');
        return http.Response(
          jsonEncode([
            {
              'place_id': 901,
              'lat': '19.0596',
              'lon': '72.8479',
              'category': 'leisure',
              'type': 'sports_centre',
              'name': 'Mumbai Cricket Association Ground',
              'display_name': 'Mumbai Cricket Association Ground, Bandra Kurla Complex, Mumbai, Maharashtra, India',
              'address': {
                'suburb': 'Bandra Kurla Complex',
                'city': 'Mumbai',
                'state': 'Maharashtra',
                'country': 'India',
                'country_code': 'in',
              },
            },
          ]),
          200,
        );
      }

      if (request.url.host == 'photon.komoot.io') {
        photonHits++;
      }
      return http.Response('{}', 200);
    });

    await http.runWithClient(() async {
      final results = await PlacesService.instance.searchPlaces(
        'Mumbai',
        prioritizeGrounds: true,
      );

      expect(results.length, 3);
      expect(results.any((p) => p.mainText == 'Sports Complex Category'), isFalse);
      expect(results.first.mainText, 'Mumbai Cricket Association Ground');
      expect(results.any((p) => p.mainText == 'Wankhede Stadium'), isTrue);
      expect(results.any((p) => p.mainText == 'Brabourne Stadium'), isTrue);
      expect(
        results.firstWhere((p) => p.mainText == 'Wankhede Stadium').secondaryText,
        'Churchgate, Mumbai, Maharashtra, India',
      );

      final wankhede = results.firstWhere((p) => p.mainText == 'Wankhede Stadium');
      final details = await PlacesService.instance.getPlaceDetails(wankhede.placeId);
      expect(details, isNotNull);
      expect(details!.latitude, closeTo(18.9388528, 0.00001));
      expect(details.longitude, closeTo(72.8257489, 0.00001));

      // Cached place details should not re-hit ArcGIS
      final cachedDetails = await PlacesService.instance.getPlaceDetails(wankhede.placeId);
      expect(cachedDetails, isNotNull);
    }, () => client);

    expect(arcgisSuggestHits, 2);
    expect(arcgisDetailsHits, 1);
    expect(nominatimHits, 1);
    expect(photonHits, 0);
  });

  test('circuit breaker skips failing Photon on subsequent searches and falls back to Open-Meteo', () async {
    var photonHits = 0;
    var openMeteoHits = 0;

    final client = MockClient((request) async {
      if (request.url.host == 'geocode.arcgis.com') {
        return http.Response(jsonEncode({'error': {'code': 499}}), 200);
      }
      if (request.url.host == 'nominatim.openstreetmap.org') {
        return http.Response('Too Many Requests', 429);
      }
      if (request.url.host == 'photon.komoot.io') {
        photonHits++;
        throw TimeoutException('Simulated timeout');
      }
      if (request.url.host == 'geocoding-api.open-meteo.com') {
        openMeteoHits++;
        expect(request.url.queryParameters['countryCode'], 'IN');
        return http.Response(
          jsonEncode({
            'results': [
              {
                'id': 1269843,
                'name': 'Hyderabad',
                'latitude': 17.38405,
                'longitude': 78.45636,
                'country_code': 'IN',
                'country': 'India',
                'admin1': 'Telangana',
                'admin2': 'Hyderabad',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    await http.runWithClient(() async {
      final first = await PlacesService.instance.searchPlaces('Hyderabad');
      expect(first.length, 1);
      expect(first.first.mainText, 'Hyderabad');
      expect(first.first.secondaryText, 'Telangana, India');

      // Second distinct query while Photon & ArcGIS & Nominatim are in cooldown
      final second = await PlacesService.instance.searchPlaces('Warangal');
      expect(second.length, 1);
    }, () => client);

    expect(photonHits, 1);
    expect(openMeteoHits, 2);
  });

  test('searchPlaces skips network for empty queries', () async {
    var hits = 0;
    final client = MockClient((request) async {
      hits++;
      return http.Response('{}', 200);
    });

    await http.runWithClient(() async {
      expect(await PlacesService.instance.searchPlaces('   '), isEmpty);
    }, () => client);

    expect(hits, 0);
  });

  testWidgets('PlacesAutocompleteField resolves ArcGIS suggestion coordinates on tap and clears on edit', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    String? selectedName;
    String? selectedAddress;
    double? selectedLat;
    double? selectedLng;

    final client = MockClient((request) async {
      if (request.url.host == 'geocode.arcgis.com' &&
          request.url.path.endsWith('/suggest')) {
        return http.Response(
          jsonEncode({
            'suggestions': [
              if (request.url.queryParameters['category'] == 'Sports and Recreation')
                {
                  'text': 'Wankhede Stadium, Churchgate, Mumbai, Maharashtra, IND',
                  'magicKey': 'key-wankhede',
                  'isCollection': false,
                },
            ],
          }),
          200,
        );
      }
      if (request.url.host == 'geocode.arcgis.com' &&
          request.url.path.endsWith('/findAddressCandidates')) {
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'address': 'Wankhede Stadium, Churchgate, Mumbai, Maharashtra, IND',
                'location': {'x': 72.8257489, 'y': 18.9388528},
              },
            ],
          }),
          200,
        );
      }
      if (request.url.host == 'nominatim.openstreetmap.org') {
        return http.Response('[]', 200);
      }
      return http.Response('{}', 200);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        _wrapWidget(
          PlacesAutocompleteField(
            label: 'Venue / Ground',
            hint: 'Search ground name...',
            controller: controller,
            prioritizeGrounds: true,
            onPlaceSelected: (name, address, lat, lng) {
              selectedName = name;
              selectedAddress = address;
              selectedLat = lat;
              selectedLng = lng;
            },
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), 'Wankhede');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.sports_cricket_rounded), findsOneWidget);
      expect(find.text('Wankhede Stadium'), findsOneWidget);
      expect(find.text('Churchgate, Mumbai, Maharashtra, India'), findsOneWidget);

      await tester.tap(find.text('Wankhede Stadium'));
      await tester.pumpAndSettle();

      expect(controller.text, 'Wankhede Stadium');
      expect(selectedName, 'Wankhede Stadium');
      expect(selectedAddress, 'Churchgate, Mumbai, Maharashtra, India');
      expect(selectedLat, closeTo(18.9388528, 0.00001));
      expect(selectedLng, closeTo(72.8257489, 0.00001));

      // Manual edit to custom local ground clears stale coordinates
      await tester.enterText(find.byType(TextFormField), 'Village Turf');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      expect(controller.text, 'Village Turf');
      expect(selectedLat, isNull);
      expect(selectedLng, isNull);
    }, () => client);
  });
}
