import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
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

  String routeTopic(String id) => 'v2x/demo/route/$id';

  String routeRequestTopic(String id) => 'v2x/demo/route_request/$id';

  Future<void> connect({
    required String id,
    required bool isAmbulance,
    void Function(Map<String, dynamic> alert)? onAlert,
    void Function(Map<String, dynamic> route)? onRoute,
  }) async {
    disconnect();

    final clientId = 'digwarn_${id}_${DateTime.now().millisecondsSinceEpoch}';
    final client = MqttServerClient.withPort(broker, clientId, port)
      ..secure = false
      ..useWebSocket = false
      ..keepAlivePeriod = keepAliveSeconds;

    _client = client;
    try {
      await client.connect();
    } catch (e, st) {
      _connected = false;
      client.disconnect();
      debugPrint('MQTT connection failed for $broker:$port ($clientId): $e\n$st');
      rethrow;
    }

    if (client.connectionStatus?.state != MqttConnectionState.connected) {
      final state = client.connectionStatus?.state;
      final returnCode = client.connectionStatus?.returnCode;
      _connected = false;
      client.disconnect();
      debugPrint(
        'MQTT connection rejected for $broker:$port ($clientId): '
        'state=$state, returnCode=$returnCode',
      );
      throw Exception('MQTT state: $state');
    }

    _connected = true;
    debugPrint('MQTT: Connected to $broker');

    final subscribedTopic = isAmbulance ? routeTopic(id) : alertTopic(id);
    client.subscribe(subscribedTopic, MqttQos.atLeastOnce);
    debugPrint('MQTT: Subscribed to $subscribedTopic');
    _updatesSub = client.updates?.listen((messages) {
      for (final msg in messages) {
        final rec = msg.payload as MqttPublishMessage;
        final payload = MqttPublishPayload.bytesToStringAsString(
          rec.payload.message,
        );
        debugPrint('MQTT: Received on ${msg.topic} (${payload.length} bytes)');
        try {
          final decoded = jsonDecode(payload);
          if (decoded is! Map<String, dynamic>) continue;
          if (!isAmbulance && msg.topic == alertTopic(id) && onAlert != null) {
            onAlert(decoded);
          } else if (isAmbulance &&
              msg.topic == routeTopic(id) &&
              onRoute != null) {
            onRoute(decoded);
          }
        } catch (e) {
          debugPrint('MQTT: Failed to decode payload on ${msg.topic}: $e');
        }
      }
    });
  }

  void publishLocation({
    required String id,
    required bool isAmbulance,
    required double lat,
    required double lng,
  }) {
    final topic = locationTopic(id, isAmbulance: isAmbulance);
    final payload = jsonEncode({'lat': lat, 'lng': lng});
    final state = _client?.connectionStatus?.state;
    if (!_connected || _client == null || state != MqttConnectionState.connected) {
      debugPrint('MQTT: Cannot publish, state is $state');
      return;
    }
    debugPrint('MQTT: Publishing to $topic: $payload');
    final builder = MqttClientPayloadBuilder()..addString(payload);
    _client!.publishMessage(
      topic,
      MqttQos.atMostOnce,
      builder.payload!,
    );
  }

  void publishRouteRequest({
    required String id,
    required double startLat,
    required double startLng,
    required double destLat,
    required double destLng,
  }) {
    final topic = routeRequestTopic(id);
    final payload = jsonEncode({
      'start': [startLat, startLng],
      'dest': [destLat, destLng],
    });
    final state = _client?.connectionStatus?.state;
    if (!_connected || _client == null || state != MqttConnectionState.connected) {
      debugPrint('MQTT: Cannot publish, state is $state');
      return;
    }
    debugPrint('MQTT: Publishing to $topic: $payload');
    final builder = MqttClientPayloadBuilder()..addString(payload);
    _client!.publishMessage(
      topic,
      MqttQos.atLeastOnce,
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
