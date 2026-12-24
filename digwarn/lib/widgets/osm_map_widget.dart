import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class OsmMapWidget extends StatelessWidget {
  const OsmMapWidget({
    super.key,
    required this.currentPosition,
    this.isAmbulance = false,
    this.destination,
    this.routePoints = const [],
    this.onTap,
    this.mapController,
  });

  final LatLng currentPosition;
  final bool isAmbulance;
  final LatLng? destination;
  final List<LatLng> routePoints;
  final void Function(TapPosition tapPosition, LatLng point)? onTap;
  final MapController? mapController;

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: currentPosition,
        initialZoom: 15,
        onTap: onTap,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.digwarn',
        ),
        if (routePoints.isNotEmpty)
          PolylineLayer(
            polylines: [
              Polyline(
                points: routePoints,
                color: Colors.blue,
                strokeWidth: 5,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            Marker(
              point: currentPosition,
              width: 44,
              height: 44,
              child: Icon(
                isAmbulance ? Icons.local_hospital : Icons.my_location,
                color: isAmbulance ? Colors.red : Colors.blue,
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
