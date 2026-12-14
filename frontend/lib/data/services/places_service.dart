import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// A place prediction returned by free geocoding providers (ArcGIS / OSM / Open-Meteo).
class PlacePrediction {
  final String placeId;
  final String description;
  final String mainText;
  final String secondaryText;
  final double? latitude;
  final double? longitude;
  final bool isSportsVenue;

  const PlacePrediction({
    required this.placeId,
    required this.description,
    required this.mainText,
    required this.secondaryText,
    this.latitude,
    this.longitude,
    this.isSportsVenue = false,
  });
}

/// Place details with coordinates.
class PlaceDetails {
  final String placeId;
  final String name;
  final String formattedAddress;
  final double latitude;
  final double longitude;

  const PlaceDetails({
    required this.placeId,
    required this.name,
    required this.formattedAddress,
    required this.latitude,
    required this.longitude,
  });
}

/// Free, key-less place & cricket ground autocomplete service scoped to India.
/// Uses ArcGIS World Geocoder (fast CDN) + OpenStreetMap Nominatim for grounds,
/// with circuit-broken Photon and Open-Meteo fallbacks.
class PlacesService {
  PlacesService._();
  static final PlacesService instance = PlacesService._();

  static const int _maxCacheEntries = 100;
  static const int _maxResults = 15;
  static const Duration _arcgisTimeout = Duration(seconds: 4);
  static const Duration _nominatimTimeout = Duration(seconds: 4);
  static const Duration _photonTimeout = Duration(milliseconds: 3500);
  static const Duration _cooldownDuration = Duration(minutes: 2);
  static const Duration _nominatimMinInterval = Duration(milliseconds: 1100);

  // Geographic center & bounding box of India.
  static const String _biasLat = '20.5937';
  static const String _biasLon = '78.9629';
  static const String _indiaBbox = '68.1,6.5,97.4,37.2';

  static const List<String> _sportsOsmTags = [
    'sport:cricket',
    'leisure:stadium',
    'leisure:pitch',
    'leisure:sports_centre',
    'landuse:recreation_ground',
  ];

  final Map<String, List<PlacePrediction>> _searchCache = {};
  final Map<String, PlaceDetails> _detailsCache = {};
  final Map<String, _ArcGisSuggestion> _arcgisSuggestions = {};

  DateTime? _lastNominatimCall;
  DateTime? _arcgisCooldownUntil;
  DateTime? _nominatimCooldownUntil;
  DateTime? _photonCooldownUntil;

  @visibleForTesting
  void clearCache() {
    _searchCache.clear();
    _detailsCache.clear();
    _arcgisSuggestions.clear();
    _lastNominatimCall = null;
    _arcgisCooldownUntil = null;
    _nominatimCooldownUntil = null;
    _photonCooldownUntil = null;
  }

  /// Search for Indian cricket grounds, stadiums, venues, or cities.
  /// When [prioritizeGrounds] is true, runs targeted sports/cricket queries
  /// and ranks cricket grounds & stadiums first.
  Future<List<PlacePrediction>> searchPlaces(
    String query, {
    bool prioritizeGrounds = false,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final cacheKey = '${prioritizeGrounds ? 'g' : 'a'}:${trimmed.toLowerCase()}';
    final cached = _searchCache[cacheKey];
    if (cached != null) return cached;

    final queryLower = trimmed.toLowerCase();
    final hasGroundKeyword = queryLower.contains('cricket') ||
        queryLower.contains('stadium') ||
        queryLower.contains('ground') ||
        queryLower.contains('maidan');

    final merged = <_ScoredCandidate>[];

    // 1. ArcGIS Suggest (fast CDN, no API key required for interactive suggest).
    if (!_isInCooldown(_arcgisCooldownUntil)) {
      final arcgisBatches = await Future.wait([
        _searchArcGisSuggest(
          trimmed,
          category: 'Sports and Recreation',
          maxSuggestions: 12,
        ),
        if (prioritizeGrounds && !hasGroundKeyword)
          _searchArcGisSuggest('$trimmed cricket', maxSuggestions: 8)
        else
          _searchArcGisSuggest(trimmed, maxSuggestions: 10),
      ]);
      for (final batch in arcgisBatches) {
        merged.addAll(batch);
      }
    }

    // 2. OpenStreetMap Nominatim (great for local cricket pitches/maidans in India).
    final sportsCount = merged.where((c) => c.prediction.isSportsVenue).length;
    if ((merged.isEmpty || (prioritizeGrounds && sportsCount < 3)) &&
        !_isInCooldown(_nominatimCooldownUntil)) {
      final nominatimResults = await _searchNominatim(trimmed, waitForRateLimit: merged.isEmpty);
      merged.addAll(nominatimResults);
      if (prioritizeGrounds &&
          !hasGroundKeyword &&
          nominatimResults.where((c) => c.prediction.isSportsVenue).length < 2 &&
          !_isInCooldown(_nominatimCooldownUntil)) {
        merged.addAll(await _searchNominatim('$trimmed cricket'));
      }
    }

    // 3. Last-resort fallbacks only if both ArcGIS and Nominatim returned nothing.
    if (merged.isEmpty) {
      if (!_isInCooldown(_photonCooldownUntil)) {
        merged.addAll(
          await _searchPhotonSingle(
            prioritizeGrounds && !hasGroundKeyword ? '$trimmed cricket' : trimmed,
          ),
        );
      }
      if (merged.isEmpty) {
        merged.addAll(await _searchOpenMeteo(trimmed));
      }
    }

    final results = _rankAndDeduplicate(
      merged,
      queryLower: queryLower,
      prioritizeGrounds: prioritizeGrounds,
    );

    if (results.isNotEmpty) {
      if (_searchCache.length >= _maxCacheEntries) {
        _searchCache.remove(_searchCache.keys.first);
      }
      _searchCache[cacheKey] = results;
      for (final p in results) {
        if (p.latitude != null && p.longitude != null) {
          _detailsCache[p.placeId] = PlaceDetails(
            placeId: p.placeId,
            name: p.mainText,
            formattedAddress: p.description,
            latitude: p.latitude!,
            longitude: p.longitude!,
          );
        }
      }
    }

    return results;
  }

  /// Resolve coordinates for [placeId] (cached immediately or via ArcGIS findAddressCandidates).
  Future<PlaceDetails?> getPlaceDetails(String placeId) async {
    final cached = _detailsCache[placeId];
    if (cached != null) return cached;

    final arcgis = _arcgisSuggestions[placeId];
    if (arcgis == null) return null;

    try {
      final uri = Uri.https(
        'geocode.arcgis.com',
        '/arcgis/rest/services/World/GeocodeServer/findAddressCandidates',
        {
          'SingleLine': arcgis.text,
          'magicKey': arcgis.magicKey,
          'outFields': 'PlaceName,Type',
          'f': 'json',
        },
      );

      final response = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_arcgisTimeout);

      if (response.statusCode != 200) return null;

      final decoded = json.decode(response.body);
      if (decoded is! Map || decoded['candidates'] is! List) return null;

      final candidates = decoded['candidates'] as List;
      if (candidates.isEmpty || candidates.first is! Map) return null;

      final first = candidates.first as Map;
      final location = first['location'];
      if (location is! Map) return null;

      final lng = (location['x'] as num?)?.toDouble();
      final lat = (location['y'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;

      final details = PlaceDetails(
        placeId: placeId,
        name: arcgis.mainText,
        formattedAddress: arcgis.description,
        latitude: lat,
        longitude: lng,
      );
      _detailsCache[placeId] = details;
      return details;
    } catch (e) {
      debugPrint('ArcGIS details error: $e');
      return null;
    }
  }

  Future<List<_ScoredCandidate>> _searchArcGisSuggest(
    String query, {
    String? category,
    int maxSuggestions = 10,
  }) async {
    try {
      final params = <String, String>{
        'text': query,
        'countryCode': 'IND',
        'location': '$_biasLon,$_biasLat',
        'maxSuggestions': '$maxSuggestions',
        'f': 'json',
        'category': ?category,
      };
      final uri = Uri.https(
        'geocode.arcgis.com',
        '/arcgis/rest/services/World/GeocodeServer/suggest',
        params,
      );

      final response = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_arcgisTimeout);

      if (response.statusCode != 200) {
        if (response.statusCode == 401 || response.statusCode == 403) {
          _arcgisCooldownUntil = DateTime.now().add(_cooldownDuration);
        }
        debugPrint('ArcGIS suggest status ${response.statusCode}');
        return [];
      }

      final decoded = json.decode(response.body);
      if (decoded is! Map) return [];
      if (decoded['error'] is Map) {
        final code = (decoded['error'] as Map)['code'];
        if (code == 498 || code == 499 || code == 403) {
          _arcgisCooldownUntil = DateTime.now().add(_cooldownDuration);
        }
        return [];
      }
      if (decoded['suggestions'] is! List) return [];

      final isSportsQuery = category != null;
      return _parseArcGisSuggestions(
        decoded['suggestions'] as List,
        isSportsCategory: isSportsQuery,
      );
    } catch (e) {
      _arcgisCooldownUntil = DateTime.now().add(_cooldownDuration);
      debugPrint('ArcGIS suggest error: $e');
      return [];
    }
  }

  List<_ScoredCandidate> _parseArcGisSuggestions(
    List<dynamic> suggestions, {
    required bool isSportsCategory,
  }) {
    final candidates = <_ScoredCandidate>[];

    for (final raw in suggestions) {
      if (raw is! Map) continue;
      if (raw['isCollection'] == true) continue;

      final text = _clean(raw['text']);
      final magicKey = _clean(raw['magicKey']);
      if (text.isEmpty || magicKey.isEmpty) continue;

      final parts = text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (parts.isEmpty) continue;

      final mainText = parts.first;
      final rest = parts.length > 1 ? parts.sublist(1) : <String>[];
      if (rest.isNotEmpty && rest.last.toUpperCase() == 'IND') {
        rest[rest.length - 1] = 'India';
      }
      final secondaryText = _uniqueParts(rest, exclude: mainText).join(', ');
      final description = secondaryText.isEmpty ? mainText : '$mainText, $secondaryText';

      final placeId = 'arcgis:$magicKey';
      _arcgisSuggestions[placeId] = _ArcGisSuggestion(
        text: text,
        magicKey: magicKey,
        mainText: mainText,
        description: description,
      );

      final isSports = isSportsCategory ||
          _isSportsMatch(osmKey: '', osmValue: '', mainText: mainText);
      final isCity = !isSports && parts.length <= 3;

      candidates.add(
        _ScoredCandidate(
          prediction: PlacePrediction(
            placeId: placeId,
            description: description,
            mainText: mainText,
            secondaryText: secondaryText,
            isSportsVenue: isSports,
          ),
          osmKey: isSportsCategory ? 'leisure' : '',
          osmValue: isSportsCategory ? 'sports_centre' : '',
          isCity: isCity,
        ),
      );
    }

    return candidates;
  }

  Future<List<_ScoredCandidate>> _searchNominatim(
    String query, {
    bool waitForRateLimit = false,
  }) async {
    final now = DateTime.now();
    if (_lastNominatimCall != null) {
      final elapsed = now.difference(_lastNominatimCall!);
      if (elapsed < _nominatimMinInterval) {
        if (!waitForRateLimit) return [];
        await Future.delayed(_nominatimMinInterval - elapsed);
      }
    }
    _lastNominatimCall = DateTime.now();

    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'countrycodes': 'in',
        'format': 'jsonv2',
        'addressdetails': '1',
        'limit': '15',
        'accept-language': 'en',
      });

      final headers = <String, String>{'Accept': 'application/json'};
      if (!kIsWeb) {
        // Nominatim usage policy requires an identifying User-Agent on non-browser clients.
        headers['User-Agent'] = 'ScorePartner/1.0 (https://scorepartner.in)';
      }

      final response =
          await http.get(uri, headers: headers).timeout(_nominatimTimeout);

      if (response.statusCode != 200) {
        if (response.statusCode == 403 || response.statusCode == 429) {
          _nominatimCooldownUntil = DateTime.now().add(_cooldownDuration);
        }
        debugPrint('Nominatim API status ${response.statusCode}');
        return [];
      }

      final decoded = json.decode(response.body);
      if (decoded is! List) return [];

      return _parseNominatimCandidates(decoded);
    } catch (e) {
      _nominatimCooldownUntil = DateTime.now().add(_cooldownDuration);
      debugPrint('Nominatim search error: $e');
      return [];
    }
  }

  Future<List<_ScoredCandidate>> _searchPhotonSingle(String query) async {
    try {
      var response = await http
          .get(
            _buildPhotonUri(query, useCountryCode: true),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(_photonTimeout);

      if (response.statusCode == 400) {
        response = await http
            .get(
              _buildPhotonUri(query, useCountryCode: false),
              headers: const {'Accept': 'application/json'},
            )
            .timeout(_photonTimeout);
      }

      if (response.statusCode != 200) {
        debugPrint('Photon API status ${response.statusCode}');
        return [];
      }

      final decoded = json.decode(response.body);
      if (decoded is! Map || decoded['features'] is! List) return [];

      return _parsePhotonCandidates(decoded['features'] as List);
    } catch (e) {
      _photonCooldownUntil = DateTime.now().add(_cooldownDuration);
      debugPrint('Photon search error: $e');
      return [];
    }
  }

  Uri _buildPhotonUri(String query, {required bool useCountryCode}) {
    final params = <String, dynamic>{
      'q': query,
      'limit': '12',
      'lang': 'en',
      'lat': _biasLat,
      'lon': _biasLon,
      'zoom': '5',
      'location_bias_scale': '0.5',
      if (useCountryCode) 'countrycode': 'IN' else 'bbox': _indiaBbox,
      'osm_tag': _sportsOsmTags,
    };
    return Uri.https('photon.komoot.io', '/api', params);
  }

  Future<List<_ScoredCandidate>> _searchOpenMeteo(String query) async {
    try {
      final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': query,
        'count': '10',
        'language': 'en',
        'countryCode': 'IN',
        'format': 'json',
      });

      final response = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_arcgisTimeout);

      if (response.statusCode != 200) return [];

      final decoded = json.decode(response.body);
      if (decoded is! Map || decoded['results'] is! List) return [];

      final candidates = <_ScoredCandidate>[];
      for (final raw in decoded['results'] as List) {
        if (raw is! Map) continue;
        final lat = (raw['latitude'] as num?)?.toDouble();
        final lng = (raw['longitude'] as num?)?.toDouble();
        final name = _clean(raw['name']);
        if (name.isEmpty || lat == null || lng == null) continue;

        final secondaryText = _uniqueParts(
          [
            _clean(raw['admin2']),
            _clean(raw['admin1']),
            _clean(raw['country']).isEmpty ? 'India' : _clean(raw['country']),
          ],
          exclude: name,
        ).join(', ');

        candidates.add(
          _ScoredCandidate(
            prediction: PlacePrediction(
              placeId: 'openmeteo:${raw['id'] ?? '$lat,$lng'}',
              description: secondaryText.isEmpty ? name : '$name, $secondaryText',
              mainText: name,
              secondaryText: secondaryText,
              latitude: lat,
              longitude: lng,
            ),
            osmKey: 'place',
            osmValue: 'city',
            isCity: true,
          ),
        );
      }
      return candidates;
    } catch (e) {
      debugPrint('Open-Meteo search error: $e');
      return [];
    }
  }

  @visibleForTesting
  static List<PlacePrediction> parsePhotonFeatures(
    List<dynamic> features, {
    String query = '',
    bool prioritizeGrounds = false,
  }) {
    return _rankAndDeduplicate(
      _parsePhotonCandidates(features),
      queryLower: query.trim().toLowerCase(),
      prioritizeGrounds: prioritizeGrounds,
    );
  }

  @visibleForTesting
  static List<PlacePrediction> parseNominatimResults(
    List<dynamic> items, {
    String query = '',
    bool prioritizeGrounds = false,
  }) {
    return _rankAndDeduplicate(
      _parseNominatimCandidates(items),
      queryLower: query.trim().toLowerCase(),
      prioritizeGrounds: prioritizeGrounds,
    );
  }

  static List<_ScoredCandidate> _parsePhotonCandidates(List<dynamic> features) {
    final candidates = <_ScoredCandidate>[];

    for (final raw in features) {
      if (raw is! Map) continue;
      final props = raw['properties'];
      final geometry = raw['geometry'];
      if (props is! Map || geometry is! Map) continue;

      final coords = geometry['coordinates'];
      if (coords is! List || coords.length < 2) continue;
      if (coords[0] is! num || coords[1] is! num) continue;

      // GeoJSON coordinates are [longitude, latitude].
      final lng = (coords[0] as num).toDouble();
      final lat = (coords[1] as num).toDouble();

      final countryCode = _clean(props['countrycode']).toUpperCase();
      final country = _clean(props['country']);
      if (!_isIndiaResult(countryCode, country, lat, lng)) continue;

      final name = _clean(props['name']);
      final street = _joinNonEmpty(
        [_clean(props['housenumber']), _clean(props['street'])],
        ' ',
      );
      final district = _clean(props['district']);
      final locality = _clean(props['locality']);
      final city = _clean(props['city']);
      final county = _clean(props['county']);
      final state = _clean(props['state']);

      final mainText = _firstNonEmpty([
        name,
        street,
        district,
        locality,
        city,
        county,
        state,
        country,
      ]);
      if (mainText.isEmpty) continue;

      final subtitleParts = _uniqueParts(
        [
          if (name.isNotEmpty && street.isNotEmpty && district.isEmpty && city.isEmpty)
            street,
          district,
          locality,
          city,
          if (city.isEmpty) county,
          state,
          country,
        ],
        exclude: mainText,
      );
      final secondaryText = subtitleParts.join(', ');

      final osmKey = _clean(props['osm_key']).toLowerCase();
      final osmValue = _clean(props['osm_value']).toLowerCase();
      final type = _clean(props['type']).toLowerCase();
      final osmType = _clean(props['osm_type']);
      final osmId = props['osm_id'];
      final placeId = osmId != null
          ? 'osm:${osmType.isEmpty ? 'N' : osmType}:$osmId'
          : 'osm:$lat,$lng';

      final isSports = _isSportsMatch(
        osmKey: osmKey,
        osmValue: osmValue,
        mainText: mainText,
      );
      final isCity = _isCityMatch(osmValue: osmValue, type: type);

      candidates.add(
        _ScoredCandidate(
          prediction: PlacePrediction(
            placeId: placeId,
            description: secondaryText.isEmpty ? mainText : '$mainText, $secondaryText',
            mainText: mainText,
            secondaryText: secondaryText,
            latitude: lat,
            longitude: lng,
            isSportsVenue: isSports,
          ),
          osmKey: osmKey,
          osmValue: osmValue,
          isCity: isCity,
        ),
      );
    }

    return candidates;
  }

  static List<_ScoredCandidate> _parseNominatimCandidates(List<dynamic> items) {
    final candidates = <_ScoredCandidate>[];

    for (final raw in items) {
      if (raw is! Map) continue;

      final lat = double.tryParse(raw['lat']?.toString() ?? '');
      final lng = double.tryParse(raw['lon']?.toString() ?? '');
      if (lat == null || lng == null) continue;

      final displayName = _clean(raw['display_name']);
      final displayParts = displayName
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      final address = raw['address'] is Map ? raw['address'] as Map : const {};
      final countryCode = _clean(address['country_code']).toUpperCase();
      final country = _clean(address['country']);
      if (!_isIndiaResult(countryCode, country, lat, lng)) continue;

      final rawName = _clean(raw['name']);
      final mainText = rawName.isNotEmpty
          ? rawName
          : (displayParts.isNotEmpty ? displayParts.first : '');
      if (mainText.isEmpty) continue;

      final cityOrTown = _firstNonEmpty([
        _clean(address['city']),
        _clean(address['town']),
        _clean(address['village']),
      ]);
      final suburb = _firstNonEmpty([
        _clean(address['suburb']),
        _clean(address['neighbourhood']),
      ]);
      final stateDistrict = _clean(address['state_district']);
      final state = _clean(address['state']);

      var subtitleParts = _uniqueParts(
        [
          suburb,
          cityOrTown,
          if (cityOrTown.isEmpty) stateDistrict,
          state,
          country,
        ],
        exclude: mainText,
      );
      if (subtitleParts.isEmpty && displayParts.length > 1) {
        subtitleParts = _uniqueParts(displayParts.sublist(1), exclude: mainText);
      }
      final secondaryText = subtitleParts.join(', ');

      final category = _clean(raw['category']).toLowerCase();
      final type = _clean(raw['type']).toLowerCase();
      final rawPlaceId = raw['place_id'];
      final placeId = rawPlaceId != null
          ? 'nominatim:$rawPlaceId'
          : 'nominatim:$lat,$lng';

      final isSports = _isSportsMatch(
        osmKey: category,
        osmValue: type,
        mainText: mainText,
      );
      final isCity = _isCityMatch(osmValue: type, type: category);

      candidates.add(
        _ScoredCandidate(
          prediction: PlacePrediction(
            placeId: placeId,
            description: secondaryText.isEmpty ? mainText : '$mainText, $secondaryText',
            mainText: mainText,
            secondaryText: secondaryText,
            latitude: lat,
            longitude: lng,
            isSportsVenue: isSports,
          ),
          osmKey: category,
          osmValue: type,
          isCity: isCity,
        ),
      );
    }

    return candidates;
  }

  static List<PlacePrediction> _rankAndDeduplicate(
    List<_ScoredCandidate> candidates, {
    required String queryLower,
    required bool prioritizeGrounds,
  }) {
    final bestByKey = <String, _ScoredCandidate>{};
    for (final c in candidates) {
      final p = c.prediction;
      final dedupKey = '${p.mainText.toLowerCase()}|${p.secondaryText.toLowerCase()}';
      final score = _scoreCandidate(
        c,
        queryLower: queryLower,
        prioritizeGrounds: prioritizeGrounds,
      );
      final scored = c.withScore(score);
      final existing = bestByKey[dedupKey];
      if (existing == null || scored.score > existing.score) {
        bestByKey[dedupKey] = scored;
      }
    }

    final sorted = bestByKey.values.toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    return sorted
        .take(_maxResults)
        .map((c) => c.prediction)
        .toList();
  }

  static int _scoreCandidate(
    _ScoredCandidate c, {
    required String queryLower,
    required bool prioritizeGrounds,
  }) {
    final mainLower = c.prediction.mainText.toLowerCase();
    final isCricket = (c.osmKey == 'sport' && c.osmValue == 'cricket') ||
        mainLower.contains('cricket');
    final isStadium = c.osmValue == 'stadium' || mainLower.contains('stadium');
    final isSports = c.prediction.isSportsVenue;

    var score = 0;
    if (prioritizeGrounds) {
      if (isCricket) {
        score += 120;
      } else if (isStadium) {
        score += 85;
      } else if (isSports) {
        score += 60;
      }
    } else {
      if (c.isCity && queryLower.isNotEmpty && mainLower == queryLower) {
        score += 110;
      } else if (isCricket) {
        score += 95;
      } else if (c.isCity && queryLower.isNotEmpty && mainLower.startsWith(queryLower)) {
        score += 85;
      } else if (isStadium) {
        score += 80;
      } else if (isSports) {
        score += 60;
      } else if (c.isCity) {
        score += 45;
      }
    }

    if (queryLower.isNotEmpty) {
      if (mainLower == queryLower) {
        score += 30;
      } else if (mainLower.startsWith(queryLower)) {
        score += 20;
      } else if (mainLower.contains(queryLower)) {
        score += 10;
      }
    }

    return score;
  }

  static bool _isInCooldown(DateTime? until) {
    return until != null && DateTime.now().isBefore(until);
  }

  static bool _isIndiaResult(
    String countryCode,
    String country,
    double lat,
    double lng,
  ) {
    if (countryCode == 'IN') return true;
    if (countryCode.isNotEmpty) return false;
    if (country.toLowerCase() == 'india') return true;
    return lat >= 6.5 && lat <= 37.5 && lng >= 68.0 && lng <= 97.5;
  }

  static bool _isSportsMatch({
    required String osmKey,
    required String osmValue,
    required String mainText,
  }) {
    if (osmKey == 'sport' ||
        osmValue == 'cricket' ||
        osmValue == 'stadium' ||
        osmValue == 'pitch' ||
        osmValue == 'sports_centre' ||
        osmValue == 'recreation_ground') {
      return true;
    }
    final lower = mainText.toLowerCase();
    return lower.contains('cricket') ||
        lower.contains('stadium') ||
        lower.contains('ground') ||
        lower.contains('maidan') ||
        lower.contains('gymkhana') ||
        lower.contains('oval') ||
        lower.contains('turf');
  }

  static bool _isCityMatch({required String osmValue, required String type}) {
    const cityValues = {
      'city',
      'town',
      'village',
      'suburb',
      'district',
      'state',
      'county',
      'administrative',
    };
    return cityValues.contains(osmValue) || cityValues.contains(type);
  }

  static String _clean(Object? value) => value?.toString().trim() ?? '';

  static String _firstNonEmpty(List<String> values) {
    for (final v in values) {
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static String _joinNonEmpty(List<String> values, String separator) {
    return values.where((v) => v.isNotEmpty).join(separator);
  }

  static List<String> _uniqueParts(List<String> parts, {required String exclude}) {
    final seen = <String>{exclude.toLowerCase()};
    final result = <String>[];
    for (final part in parts) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed.toLowerCase())) {
        result.add(trimmed);
      }
    }
    return result;
  }
}

class _ArcGisSuggestion {
  final String text;
  final String magicKey;
  final String mainText;
  final String description;

  const _ArcGisSuggestion({
    required this.text,
    required this.magicKey,
    required this.mainText,
    required this.description,
  });
}

class _ScoredCandidate {
  final PlacePrediction prediction;
  final String osmKey;
  final String osmValue;
  final bool isCity;
  final int score;

  const _ScoredCandidate({
    required this.prediction,
    required this.osmKey,
    required this.osmValue,
    required this.isCity,
    this.score = 0,
  });

  _ScoredCandidate withScore(int score) {
    return _ScoredCandidate(
      prediction: prediction,
      osmKey: osmKey,
      osmValue: osmValue,
      isCity: isCity,
      score: score,
    );
  }
}
