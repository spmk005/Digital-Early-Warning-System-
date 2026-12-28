import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
// ignore: depend_on_referenced_packages
import 'package:http/io_client.dart';
import 'package:latlong2/latlong.dart';

class OsmMapWidget extends StatefulWidget {
  const OsmMapWidget({
    super.key,
    required this.currentPosition,
    this.isAmbulance = false,
    this.heading = 0.0,
    this.rotateWithMap = false,
    this.showTraffic = true,
    this.destination,
    this.routePoints = const [],
    this.routeColor = Colors.blue,
    this.initialZoom = 15,
    this.onTap,
    this.onPositionChanged,
    this.onMapReady,
    this.mapController,
  });

  static const String tomtomApiKey = String.fromEnvironment(
    'TOMTOM_API_KEY',
    defaultValue: 'xrXBQbGYt2sL2Y1v1cLmgniWNQRILTTx',
  );

  final LatLng currentPosition;
  final bool isAmbulance;
  final double heading;
  final bool rotateWithMap;
  final bool showTraffic;
  final LatLng? destination;
  final List<LatLng> routePoints;
  final Color routeColor;
  final double initialZoom;
  final void Function(TapPosition tapPosition, LatLng point)? onTap;
  final void Function(MapCamera camera, bool hasGesture)? onPositionChanged;
  final VoidCallback? onMapReady;
  final MapController? mapController;

  @override
  State<OsmMapWidget> createState() => _OsmMapWidgetState();
}

class _OsmMapWidgetState extends State<OsmMapWidget> {
  late final IOClient _httpClient;
  late final NetworkTileProvider _tileProvider;

  @override
  void initState() {
    super.initState();
    final ioHttpClient = HttpClient()..maxConnectionsPerHost = 4;
    _httpClient = IOClient(ioHttpClient);
    _tileProvider = _SharedNetworkTileProvider(httpClient: _httpClient);
  }

  @override
  void dispose() {
    _httpClient.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: widget.mapController,
      options: MapOptions(
        initialCenter: widget.currentPosition,
        initialZoom: widget.initialZoom,
        onTap: widget.onTap,
        onPositionChanged: widget.onPositionChanged,
        onMapReady: widget.onMapReady,
      ),
      children: [
        TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.example.digwarn',
          tileProvider: _tileProvider,
        ),
        if (widget.showTraffic)
          TileLayer(
            urlTemplate:
                'https://api.tomtom.com/traffic/map/4/tile/flow/relative0/{z}/{x}/{y}.png?key=${OsmMapWidget.tomtomApiKey}',
            userAgentPackageName: 'com.example.digwarn',
            tileProvider: _tileProvider,
          ),
        PolylineLayer(
          polylines: widget.routePoints.isNotEmpty
              ? <Polyline<Object>>[
                  Polyline<Object>(
                    points: widget.routePoints,
                    color: widget.routeColor,
                    strokeWidth: 5.0,
                  ),
                ]
              : const <Polyline<Object>>[],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: widget.currentPosition,
              width: 48,
              height: 48,
              rotate: widget.isAmbulance && !widget.rotateWithMap,
              child: widget.isAmbulance
                  ? _NavigationArrowMarker(
                      heading: widget.heading,
                      fixedUp: widget.rotateWithMap,
                    )
                  : const Icon(
                      Icons.my_location,
                      color: Colors.blue,
                      size: 36,
                    ),
            ),
            if (widget.destination != null)
              Marker(
                point: widget.destination!,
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

class _SharedNetworkTileProvider extends NetworkTileProvider {
  _SharedNetworkTileProvider({required super.httpClient});

  @override
  Future<void> dispose() async {
    // Shared across TileLayers; closed by _OsmMapWidgetState.dispose().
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
