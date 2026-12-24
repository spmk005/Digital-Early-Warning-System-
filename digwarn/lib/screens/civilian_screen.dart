import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../services/mqtt_service.dart';
import '../widgets/osm_map_widget.dart';

class CivilianScreen extends StatefulWidget {
  const CivilianScreen({super.key});

  @override
  State<CivilianScreen> createState() => _CivilianScreenState();
}

class _CivilianScreenState extends State<CivilianScreen> {
  static const String _id = 'civ_1';

  final MqttService _mqttService = MqttService();
  Timer? _gpsTimer;

  bool _alertActive = false;
  String _alertText = '';
  double _lat = 10.0159; // Default test coordinate
  double _lng = 76.3419;

  @override
  void initState() {
    super.initState();
    _connectAndStart();
  }

  Future<void> _connectAndStart() async {
    try {
      await _mqttService.connect(
        id: _id,
        isAmbulance: false,
        onAlert: (data) {
          if (!mounted) return;
          setState(() {
            _alertActive = true;
            _alertText =
                'Ambulance ${data["ambulance_id"]} is ${data["distance_m"]}m away!';
          });
        },
      );

      if (!mounted) return;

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
    } catch (_) {
      // Auto-connect keeps map visible even if broker is unreachable
    }
  }

  void _sendLocation(double lat, double lng) {
    if (!mounted || !_mqttService.isConnected) return;
    setState(() {
      _lat = lat;
      _lng = lng;
    });
    _mqttService.publishLocation(
      id: _id,
      isAmbulance: false,
      lat: lat,
      lng: lng,
    );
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
      body: Stack(
        children: [
          OsmMapWidget(
            currentPosition: LatLng(_lat, _lng),
            isAmbulance: false,
          ),
          if (_alertActive)
            Positioned(
              top: 0,
              left: 16,
              right: 16,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Card(
                    color: Colors.red,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        '⚠️ YIELD! $_alertText',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            bottom: 16,
            left: 16,
            child: SafeArea(
              child: FloatingActionButton.small(
                heroTag: 'civilian_back',
                onPressed: () => Navigator.pop(context),
                child: const Icon(Icons.arrow_back),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
