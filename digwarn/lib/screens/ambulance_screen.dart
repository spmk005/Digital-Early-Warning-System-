import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../services/mqtt_service.dart';
import '../widgets/osm_map_widget.dart';

class AmbulanceScreen extends StatefulWidget {
  const AmbulanceScreen({super.key});

  @override
  State<AmbulanceScreen> createState() => _AmbulanceScreenState();
}

class _AmbulanceScreenState extends State<AmbulanceScreen> {
  static const String _id = 'amb_1';

  final MqttService _mqttService = MqttService();
  Timer? _gpsTimer;

  bool _connected = false;
  String _status = 'Disconnected';
  double _lat = 10.0159; // Default test coordinate
  double _lng = 76.3419;

  LatLng? _destination;
  List<LatLng> _routePoints = [];

  Future<void> _connectAndStart() async {
    setState(() => _status = 'Connecting to MQTT...');

    try {
      await _mqttService.connect(id: _id, isAmbulance: true);
      if (!mounted) return;
      setState(() {
        _connected = true;
        _status = 'Connected as AMBULANCE';
      });

      // Send live GPS every 2 seconds
      try {
        await Geolocator.requestPermission();
      } catch (_) {}

      _gpsTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
        try {
          final pos = await Geolocator.getCurrentPosition();
          _sendLocation(pos.latitude, pos.longitude);
        } catch (_) {
          // Fallback to manual/mock coordinates if GPS is disabled
          _sendLocation(_lat, _lng);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Error: $e');
    }
  }

  void _sendLocation(double lat, double lng) {
    if (!mounted || !_connected) return;
    setState(() {
      _lat = lat;
      _lng = lng;
    });
    _mqttService.publishLocation(
      id: _id,
      isAmbulance: true,
      lat: lat,
      lng: lng,
    );
  }

  void _stop() {
    _gpsTimer?.cancel();
    _gpsTimer = null;
    _mqttService.disconnect();
    if (!mounted) return;
    setState(() {
      _connected = false;
      _status = 'Disconnected';
    });
  }

  void _calculateDemoRoute() {
    if (_destination == null) return;
    final start = LatLng(_lat, _lng);
    final end = _destination!;
    final dLat = end.latitude - start.latitude;
    final dLng = end.longitude - start.longitude;

    // Sample curved polyline as a placeholder for A* routing
    setState(() {
      _routePoints = [
        start,
        LatLng(start.latitude + dLat * 0.35 + 0.001, start.longitude + dLng * 0.25),
        LatLng(start.latitude + dLat * 0.7 - 0.001, start.longitude + dLng * 0.75),
        end,
      ];
    });
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _gpsTimer?.cancel();
    _mqttService.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Ambulance Controls',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: 'Change Role',
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
              const Divider(),
              Text('Status: $_status', style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 6),
              Text(
                'Coords: ${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}',
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _connected ? _stop : _connectAndStart,
                child: Text(_connected ? 'Stop' : 'Connect & Start'),
              ),
              if (_connected) ...[
                const SizedBox(height: 20),
                const Text(
                  'Simulate Position (for desk testing):',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () => _sendLocation(10.0159, 76.3419),
                  child: const Text('Simulate Nearby (Same Spot)'),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () => _sendLocation(10.0250, 76.3500),
                  child: const Text('Simulate Far Away (~1.4 km)'),
                ),
              ],
              const Divider(height: 32),
              const Text(
                'Routing (Demo):',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                _destination == null
                    ? 'Tap anywhere on the map to place a destination pin.'
                    : 'Destination: ${_destination!.latitude.toStringAsFixed(5)}, '
                        '${_destination!.longitude.toStringAsFixed(5)}',
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: _destination == null ? null : _calculateDemoRoute,
                child: const Text('Calculate Route (Demo)'),
              ),
            ],
          ),
        ),
      ),
      body: Stack(
        children: [
          OsmMapWidget(
            currentPosition: LatLng(_lat, _lng),
            isAmbulance: true,
            destination: _destination,
            routePoints: _routePoints,
            onTap: (_, point) {
              setState(() {
                _destination = point;
                _routePoints = [];
              });
            },
          ),
          Positioned(
            top: 12,
            left: 12,
            child: SafeArea(
              child: Builder(
                builder: (scaffoldContext) => FloatingActionButton.small(
                  heroTag: 'ambulance_menu',
                  onPressed: () => Scaffold.of(scaffoldContext).openDrawer(),
                  child: const Icon(Icons.menu),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
