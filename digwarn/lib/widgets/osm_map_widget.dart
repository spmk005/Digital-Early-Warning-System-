import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class OsmMapWidget extends StatelessWidget {
  const OsmMapWidget({
    super.key,
    required this.currentPosition,
    this.isAmbulance = false,
    this.heading = 0.0,
    this.rotateWithMap = false,
    this.destination,
    this.routePoints = const [],
    this.routeColor = Colors.blue,
    this.initialZoom = 15,
    this.onTap,
    this.onPositionChanged,
    this.onMapReady,
    this.mapController,
  });

  final LatLng currentPosition;
  final bool isAmbulance;
  final double heading;
  final bool rotateWithMap;
  final LatLng? destination;
  final List<LatLng> routePoints;
  final Color routeColor;
  final double initialZoom;
  final void Function(TapPosition tapPosition, LatLng point)? onTap;
  final void Function(MapCamera camera, bool hasGesture)? onPositionChanged;
  final VoidCallback? onMapReady;
  final MapController? mapController;

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: currentPosition,
        initialZoom: initialZoom,
        onTap: onTap,
        onPositionChanged: onPositionChanged,
        onMapReady: onMapReady,
      ),
      children: [
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.example.digwarn',
        ),
        PolylineLayer(
          polylines: routePoints.isNotEmpty
              ? <Polyline<Object>>[
                  Polyline<Object>(
                    points: routePoints,
                    color: routeColor,
                    strokeWidth: 5.0,
                  ),
                ]
              : const <Polyline<Object>>[],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: currentPosition,
              width: 48,
              height: 48,
              rotate: isAmbulance && !rotateWithMap,
              child: isAmbulance
                  ? _NavigationArrowMarker(
                      heading: heading,
                      fixedUp: rotateWithMap,
                    )
                  : const Icon(
                      Icons.my_location,
                      color: Colors.blue,
                      size: 36,
                    ),
            ),
            if (destination != null)
              Marker(
                point: destination!,
                width: 44,
                height: 44,
                child: const Icon(
                  Icons.location_on,
                  color: Colors.green,
                  size: 40,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _NavigationArrowMarker extends StatelessWidget {
  const _NavigationArrowMarker({
    required this.heading,
    required this.fixedUp,
  });

  final double heading;
  final bool fixedUp;

  @override
  Widget build(BuildContext context) {
    final angle = fixedUp ? 0.0 : heading * math.pi / 180.0;
    return Transform.rotate(
      angle: angle,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.redAccent,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.navigation,
          color: Colors.white,
          size: 24,
        ),
      ),
    );
  }
}
