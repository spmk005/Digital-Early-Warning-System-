import 'dart:convert';
import 'dart:io';
import 'package:latlong2/latlong.dart';

class RoadRoute {
  const RoadRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;

  double get distanceKm => distanceMeters / 1000.0;
  int get etaMinutes => (durationSeconds / 60.0).ceil().clamp(1, 999);
}

/// Fetches real road-following driving routes from the public OSRM API
/// with no extra package dependencies or API key required.
class RoutingService {
  RoutingService._();

  static Future<RoadRoute?> fetchDrivingRoute(LatLng start, LatLng end) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${start.longitude},${start.latitude};${end.longitude},${end.latitude}'
        '?overview=full&geometries=geojson',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'digwarn-clearlane-app/1.0');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;

      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      final routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) return null;

      final first = routes.first as Map<String, dynamic>;
      final geometry = first['geometry'] as Map<String, dynamic>?;
      final coords = geometry?['coordinates'];
      if (coords is! List || coords.isEmpty) return null;

      final points = <LatLng>[];
      for (final c in coords) {
        if (c is List && c.length >= 2) {
          final lng = (c[0] as num).toDouble();
          final lat = (c[1] as num).toDouble();
          points.add(LatLng(lat, lng));
        }
      }
      if (points.length < 2) return null;

      final distance = (first['distance'] as num?)?.toDouble() ?? 0.0;
      final duration = (first['duration'] as num?)?.toDouble() ?? 0.0;
      return RoadRoute(
        points: points,
        distanceMeters: distance,
        durationSeconds: duration,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
