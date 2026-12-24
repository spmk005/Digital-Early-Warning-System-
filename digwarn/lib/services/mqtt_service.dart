import 'dart:async';
import 'dart:convert';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

class MqttService {
  static const String broker = 'broker.emqx.io';
  static const int port = 1883;
  static const int keepAliveSeconds = 20;

  MqttServerClient? _client;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _updatesSub;
  bool _connected = false;

  bool get isConnected => _connected;

  String locationTopic(String id, {required bool isAmbulance}) =>
      isAmbulance ? 'v2x/demo/ambulances/$id' : 'v2x/demo/civilians/$id';

  String alertTopic(String id) => 'v2x/demo/alerts/$id';

  Future<void> connect({
    required String id,
    required bool isAmbulance,
    void Function(Map<String, dynamic> alert)? onAlert,
  }) async {
    disconnect();

    final client = MqttServerClient(
      broker,
      'v2x_${id}_${DateTime.now().millisecondsSinceEpoch}',
    )
      ..port = port
      ..keepAlivePeriod = keepAliveSeconds;

    _client = client;
    await client.connect();
    if (client.connectionStatus?.state != MqttConnectionState.connected) {
      throw Exception('MQTT state: ${client.connectionStatus?.state}');
    }
    _connected = true;

    if (!isAmbulance) {
      client.subscribe(alertTopic(id), MqttQos.atLeastOnce);
      _updatesSub = client.updates?.listen((messages) {
        if (messages.isEmpty) return;
        final rec = messages[0].payload as MqttPublishMessage;
        final payload = MqttPublishPayload.bytesToStringAsString(
          rec.payload.message,
        );
        final decoded = jsonDecode(payload);
        if (decoded is Map<String, dynamic> && onAlert != null) {
          onAlert(decoded);
        }
      });
    }
  }

  void publishLocation({
    required String id,
    required bool isAmbulance,
    required double lat,
    required double lng,
  }) {
    if (!_connected || _client == null) return;
    final builder = MqttClientPayloadBuilder()
      ..addString(jsonEncode({'lat': lat, 'lng': lng}));
    _client!.publishMessage(
      locationTopic(id, isAmbulance: isAmbulance),
      MqttQos.atMostOnce,
      builder.payload!,
    );
  }

  void disconnect() {
    _updatesSub?.cancel();
    _updatesSub = null;
    if (_connected) {
      _client?.disconnect();
    }
    _connected = false;
  }
}
