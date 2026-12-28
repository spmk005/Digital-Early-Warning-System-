import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../services/mqtt_service.dart';
import '../widgets/osm_map_widget.dart';

class AmbulanceScreen extends StatefulWidget {
  const AmbulanceScreen({super.key});

  @override
  State<AmbulanceScreen> createState() => _AmbulanceScreenState();
}

class _ManeuverInfo {
  const _ManeuverInfo({
    required this.icon,
    required this.instruction,
    required this.remainingMeters,
    this.turnDistanceMeters,
  });

  final IconData icon;
  final String instruction;
  final double remainingMeters;
  final double? turnDistanceMeters;
}

class _AmbulanceScreenState extends State<AmbulanceScreen> {
  static const String _id = 'amb_1';
  static const double _navZoom = 17.5;
  static const double _idleZoom = 16.0;
  static const double _simStepMeters = 15.0; // 15m per 500ms (~108 km/h demo)
  static const Distance _distance = Distance();

  final MqttService _mqttService = MqttService();
  final MapController _mapController = MapController();

  StreamSubscription<Position>? _positionSub;
  Timer? _gpsTimer;
  Timer? _simTimer;

  bool _connected = false;
  bool _mapReady = false;
  bool _followMode = true;
  bool _simulating = false;
  bool _showTraffic = true;
  String _status = 'Disconnected';

  double _lat = 10.0159; // Default test coordinate
  double _lng = 76.3419;
  double _heading = 0.0;

  LatLng? _destination;
  List<LatLng> _routePoints = [];

  @override
  void initState() {
    super.initState();
    _initLocationTracking();
  }

  Future<void> _initLocationTracking() async {
    try {
      await Geolocator.requestPermission();
    } catch (e) {
      debugPrint('Location permission warning: $e');
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
        ),
      );
      if (!mounted) return;
      _applyPositionUpdate(
        pos.latitude,
        pos.longitude,
        rawHeading: pos.heading,
        speed: pos.speed,
        publish: false,
      );
    } catch (e) {
      debugPrint('Initial GPS fetch fallback to default coords: $e');
      if (mounted) _updateCamera();
    }

    try {
      _positionSub?.cancel();
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 3,
        ),
      ).listen(
        (pos) {
          if (!mounted || _simulating) return;
          _applyPositionUpdate(
            pos.latitude,
            pos.longitude,
            rawHeading: pos.heading,
            speed: pos.speed,
            publish: _connected,
          );
        },
        onError: (Object e) {
          debugPrint('GPS stream error: $e');
        },
      );
    } catch (e) {
      debugPrint('GPS stream unavailable: $e');
    }
  }

  void _applyPositionUpdate(
    double lat,
    double lng, {
    double? rawHeading,
    double speed = 0.0,
    bool publish = true,
  }) {
    final prevPos = LatLng(_lat, _lng);
    final newPos = LatLng(lat, lng);
    final movedMeters = _distance.as(LengthUnit.Meter, prevPos, newPos);

    double nextHeading = _heading;
    if (rawHeading != null &&
        !rawHeading.isNaN &&
        rawHeading >= 0 &&
        speed > 0.5) {
      nextHeading = rawHeading % 360.0;
    } else if (movedMeters > 2.0) {
      nextHeading = _bearingDegrees(prevPos, newPos);
    }

    final shouldTrim = _routePoints.length > 2 &&
        (speed > 0.5 || movedMeters >= 5.0);
    final trimmedRoute = shouldTrim
        ? _trimPassedPoints(newPos, _routePoints)
        : _routePoints;

    setState(() {
      _lat = lat;
      _lng = lng;
      _heading = nextHeading;
      _routePoints = trimmedRoute;
    });

    _updateCamera();

    if (publish && _connected) {
      _mqttService.publishLocation(
        id: _id,
        isAmbulance: true,
        lat: lat,
        lng: lng,
      );
    }
  }

  void _updateCamera() {
    if (!_mapReady || !_followMode) return;
    final pos = LatLng(_lat, _lng);
    try {
      if (_routePoints.isNotEmpty) {
        final rotation = _heading.isFinite ? -_heading : 0.0;
        _mapController.moveAndRotate(pos, _navZoom, rotation);
      } else {
        _mapController.moveAndRotate(pos, _idleZoom, 0.0);
      }
    } catch (e) {
      debugPrint('Camera update warning: $e');
    }
  }

  Future<void> _connectAndStart() async {
    setState(() => _status = 'Connecting to MQTT...');

    try {
      await _mqttService.connect(
        id: _id,
        isAmbulance: true,
        onRoute: _handleRouteMessage,
      );
      if (!mounted) return;
      setState(() {
        _connected = true;
        _status = 'Connected as AMBULANCE';
      });

      // Keep a 2-second heartbeat so master.py always tracks ambulance proximity
      _gpsTimer?.cancel();
      _gpsTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (!mounted || !_connected || _simulating) return;
        _mqttService.publishLocation(
          id: _id,
          isAmbulance: true,
          lat: _lat,
          lng: _lng,
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Error: $e');
    }
  }

  void _sendLocation(double lat, double lng) {
    if (!mounted) return;
    _stopSimulation();
    _applyPositionUpdate(lat, lng, publish: _connected);
  }

  void _stop() {
    _stopSimulation();
    _gpsTimer?.cancel();
    _gpsTimer = null;
    _mqttService.disconnect();
    if (!mounted) return;
    setState(() {
      _connected = false;
      _status = 'Disconnected';
    });
  }

  void _handleRouteMessage(Map<String, dynamic> data) {
    if (!mounted) return;
    final ambId = data['ambulance_id'];
    if (ambId != null && ambId != _id) {
      debugPrint('ROUTE IGNORED: ambulance_id=$ambId (expected $_id)');
      return;
    }
    final rawCoords = data['coordinates'];
    if (rawCoords is! List) {
      debugPrint('ROUTE IGNORED: missing or invalid coordinates list');
      return;
    }

    final points = <LatLng>[];
    for (final coord in rawCoords) {
      if (coord is List &&
          coord.length >= 2 &&
          coord[0] is num &&
          coord[1] is num) {
        points.add(
          LatLng(
            (coord[0] as num).toDouble(),
            (coord[1] as num).toDouble(),
          ),
        );
      }
    }

    _stopSimulation();

    double nextHeading = _heading;
    if (points.length >= 2) {
      nextHeading = _bearingDegrees(points[0], points[1]);
    }

    setState(() {
      _routePoints = points;
      _heading = nextHeading;
    });
    debugPrint('ROUTE RECEIVED: ${_routePoints.length} points');
    _updateCamera();
  }

  void _requestRoute() {
    if (_destination == null || !_connected) return;
    _mqttService.publishRouteRequest(
      id: _id,
      startLat: _lat,
      startLng: _lng,
      destLat: _destination!.latitude,
      destLng: _destination!.longitude,
    );
  }

  void _stopSimulation() {
    _simTimer?.cancel();
    _simTimer = null;
    if (_simulating && mounted) {
      setState(() => _simulating = false);
    } else {
      _simulating = false;
    }
  }

  void _toggleSimulation() {
    if (_simulating) {
      _stopSimulation();
      return;
    }
    if (_routePoints.length < 2) return;

    final start = _routePoints.first;
    final initialHeading = _bearingDegrees(_routePoints[0], _routePoints[1]);

    setState(() {
      _simulating = true;
      _followMode = true;
      _lat = start.latitude;
      _lng = start.longitude;
      _heading = initialHeading;
    });
    _updateCamera();

    if (_connected) {
      _mqttService.publishLocation(
        id: _id,
        isAmbulance: true,
        lat: _lat,
        lng: _lng,
      );
    }

    _simTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) {
        _stopSimulation();
        return;
      }
      if (_routePoints.length < 2) {
        _stopSimulation();
        return;
      }

      final current = _routePoints.first;
      final nextVertex = _routePoints[1];
      final segDist = _distance.as(LengthUnit.Meter, current, nextVertex);

      late final LatLng nextPos;
      late final List<LatLng> updatedRoute;

      if (segDist <= _simStepMeters) {
        nextPos = nextVertex;
        updatedRoute = List<LatLng>.from(_routePoints.sublist(1));
      } else {
        final fraction = _simStepMeters / segDist;
        nextPos = LatLng(
          current.latitude + (nextVertex.latitude - current.latitude) * fraction,
          current.longitude +
              (nextVertex.longitude - current.longitude) * fraction,
        );
        updatedRoute = [nextPos, ..._routePoints.sublist(1)];
      }

      final nextHeading = segDist > 0.1
          ? _bearingDegrees(current, nextPos)
          : _heading;

      setState(() {
        _lat = nextPos.latitude;
        _lng = nextPos.longitude;
        _heading = nextHeading;
        _routePoints = updatedRoute;
      });
      _updateCamera();

      if (_connected) {
        _mqttService.publishLocation(
          id: _id,
          isAmbulance: true,
          lat: _lat,
          lng: _lng,
        );
      }

      if (updatedRoute.length < 2) {
        _stopSimulation();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Arrived at destination')),
          );
        }
      }
    });
  }

  List<LatLng> _trimPassedPoints(LatLng pos, List<LatLng> route) {
    if (route.length <= 2) return route;

    int closestIdx = 0;
    double closestDist = _distance.as(LengthUnit.Meter, pos, route[0]);

    for (int i = 1; i < route.length; i++) {
      final d = _distance.as(LengthUnit.Meter, pos, route[i]);
      if (d < closestDist) {
        closestDist = d;
        closestIdx = i;
      }
    }

    if (closestIdx == 0 || closestDist > 30.0) return route;
    // Always retain at least 2 points so the polyline stays visible until arrival
    final maxIdx = route.length - 2;
    final trimIdx = closestIdx > maxIdx ? maxIdx : closestIdx;
    return trimIdx == 0 ? route : route.sublist(trimIdx);
  }

  _ManeuverInfo? _computeNextManeuver() {
    if (_routePoints.isEmpty) return null;

    final current = LatLng(_lat, _lng);
    double totalMeters = _distance.as(LengthUnit.Meter, current, _routePoints[0]);
    for (int i = 0; i < _routePoints.length - 1; i++) {
      totalMeters +=
          _distance.as(LengthUnit.Meter, _routePoints[i], _routePoints[i + 1]);
    }

    if (_routePoints.length < 2 || totalMeters < 35.0) {
      return _ManeuverInfo(
        icon: Icons.flag,
        instruction: 'Arriving at destination',
        remainingMeters: totalMeters,
      );
    }

    double distToTurn = _distance.as(LengthUnit.Meter, current, _routePoints[0]);
    for (int i = 1; i < _routePoints.length - 1; i++) {
      distToTurn +=
          _distance.as(LengthUnit.Meter, _routePoints[i - 1], _routePoints[i]);
      final inBearing = _bearingDegrees(_routePoints[i - 1], _routePoints[i]);
      final outBearing = _bearingDegrees(_routePoints[i], _routePoints[i + 1]);
      final delta = _normalizeAngleDelta(inBearing, outBearing);

      if (delta.abs() >= 25.0) {
        if (delta.abs() > 165.0) {
          return _ManeuverInfo(
            icon: Icons.u_turn_left,
            instruction: 'Make a U-turn',
            remainingMeters: totalMeters,
            turnDistanceMeters: distToTurn,
          );
        } else if (delta >= 120.0) {
          return _ManeuverInfo(
            icon: Icons.turn_sharp_right,
            instruction: 'Sharp right',
            remainingMeters: totalMeters,
            turnDistanceMeters: distToTurn,
          );
        } else if (delta >= 60.0) {
          return _ManeuverInfo(
            icon: Icons.turn_right,
            instruction: 'Turn right',
            remainingMeters: totalMeters,
            turnDistanceMeters: distToTurn,
          );
        } else if (delta >= 25.0) {
          return _ManeuverInfo(
            icon: Icons.turn_slight_right,
            instruction: 'Slight right',
            remainingMeters: totalMeters,
            turnDistanceMeters: distToTurn,
          );
        } else if (delta <= -120.0) {
          return _ManeuverInfo(
            icon: Icons.turn_sharp_left,
            instruction: 'Sharp left',
            remainingMeters: totalMeters,
            turnDistanceMeters: distToTurn,
          );
        } else if (delta <= -60.0) {
          return _ManeuverInfo(
            icon: Icons.turn_left,
            instruction: 'Turn left',
            remainingMeters: totalMeters,
            turnDistanceMeters: distToTurn,
          );
        } else {
          return _ManeuverInfo(
            icon: Icons.turn_slight_left,
            instruction: 'Slight left',
            remainingMeters: totalMeters,
            turnDistanceMeters: distToTurn,
          );
        }
      }
    }

    return _ManeuverInfo(
      icon: Icons.straight,
      instruction: 'Continue straight',
      remainingMeters: totalMeters,
    );
  }

  double _bearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final dLng = (to.longitude - from.longitude) * math.pi / 180.0;

    final y = math.sin(dLng) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    final bearing = math.atan2(y, x) * 180.0 / math.pi;
    return (bearing + 360.0) % 360.0;
  }

  double _normalizeAngleDelta(double fromDeg, double toDeg) {
    double delta = (toDeg - fromDeg) % 360.0;
    if (delta > 180.0) delta -= 360.0;
    if (delta <= -180.0) delta += 360.0;
    return delta;
  }

  String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(1)} km';
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _gpsTimer?.cancel();
    _simTimer?.cancel();
    _mapController.dispose();
    _mqttService.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maneuver = _computeNextManeuver();
    final isHeadingUp = _followMode && _routePoints.isNotEmpty;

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
              const SizedBox(height: 4),
              Text('Heading: ${_heading.toStringAsFixed(0)}°'),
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
                'Routing:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                _destination == null
                    ? 'Tap anywhere on the map to place a destination pin.'
                    : 'Destination: ${_destination!.latitude.toStringAsFixed(5)}, '
                        '${_destination!.longitude.toStringAsFixed(5)}',
              ),
              if (_routePoints.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Route points: ${_routePoints.length}'),
              ],
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: (_destination == null || !_connected)
                    ? null
                    : () {
                        _requestRoute();
                        Navigator.pop(context);
                      },
                child: const Text('Request Route'),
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
            heading: _heading,
            rotateWithMap: isHeadingUp,
            showTraffic: _showTraffic,
            destination: _destination,
            routePoints: _routePoints,
            routeColor: Colors.redAccent,
            initialZoom: _idleZoom,
            mapController: _mapController,
            onMapReady: () {
              _mapReady = true;
              _updateCamera();
            },
            onPositionChanged: (camera, hasGesture) {
              if (hasGesture && _followMode) {
                setState(() => _followMode = false);
              }
            },
            onTap: (_, point) {
              debugPrint('MAP TAPPED: ${point.latitude}, ${point.longitude}');
              _stopSimulation();
              setState(() {
                _destination = point;
                _routePoints = [];
              });
              if (_connected) {
                _requestRoute();
              } else if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Connect to MQTT first to calculate a live route.',
                    ),
                  ),
                );
              }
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
          if (maneuver != null)
            Positioned(
              top: 12,
              left: 68,
              right: 12,
              child: SafeArea(
                child: _NavigationBanner(
                  maneuver: maneuver,
                  formatDistance: _formatDistance,
                ),
              ),
            ),
          if (_routePoints.length >= 2 || _simulating)
            Positioned(
              bottom: 24,
              left: 16,
              child: SafeArea(
                child: FloatingActionButton.extended(
                  heroTag: 'simulate_drive',
                  backgroundColor:
                      _simulating ? Colors.redAccent : const Color(0xFF137333),
                  foregroundColor: Colors.white,
                  onPressed: _toggleSimulation,
                  icon: Icon(_simulating ? Icons.stop : Icons.navigation),
                  label: Text(_simulating ? 'Stop Simulation' : 'Simulate'),
                ),
              ),
            ),
          Positioned(
            bottom: 24,
            right: 16,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton.small(
                    heroTag: 'toggle_traffic',
                    backgroundColor: _showTraffic
                        ? const Color(0xFF137333)
                        : Colors.white,
                    foregroundColor:
                        _showTraffic ? Colors.white : Colors.grey.shade700,
                    tooltip: _showTraffic ? 'Hide traffic' : 'Show traffic',
                    onPressed: () {
                      setState(() => _showTraffic = !_showTraffic);
                    },
                    child: const Icon(Icons.traffic),
                  ),
                  const SizedBox(height: 12),
                  FloatingActionButton(
                    heroTag: 'recenter_map',
                    backgroundColor: _followMode ? Colors.white : Colors.blue,
                    foregroundColor: _followMode ? Colors.blue : Colors.white,
                    tooltip: 'Re-center',
                    onPressed: () {
                      setState(() => _followMode = true);
                      _updateCamera();
                    },
                    child: Icon(
                      _followMode ? Icons.my_location : Icons.gps_fixed,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavigationBanner extends StatelessWidget {
  const _NavigationBanner({
    required this.maneuver,
    required this.formatDistance,
  });

  final _ManeuverInfo maneuver;
  final String Function(double meters) formatDistance;

  @override
  Widget build(BuildContext context) {
    final subtitle = maneuver.turnDistanceMeters != null
        ? 'In ${formatDistance(maneuver.turnDistanceMeters!)} • '
            '${formatDistance(maneuver.remainingMeters)} remaining'
        : '${formatDistance(maneuver.remainingMeters)} remaining';

    return Material(
      color: const Color(0xFF137333),
      elevation: 6,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              maneuver.icon,
              color: Colors.white,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    maneuver.instruction,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
