import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
import '../models/hospital.dart';

/// Lightweight reverse geocoder & nearby hospital lookup using OpenStreetMap
/// Overpass (primary) and Nominatim (fallback) with no extra dependencies.
class GeocodingService {
  GeocodingService._();

  static Future<String?> reverseGeocode(double lat, double lng) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?format=jsonv2&lat=$lat&lon=$lng&zoom=17&addressdetails=1',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'digwarn-clearlane-app/1.0');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;

      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;

      final addr = decoded['address'];
      if (addr is Map<String, dynamic>) {
        final road = (addr['road'] ??
                addr['pedestrian'] ??
                addr['neighbourhood'] ??
                addr['suburb'])
            ?.toString();
        final area = (addr['suburb'] ??
                addr['city_district'] ??
                addr['neighbourhood'] ??
                addr['city'] ??
                addr['town'] ??
                addr['village'])
            ?.toString();
        final parts = <String>[
          if (road != null && road.isNotEmpty) road,
          if (area != null && area.isNotEmpty && area != road) area,
        ];
        if (parts.isNotEmpty) return parts.join(', ');
      }

      final display = decoded['display_name']?.toString();
      if (display != null && display.isNotEmpty) {
        final segments = display.split(',').map((s) => s.trim()).toList();
        return segments.take(2).join(', ');
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static double _distanceKm(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  /// Fetches all nearby OSM hospitals within [radiusMeters] (default 10 km),
  /// sorted nearest-first. Uses Overpass API first and falls back to Nominatim.
  static Future<List<Hospital>> fetchNearbyHospitals(
    double lat,
    double lng, {
    int radiusMeters = 10000,
    int maxResults = 40,
  }) async {
    final overpass = await _fetchFromOverpass(
      lat,
      lng,
      radiusMeters: radiusMeters,
      maxResults: maxResults,
    );
    if (overpass.isNotEmpty) return overpass;
    return _fetchFromNominatim(lat, lng, maxResults: maxResults);
  }

  static Future<List<Hospital>> _fetchFromOverpass(
    double lat,
    double lng, {
    required int radiusMeters,
    required int maxResults,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 7);
    try {
      final query = '[out:json][timeout:12];'
          '('
          'node["amenity"="hospital"](around:$radiusMeters,$lat,$lng);'
          'way["amenity"="hospital"](around:$radiusMeters,$lat,$lng);'
          'relation["amenity"="hospital"](around:$radiusMeters,$lat,$lng);'
          ');'
          'out center tags;';
      final uri = Uri.parse(
        'https://overpass-api.de/api/interpreter'
        '?data=${Uri.encodeQueryComponent(query)}',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'digwarn-clearlane-app/1.0');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const [];

      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return const [];
      final elements = decoded['elements'];
      if (elements is! List) return const [];

      final seen = <String>{};
      final rawHospitals = <_RawHospital>[];
      for (final el in elements) {
        if (el is! Map<String, dynamic>) continue;
        final tags = el['tags'];
        if (tags is! Map<String, dynamic>) continue;

        final name = tags['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        final key = name.toLowerCase();
        if (!seen.add(key)) continue;

        double? hLat = (el['lat'] as num?)?.toDouble();
        double? hLng = (el['lon'] as num?)?.toDouble();
        if (hLat == null || hLng == null) {
          final center = el['center'];
          if (center is Map<String, dynamic>) {
            hLat = (center['lat'] as num?)?.toDouble();
            hLng = (center['lon'] as num?)?.toDouble();
          }
        }
        if (hLat == null || hLng == null) continue;

        final distKm = _distanceKm(lat, lng, hLat, hLng);
        final hasEmergency = tags['emergency']?.toString().toLowerCase() == 'yes';
        final speciality = tags['healthcare:speciality']?.toString().trim();
        final desc = hasEmergency
            ? 'Emergency Department · 24/7'
            : (speciality != null && speciality.isNotEmpty)
                ? speciality.replaceAll(';', ' · ')
                : 'Hospital · OSM';

        rawHospitals.add(
          _RawHospital(
            id: 'osm_${el['id']}',
            name: name,
            specialty: desc,
            distKm: distKm,
            hasEmergency: hasEmergency,
            position: LatLng(hLat, hLng),
          ),
        );
      }

      rawHospitals.sort((a, b) => a.distKm.compareTo(b.distKm));
      final trimmed = rawHospitals.take(maxResults).toList();

      return List<Hospital>.generate(trimmed.length, (i) {
        final r = trimmed[i];
        final etaMin = (r.distKm / 0.55).ceil().clamp(1, 60);
        final shortName =
            r.name.length > 22 ? '${r.name.substring(0, 20).trim()}…' : r.name;
        return Hospital(
          id: r.id,
          code: 'H${i + 1}',
          name: r.name,
          shortName: shortName,
          specialty: r.specialty,
          etaMinutes: etaMin,
          distanceKm: r.distKm,
          erBaysOpen: r.hasEmergency ? 3 : 2,
          statusLabel: r.hasEmergency ? 'Emergency Ready' : 'Nearby Hospital',
          isTraumaLevel1: r.hasEmergency,
          position: r.position,
        );
      });
    } catch (_) {
      return const [];
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<Hospital>> _fetchFromNominatim(
    double lat,
    double lng, {
    required int maxResults,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      const delta = 0.09;
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?q=hospital&format=jsonv2&bounded=1'
        '&viewbox=${lng - delta},${lat + delta},${lng + delta},${lat - delta}'
        '&limit=$maxResults',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'digwarn-clearlane-app/1.0');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return const [];

      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! List) return const [];

      final results = <Hospital>[];
      final seenNames = <String>{};
      int idx = 1;
      for (final raw in decoded) {
        if (raw is! Map<String, dynamic>) continue;
        final hLat = double.tryParse(raw['lat']?.toString() ?? '');
        final hLng = double.tryParse(raw['lon']?.toString() ?? '');
        if (hLat == null || hLng == null) continue;
        final display = raw['name']?.toString().trim().isNotEmpty == true
            ? raw['name'].toString().trim()
            : (raw['display_name']?.toString().split(',').first.trim() ?? '');
        if (display.isEmpty || !seenNames.add(display.toLowerCase())) continue;

        final distKm = _distanceKm(lat, lng, hLat, hLng);
        final etaMin = (distKm / 0.55).ceil().clamp(1, 60);
        final shortName =
            display.length > 22 ? '${display.substring(0, 20).trim()}…' : display;

        results.add(
          Hospital(
            id: 'nom_$idx',
            code: 'H$idx',
            name: display,
            shortName: shortName,
            specialty: 'Hospital · OSM',
            etaMinutes: etaMin,
            distanceKm: distKm,
            erBaysOpen: 2,
            statusLabel: 'Nearby Hospital',
            isTraumaLevel1: idx == 1,
            position: LatLng(hLat, hLng),
          ),
        );
        idx++;
      }
      results.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      return results;
    } catch (_) {
      return const [];
    } finally {
      client.close(force: true);
    }
  }
}

class _RawHospital {
  const _RawHospital({
    required this.id,
    required this.name,
    required this.specialty,
    required this.distKm,
    required this.hasEmergency,
    required this.position,
  });

  final String id;
  final String name;
  final String specialty;
  final double distKm;
  final bool hasEmergency;
  final LatLng position;
}
