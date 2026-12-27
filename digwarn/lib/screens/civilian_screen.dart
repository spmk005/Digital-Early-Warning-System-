import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../models/clearlane_models.dart';
import '../services/geocoding_service.dart';
import '../services/mqtt_service.dart';
import '../theme/app_colors.dart';
import '../widgets/osm_map_widget.dart';
import 'clearlane_alerts_tab.dart';
import 'clearlane_settings_tab.dart';

class CivilianScreen extends StatefulWidget {
  const CivilianScreen({
    super.key,
    this.autoConnect = true,
    this.initialAlertStream,
  });

  final bool autoConnect;
  final Stream<Map<String, dynamic>>? initialAlertStream;

  @override
  State<CivilianScreen> createState() => _CivilianScreenState();
}

class _CivilianScreenState extends State<CivilianScreen> {
  static const String _id = 'civ_1';
  static const double _metersPerDegLat = 111139.0;
  static const double _jitterMeters = 5.0;
  static const Color _brandBlue = Color(0xFF2563EB);
  static const Color _brandBlueSoft = Color(0xFFDBEAFE);
  static const Color _alertCrimson = Color(0xFFC40825);

  final MqttService _mqttService = MqttService();
  final MapController _mapController = MapController();

  StreamSubscription<Map<String, dynamic>>? _externalSub;
  Timer? _gpsTimer;
  Timer? _staleTimer;

  int _currentTab = 0;
  bool _connected = false;
  bool _alertBannerDismissed = false;
  bool _chimePlayedForEvent = false;
  bool _isGeocoding = false;
  bool _mapReady = false;
  bool _hasCenteredOnFirstFix = false;

  ClearLaneSettings _settings = const ClearLaneSettings(
    alertRadiusM: 300,
    earlyWarningM: 450,
    criticalAlertM: 300,
    autoDarkMode: false,
    showRangeCircle: true,
    liveLocation: true,
  );

  // Live civilian GPS position
  double _lat = 10.0159;
  double _lng = 76.3419;
  double? _lastGeocodedLat;
  double? _lastGeocodedLng;
  String _locationAddress = 'Locating GPS...';

  // Active ambulance state
  double? _distanceM;
  bool _isApproaching = false;
  LatLng? _ambulancePos;

  final Map<String, double> _lastDistByUnit = {};
  final List<AlertLogEntry> _alertLog = [];
  AlertLogEntry? _activeLogEntry;

  @override
  void initState() {
    super.initState();
    _externalSub = widget.initialAlertStream?.listen(_handleIncomingAlert);
    if (widget.autoConnect) {
      _startGpsUpdates();
      _connectMqttOnly();
    } else {
      _locationAddress =
          '${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)}';
    }
  }

  Future<void> _connectMqttOnly() async {
    try {
      await _mqttService.connect(
        id: _id,
        isAmbulance: false,
        onAlert: _handleIncomingAlert,
      );
      if (!mounted) return;
      setState(() => _connected = true);
      _publishCurrentPosition();
    } catch (_) {
      if (mounted) setState(() => _connected = false);
    }
  }

  @override
  void dispose() {
    _externalSub?.cancel();
    _gpsTimer?.cancel();
    _staleTimer?.cancel();
    _mqttService.disconnect();
    super.dispose();
  }

  double _approxMeters(double lat1, double lng1, double lat2, double lng2) {
    final dLat = (lat2 - lat1) * _metersPerDegLat;
    final dLng = (lng2 - lng1) *
        _metersPerDegLat *
        math.cos(lat1 * math.pi / 180.0);
    return math.sqrt(dLat * dLat + dLng * dLng);
  }

  Future<void> _updateAddressIfNeeded(double lat, double lng) async {
    if (_isGeocoding || !widget.autoConnect) return;
    if (_lastGeocodedLat != null && _lastGeocodedLng != null) {
      if (_approxMeters(_lastGeocodedLat!, _lastGeocodedLng!, lat, lng) < 50) {
        return;
      }
    }
    _isGeocoding = true;
    try {
      final resolved = await GeocodingService.reverseGeocode(lat, lng);
      if (!mounted) return;
      _lastGeocodedLat = lat;
      _lastGeocodedLng = lng;
      setState(() {
        _locationAddress = resolved ??
            '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
      });
    } finally {
      _isGeocoding = false;
    }
  }

  Future<void> _startGpsUpdates() async {
    _gpsTimer?.cancel();
    try {
      await Geolocator.requestPermission();
    } catch (_) {}
    await _pollAndPublishLocation(recenter: true);
    if (!mounted || !_settings.liveLocation) return;
    _gpsTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _pollAndPublishLocation();
    });
  }

  void _stopGpsUpdates() {
    _gpsTimer?.cancel();
    _gpsTimer = null;
  }

  Future<void> _pollAndPublishLocation({bool recenter = false}) async {
    if (!_settings.liveLocation) return;
    try {
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted || !_settings.liveLocation) return;
      final moved = _approxMeters(_lat, _lng, pos.latitude, pos.longitude) > 5;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        if (_lastGeocodedLat == null) {
          _locationAddress =
              '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
        }
      });
      if (recenter || !_hasCenteredOnFirstFix || (moved && _ambulancePos == null)) {
        _hasCenteredOnFirstFix = true;
        _recenterMap();
      }
      _updateAddressIfNeeded(pos.latitude, pos.longitude);
      _publishCurrentPosition();
    } catch (_) {
      _updateAddressIfNeeded(_lat, _lng);
      _publishCurrentPosition();
    }
  }

  void _publishCurrentPosition() {
    if (!mounted || !_mqttService.isConnected || !_settings.liveLocation) return;
    _mqttService.publishLocation(
      id: _id,
      isAmbulance: false,
      lat: _lat,
      lng: _lng,
    );
  }

  void _handleIncomingAlert(Map<String, dynamic> data) {
    if (!mounted) return;
    final type = data['type']?.toString().toUpperCase() ?? 'EV_NEARBY';
    final rawUnit = data['ambulance_id']?.toString() ?? 'AMBULANCE';
    final unitId = rawUnit.isEmpty ? 'AMBULANCE' : rawUnit.toUpperCase();

    if (type == 'EV_CLEAR' || data['passed'] == true) {
      _clearAmbulanceState();
      return;
    }

    if (data['on_route'] == false) {
      _clearAmbulanceState();
      return;
    }

    final rawDist = (data['distance_m'] as num?)?.toDouble();
    if (rawDist == null) return;

    final prevDist = _lastDistByUnit[unitId];
    _lastDistByUnit[unitId] = rawDist;

    final explicitApproaching = data['approaching'] as bool?;
    final movingAway = explicitApproaching == false ||
        (explicitApproaching == null &&
            prevDist != null &&
            rawDist > prevDist + _jitterMeters);

    if (movingAway) {
      _clearAmbulanceState();
      return;
    }

    final rawLat = (data['lat'] as num?)?.toDouble();
    final rawLng = (data['lng'] as num?)?.toDouble();
    final metersPerDegLng =
        _metersPerDegLat * math.cos(_lat * math.pi / 180.0);
    final ambPos = (rawLat != null && rawLng != null)
        ? LatLng(rawLat, rawLng)
        : LatLng(_lat, _lng - (rawDist / metersPerDegLng));

    final direction = data['direction']?.toString() ?? 'Approaching nearby';

    _staleTimer?.cancel();
    _staleTimer = Timer(const Duration(seconds: 15), _clearAmbulanceState);

    final insideZone = rawDist <= _settings.alertRadiusM;
    final isNewEvent = _activeLogEntry == null ||
        _activeLogEntry!.unitId != unitId ||
        _activeLogEntry!.cleared;

    if (insideZone && isNewEvent) {
      _alertBannerDismissed = false;
      _chimePlayedForEvent = false;
      final entry = AlertLogEntry(
        id: '${unitId}_${DateTime.now().millisecondsSinceEpoch}',
        unitId: unitId,
        timestamp: DateTime.now(),
        minDistanceM: rawDist,
        direction: direction,
        roadName: _locationAddress,
      );
      _activeLogEntry = entry;
      _alertLog.insert(0, entry);
    } else if (insideZone &&
        _activeLogEntry != null &&
        rawDist < _activeLogEntry!.minDistanceM) {
      _activeLogEntry!.minDistanceM = rawDist;
    }

    setState(() {
      _distanceM = rawDist;
      _ambulancePos = ambPos;
      _isApproaching = true;
    });

    if (insideZone && !_chimePlayedForEvent) {
      _chimePlayedForEvent = true;
      if (_settings.audioChime) {
        SystemSound.play(SystemSoundType.alert);
      }
      if (_settings.vibrationFeedback) {
        HapticFeedback.heavyImpact();
      }
    }
  }

  void _clearAmbulanceState() {
    _staleTimer?.cancel();
    if (_activeLogEntry != null) {
      _activeLogEntry!.cleared = true;
      _activeLogEntry = null;
    }
    setState(() {
      _distanceM = null;
      _ambulancePos = null;
      _isApproaching = false;
      _alertBannerDismissed = false;
      _chimePlayedForEvent = false;
    });
    _recenterMap();
  }

  void _recenterMap({double? zoom}) {
    if (!_mapReady) return;
    try {
      _mapController.move(LatLng(_lat, _lng), zoom ?? 15.8);
    } catch (_) {}
  }

  void _onSettingsChanged(ClearLaneSettings next) {
    final liveChanged = next.liveLocation != _settings.liveLocation;
    setState(() => _settings = next);
    if (liveChanged) {
      if (next.liveLocation) {
        _startGpsUpdates();
      } else {
        _stopGpsUpdates();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const lightPalette = ClearLanePalette(isDark: false);

    return Scaffold(
      backgroundColor: Colors.white,
      body: IndexedStack(
        index: _currentTab,
        children: [
          _buildDashboardTab(),
          ClearLaneAlertsTab(
            entries: _alertLog,
            palette: lightPalette,
            onClearHistory: () => setState(() {
              _alertLog.clear();
              _activeLogEntry = null;
            }),
          ),
          ClearLaneSettingsTab(
            settings: _settings,
            palette: lightPalette,
            onChanged: _onSettingsChanged,
            onChangeRole: () => Navigator.pop(context),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Color(0xFFE5E7EB), width: 1),
        ),
      ),
      child: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: _brandBlueSoft,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? _brandBlue : const Color(0xFF475569),
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected ? _brandBlue : const Color(0xFF475569),
              size: 23,
            );
          }),
        ),
        child: NavigationBar(
          height: 68,
          selectedIndex: _currentTab,
          onDestinationSelected: (i) => setState(() => _currentTab = i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map_outlined),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: _alertLog.isNotEmpty,
                backgroundColor: _alertCrimson,
                label: Text('${_alertLog.length}'),
                child: const Icon(Icons.notifications_none_rounded),
              ),
              selectedIcon: const Icon(Icons.notifications_rounded),
              label: 'Notifications',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardTab() {
    final you = LatLng(_lat, _lng);
    final amb = _ambulancePos;
    final zoneM = _settings.alertRadiusM.round();
    final isInsideZone = _isApproaching &&
        _distanceM != null &&
        _distanceM! <= _settings.alertRadiusM;
    final showAlertBanner = isInsideZone && !_alertBannerDismissed;

    final List<LatLng> routePts = amb == null
        ? const []
        : [
            LatLng(amb.latitude, amb.longitude - 0.004),
            amb,
            you,
            LatLng(you.latitude + 0.005, you.longitude),
          ];

    return Column(
      children: [
        _buildTopLocationBar(zoneM),
        Expanded(
          child: Stack(
            children: [
              // Light map with dashed alert zone circle
              Positioned.fill(
                child: OsmMapWidget(
                  currentPosition: you,
                  isAmbulance: false,
                  ambulancePosition: amb,
                  routePoints: routePts,
                  routeColor: _brandBlue,
                  routeOutlineColor: _brandBlue,
                  useBlueDotMarker: true,
                  darkTiles: false,
                  showZoomControls: true,
                  zoomControlsBottom: 72,
                  mapController: _mapController,
                  initialZoom: 15.8,
                  onMapReady: () {
                    _mapReady = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _recenterMap();
                    });
                  },
                ),
              ),

              // Conditional Emergency Alert banner (ONLY when reaching near inside alert zone)
              if (showAlertBanner)
                Positioned(
                  top: 10,
                  left: 14,
                  right: 14,
                  child: _buildEmergencyAlertBanner(),
                ),

              // Recenter live GPS button
              Positioned(
                right: 14,
                bottom: 16,
                child: Material(
                  color: Colors.white,
                  elevation: 3,
                  shadowColor: Colors.black.withValues(alpha: 0.14),
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: () {
                      if (!_settings.liveLocation) {
                        _onSettingsChanged(
                          _settings.copyWith(liveLocation: true),
                        );
                      }
                      _recenterMap();
                      _updateAddressIfNeeded(_lat, _lng);
                    },
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.my_location_rounded,
                        size: 21,
                        color: _brandBlue,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTopLocationBar(int zoneM) {
    return Container(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: _brandBlueSoft,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.location_on_outlined,
                    color: _brandBlue,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () {
                    _updateAddressIfNeeded(_lat, _lng);
                    _recenterMap();
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        !_settings.liveLocation
                            ? 'GPS Location (Paused)'
                            : _connected
                                ? 'Your GPS Location '
                                : 'Your GPS Location',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _locationAddress,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: _brandBlueSoft,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  onTap: () => setState(() => _currentTab = 2),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    child: Text(
                      'Alert Zone: $zoneM m',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmergencyAlertBanner() {
    return Container(
      decoration: BoxDecoration(
        color: _alertCrimson,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _alertCrimson.withValues(alpha: 0.40),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.16),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.notifications_active_outlined,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Emergency Alert!',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'An ambulance is approaching nearby. Please give way.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => setState(() => _alertBannerDismissed = true),
                borderRadius: BorderRadius.circular(20),
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
