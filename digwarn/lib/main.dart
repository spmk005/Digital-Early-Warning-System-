import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

void main() => runApp(const MaterialApp(home: V2xMvpScreen()));

class V2xMvpScreen extends StatefulWidget {
  const V2xMvpScreen({super.key});

  @override
  State<V2xMvpScreen> createState() => _V2xMvpScreenState();
}

class _V2xMvpScreenState extends State<V2xMvpScreen> {
  // Change to your laptop's local IP (e.g. '192.168.1.5') for local Wi-Fi testing,
  // or '10.0.2.2' if running on an Android Emulator with a local broker.
  final String _broker = 'broker.emqx.io';
  late MqttServerClient _client;
  Timer? _gpsTimer;

  bool _isAmbulance = false;
  bool _connected = false;
  bool _alertActive = false;
  String _status = 'Disconnected';
  String _alertText = '';
  double _lat = 10.0159; // Default test coordinate
  double _lng = 76.3419;

  String get _id => _isAmbulance ? 'amb_1' : 'civ_1';

  Future<void> _connectAndStart() async {
    setState(() => _status = 'Connecting to MQTT...');
    _client = MqttServerClient(
      _broker,
      'v2x_${_id}_${DateTime.now().millisecondsSinceEpoch}',
    );
    _client.port = 1883;
    _client.keepAlivePeriod = 20;

    try {
      await _client.connect();
      setState(() {
        _connected = true;
        _status = 'Connected as ${_isAmbulance ? "AMBULANCE" : "CIVILIAN"}';
      });

      if (!_isAmbulance) {
        _client.subscribe('v2x/demo/alerts/$_id', MqttQos.atLeastOnce);
        _client.updates!.listen((messages) {
          final rec = messages[0].payload as MqttPublishMessage;
          final payload =
              MqttPublishPayload.bytesToStringAsString(rec.payload.message);
          final data = jsonDecode(payload);
          setState(() {
            _alertActive = true;
            _alertText =
                'Ambulance ${data["ambulance_id"]} is ${data["distance_m"]}m away!';
          });
        });
      }

      // Send live GPS every 2 seconds
      await Geolocator.requestPermission();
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
      setState(() => _status = 'Error: $e');
    }
  }

  void _sendLocation(double lat, double lng) {
    if (!_connected) return;
    setState(() {
      _lat = lat;
      _lng = lng;
    });
    final topic =
        _isAmbulance ? 'v2x/demo/ambulances/$_id' : 'v2x/demo/civilians/$_id';
    final builder = MqttClientPayloadBuilder();
    builder.addString(jsonEncode({'lat': lat, 'lng': lng}));
    _client.publishMessage(topic, MqttQos.atMostOnce, builder.payload!);
  }

  void _stop() {
    _gpsTimer?.cancel();
    if (_connected) _client.disconnect();
    setState(() {
      _connected = false;
      _alertActive = false;
      _status = 'Disconnected';
    });
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _alertActive ? Colors.red.shade100 : Colors.white,
      appBar: AppBar(
        title: const Text('V2X Early Warning MVP'),
        backgroundColor: _isAmbulance ? Colors.red : Colors.blue,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_alertActive)
              Card(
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
            const SizedBox(height: 16),
            SwitchListTile(
              title: Text(_isAmbulance ? 'Mode: Ambulance' : 'Mode: Civilian'),
              value: _isAmbulance,
              onChanged: _connected
                  ? null
                  : (val) => setState(() => _isAmbulance = val),
            ),
            Text('Status: $_status', style: const TextStyle(fontSize: 16)),
            Text(
              'Coords: ${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}',
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _connected ? _stop : _connectAndStart,
              child: Text(_connected ? 'Stop' : 'Connect & Start'),
            ),
            const SizedBox(height: 20),
            if (_connected) ...[
              const Text(
                'Simulate Position (for desk testing):',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () {
                  setState(() => _alertActive = false);
                  _sendLocation(10.0159, 76.3419);
                },
                child: const Text('Simulate Nearby (Same Spot)'),
              ),
              ElevatedButton(
                onPressed: () {
                  setState(() => _alertActive = false);
                  _sendLocation(10.0250, 76.3500);
                },
                child: const Text('Simulate Far Away (~1.4 km)'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}