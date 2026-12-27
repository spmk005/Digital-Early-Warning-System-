import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../models/hospital.dart';
import '../services/geocoding_service.dart';
import '../services/mqtt_service.dart';
import '../services/routing_service.dart';
import '../theme/app_colors.dart';
import '../widgets/osm_map_widget.dart';

class AmbulanceScreen extends StatefulWidget {
  const AmbulanceScreen({super.key, this.enableLiveRouting = true});

  final bool enableLiveRouting;

  @override
  State<AmbulanceScreen> createState() => _AmbulanceScreenState();
}

class _AmbulanceScreenState extends State<AmbulanceScreen> {
  static const String _id = 'amb_1';
  static const Color _accentRed = Color(0xFFDC2626);
  static const Color _accentRedSoft = Color(0xFFFEE2E2);
  static const Color _liveGreenSoft = Color(0xFFDCFCE7);
  static const Color _liveGreen = Color(0xFF16A34A);
  static const Color _liveGreenText = Color(0xFF065F46);

  final MqttService _mqttService = MqttService();
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  Timer? _gpsTimer;

  int _currentTab = 0;
  bool _connected = false;
  bool _connecting = false;
  bool _isGeocoding = false;
  bool _isFetchingHospitals = false;
  bool _mapReady = false;
  bool _hasCenteredOnFirstFix = false;
  String _status = 'Disconnected';
  String _searchQuery = '';

  double _lat = 10.0159;
  double _lng = 76.3419;
  double? _lastGeocodedLat;
  double? _lastGeocodedLng;
  double? _lastHospitalLat;
  double? _lastHospitalLng;
  String _locationAddress = 'Locating GPS...';

  List<Hospital> _hospitals = Hospital.demoHospitals;
  Hospital _selectedHospital = Hospital.demoHospitals.first;
  LatLng? _customDestination;
  List<LatLng> _routePoints = [];
  RoadRoute? _activeRoadRoute;
  bool _loadingRoute = false;
  int _routeRequestId = 0;
  LatLng? _lastRoutedStart;
  LatLng? _lastRoutedEnd;

  @override
  void initState() {
    super.initState();
    _routePoints = [LatLng(_lat, _lng), _selectedHospital.position];
    if (widget.enableLiveRouting) {
      _locationAddress =
          '${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}';
      _initLocationAndData();
      _connectAndStart();
    } else {
      _locationAddress =
          '${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)}';
    }
  }

  Future<void> _initLocationAndData() async {
    try {
      await Geolocator.requestPermission();
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      final fix = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        _locationAddress =
            '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
      });
      _centerOnPosition(fix, zoom: 14.8);
      _hasCenteredOnFirstFix = true;
      await Future.wait([
        _updateAddressIfNeeded(pos.latitude, pos.longitude),
        _loadNearbyHospitalsIfNeeded(pos.latitude, pos.longitude),
      ]);
    } catch (_) {
      await _updateAddressIfNeeded(_lat, _lng);
      await _loadNearbyHospitalsIfNeeded(_lat, _lng);
      _fetchRoadRoute(LatLng(_lat, _lng), _selectedHospital.position);
    }
  }

  Future<void> _loadNearbyHospitalsIfNeeded(double lat, double lng) async {
    if (_isFetchingHospitals || !widget.enableLiveRouting) return;
    if (_lastHospitalLat != null && _lastHospitalLng != null) {
      if (_approxMeters(
            LatLng(_lastHospitalLat!, _lastHospitalLng!),
            LatLng(lat, lng),
          ) <
          3000) {
        return;
      }
    }
    _isFetchingHospitals = true;
    try {
      final fetched = await GeocodingService.fetchNearbyHospitals(lat, lng);
      if (!mounted || fetched.isEmpty) return;
      _lastHospitalLat = lat;
      _lastHospitalLng = lng;
      setState(() {
        _hospitals = fetched;
        if (_customDestination == null) {
          _selectedHospital = fetched.first;
          _activeRoadRoute = null;
          _routePoints = [LatLng(_lat, _lng), fetched.first.position];
        }
      });
      final target = _customDestination ?? fetched.first.position;
      await _fetchRoadRoute(LatLng(_lat, _lng), target, force: true);
      _recenterMap(target: target);
    } finally {
      _isFetchingHospitals = false;
    }
  }

  void _centerOnPosition(LatLng pos, {double zoom = 14.8}) {
    if (!_mapReady) return;
    try {
      _mapController.move(pos, zoom);
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    _gpsTimer?.cancel();
    _mqttService.disconnect();
    super.dispose();
  }

  List<Hospital> get _filteredHospitals {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _hospitals;
    return _hospitals
        .where((h) =>
            h.name.toLowerCase().contains(q) ||
            h.shortName.toLowerCase().contains(q) ||
            h.specialty.toLowerCase().contains(q))
        .toList();
  }

  double _approxMeters(LatLng a, LatLng b) {
    const metersPerDegLat = 111139.0;
    final dLat = (b.latitude - a.latitude) * metersPerDegLat;
    final dLng = (b.longitude - a.longitude) *
        metersPerDegLat *
        math.cos(a.latitude * math.pi / 180.0);
    return math.sqrt(dLat * dLat + dLng * dLng);
  }

  Future<void> _updateAddressIfNeeded(double lat, double lng) async {
    if (_isGeocoding || !widget.enableLiveRouting) return;
    if (_lastGeocodedLat != null && _lastGeocodedLng != null) {
      if (_approxMeters(
            LatLng(_lastGeocodedLat!, _lastGeocodedLng!),
            LatLng(lat, lng),
          ) <
          50) {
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
        _locationAddress =
            resolved ?? '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
      });
    } finally {
      _isGeocoding = false;
    }
  }

  Future<void> _fetchRoadRoute(
    LatLng start,
    LatLng end, {
    bool force = false,
  }) async {
    if (!widget.enableLiveRouting) return;
    if (!force &&
        _lastRoutedStart != null &&
        _lastRoutedEnd != null &&
        _approxMeters(_lastRoutedStart!, start) < 25 &&
        _approxMeters(_lastRoutedEnd!, end) < 10) {
      return;
    }

    final reqId = ++_routeRequestId;
    _lastRoutedStart = start;
    _lastRoutedEnd = end;
    if (mounted) {
      setState(() => _loadingRoute = true);
    }

    final route = await RoutingService.fetchDrivingRoute(start, end);
    if (!mounted || reqId != _routeRequestId) return;

    setState(() {
      _loadingRoute = false;
      if (route != null && route.points.length >= 2) {
        _activeRoadRoute = route;
        _routePoints = route.points;
      } else {
        _activeRoadRoute = null;
        _routePoints = [start, end];
      }
    });
  }

  Future<void> _connectAndStart() async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _status = 'Connecting to MQTT...';
    });

    try {
      await _mqttService.connect(id: _id, isAmbulance: true);
      if (!mounted) return;
      setState(() {
        _connected = true;
        _connecting = false;
        _status = 'Connected as AMBULANCE';
      });

      try {
        await Geolocator.requestPermission();
      } catch (_) {}

      _sendLocation(_lat, _lng);
      _gpsTimer?.cancel();
      _gpsTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
        try {
          final pos = await Geolocator.getCurrentPosition();
          _sendLocation(pos.latitude, pos.longitude);
        } catch (_) {
          _sendLocation(_lat, _lng);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connected = false;
        _connecting = false;
        _status = 'Error: $e';
      });
    }
  }

  void _sendLocation(double lat, double lng) {
    if (!mounted) return;
    final start = LatLng(lat, lng);
    final target = _customDestination ?? _selectedHospital.position;
    setState(() {
      _lat = lat;
      _lng = lng;
    });
    _updateAddressIfNeeded(lat, lng);
    _loadNearbyHospitalsIfNeeded(lat, lng);
    if (!_hasCenteredOnFirstFix) {
      _hasCenteredOnFirstFix = true;
      _centerOnPosition(start, zoom: 14.8);
    }
    _fetchRoadRoute(start, target);
    if (_connected) {
      _mqttService.publishLocation(
        id: _id,
        isAmbulance: true,
        lat: lat,
        lng: lng,
      );
    }
  }

  void _stop() {
    _gpsTimer?.cancel();
    _gpsTimer = null;
    _mqttService.disconnect();
    if (!mounted) return;
    setState(() {
      _connected = false;
      _connecting = false;
      _status = 'Disconnected';
    });
  }

  void _toggleLiveSharing() {
    if (_connected) {
      _stop();
    } else {
      _connectAndStart();
    }
  }

  void _selectHospital(Hospital hospital, {bool switchToDashboard = false}) {
    final start = LatLng(_lat, _lng);
    setState(() {
      _selectedHospital = hospital;
      _customDestination = null;
      _activeRoadRoute = null;
      _routePoints = [start, hospital.position];
      if (switchToDashboard) _currentTab = 0;
    });
    _fetchRoadRoute(start, hospital.position, force: true);
    _recenterMap(target: hospital.position);
  }

  void _recenterMap({LatLng? target}) {
    if (!_mapReady) return;
    try {
      final you = LatLng(_lat, _lng);
      final dest = target ?? _customDestination ?? _selectedHospital.position;
      if (_approxMeters(you, dest) <= 25000) {
        final mid = LatLng(
          (you.latitude + dest.latitude) / 2,
          (you.longitude + dest.longitude) / 2,
        );
        _mapController.move(mid, 14.3);
      } else {
        _mapController.move(you, 14.8);
      }
    } catch (_) {}
  }

  String _formatDropdownLabel() {
    if (_customDestination != null) {
      if (_activeRoadRoute != null) {
        final km = _activeRoadRoute!.distanceKm.toStringAsFixed(1);
        final mins = _activeRoadRoute!.etaMinutes;
        return 'Custom Pin · $km km ($mins mins)';
      }
      return 'Custom Pin';
    }
    final distKm =
        (_activeRoadRoute?.distanceKm ?? _selectedHospital.distanceKm)
            .toStringAsFixed(1);
    final eta = _activeRoadRoute?.etaMinutes ?? _selectedHospital.etaMinutes;
    final suffix = _loadingRoute ? '...' : '$distKm km ($eta mins)';
    return '${_selectedHospital.name} · $suffix';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: IndexedStack(
        index: _currentTab,
        children: [
          _buildDashboardTab(),
          _buildNearbyTab(),
          _buildProfileTab(),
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
          indicatorColor: _accentRedSoft,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? _accentRed : const Color(0xFF475569),
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected ? _accentRed : const Color(0xFF475569),
              size: 23,
            );
          }),
        ),
        child: NavigationBar(
          height: 68,
          selectedIndex: _currentTab,
          onDestinationSelected: (i) => setState(() => _currentTab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.emergency_outlined),
              selectedIcon: Icon(Icons.emergency),
              label: 'Dashboard',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_hospital_outlined),
              selectedIcon: Icon(Icons.local_hospital),
              label: 'Nearby',
            ),
            NavigationDestination(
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

    return Column(
      children: [
        _buildTopPanel(),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: OsmMapWidget(
                  currentPosition: you,
                  isAmbulance: true,
                  useCrossAmbulancePin: true,
                  useDarkHospitalBadge: true,
                  hospitals: _hospitals,
                  selectedHospitalId:
                      _customDestination == null ? _selectedHospital.id : null,
                  destination: _customDestination,
                  routePoints: _routePoints,
                  routeColor: _accentRed,
                  routeOutlineColor: _accentRed,
                  showZoomControls: true,
                  zoomControlsBottom: 72,
                  mapController: _mapController,
                  initialZoom: 14.5,
                  onMapReady: () {
                    _mapReady = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _recenterMap();
                    });
                  },
                  onHospitalTap: (h) => _selectHospital(h),
                  onTap: (_, point) {
                    final start = LatLng(_lat, _lng);
                    setState(() {
                      _customDestination = point;
                      _activeRoadRoute = null;
                      _routePoints = [start, point];
                    });
                    _fetchRoadRoute(start, point, force: true);
                  },
                ),
              ),
              Positioned(
                right: 14,
                bottom: 16,
                child: Material(
                  color: Colors.white,
                  elevation: 3,
                  shadowColor: Colors.black.withValues(alpha: 0.16),
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: _recenterMap,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.gps_fixed_rounded,
                        size: 21,
                        color: Color(0xFF0F172A),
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

  Widget _buildTopPanel() {
    final hospitals = _filteredHospitals;
    final dropdownItems = hospitals.isEmpty ? _hospitals : hospitals;
    final selectedValue =
        dropdownItems.any((h) => h.id == _selectedHospital.id)
            ? _selectedHospital.id
            : dropdownItems.first.id;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE5E7EB), width: 1),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            children: [
              // Row 1: Current GPS Location + Live Sharing pill
              Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: _accentRedSoft,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.gps_fixed_rounded,
                        color: _accentRed,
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
                          const Text(
                            'Current GPS Location',
                            style: TextStyle(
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
                    color:
                        _connected ? _liveGreenSoft : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      onTap: _toggleLiveSharing,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _connected
                                    ? _liveGreen
                                    : const Color(0xFF94A3B8),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _connected
                                  ? 'Live Sharing On'
                                  : _connecting
                                      ? 'Connecting...'
                                      : 'Live Sharing Off',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _connected
                                    ? _liveGreenText
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Row 2: Search nearby hospitals bar
              Container(
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(21),
                  border: Border.all(
                    color: const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search nearby hospitals...',
                    hintStyle: const TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF64748B),
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: Color(0xFF334155),
                    ),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Row 3: Selected hospital dropdown
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFCBD5E1),
                    width: 1,
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: selectedValue,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Color(0xFF334155),
                    ),
                    selectedItemBuilder: (_) {
                      return dropdownItems.map((_) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _formatDropdownLabel(),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        );
                      }).toList();
                    },
                    items: dropdownItems.map((h) {
                      return DropdownMenuItem<String>(
                        value: h.id,
                        child: Text(
                          '${h.name} · ${h.distanceKm.toStringAsFixed(1)} km (${h.etaMinutes} mins)',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      final target = _hospitals.firstWhere(
                        (h) => h.id == id,
                        orElse: () => _selectedHospital,
                      );
                      _selectHospital(target);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNearbyTab() {
    final hospitals = _filteredHospitals;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Nearby Hospitals',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${hospitals.length} hospitals available',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              itemCount: hospitals.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, index) {
                final hospital = hospitals[index];
                final selected = _customDestination == null &&
                    hospital.id == _selectedHospital.id;
                final liveEta = selected ? _activeRoadRoute?.etaMinutes : null;
                final liveDist = selected ? _activeRoadRoute?.distanceKm : null;

                return _HospitalCard(
                  hospital: hospital,
                  selected: selected,
                  liveEtaMinutes: liveEta,
                  liveDistanceKm: liveDist,
                  onTap: () =>
                      _selectHospital(hospital, switchToDashboard: true),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileTab() {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ambulance Profile',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Unit A-14 · Dispatch ID: amb_1',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'LIVE BROADCAST',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Status: $_status',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'GPS: ${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontFamily: 'monospace',
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _toggleLiveSharing,
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        _connected ? const Color(0xFF0F172A) : _accentRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    _connected ? 'Stop Live Sharing' : 'Start Live Sharing',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'SIMULATE POSITION (DESK TESTING)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          _sendLocation(10.0159, 76.3419);
                          setState(() => _currentTab = 0);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _accentRed,
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Nearby'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          _sendLocation(10.0250, 76.3500);
                          setState(() => _currentTab = 0);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _accentRed,
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Far Away'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0F172A),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.swap_horiz_rounded),
              label: const Text(
                'Switch Role (Ambulance / Civilian)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HospitalCard extends StatelessWidget {
  const _HospitalCard({
    required this.hospital,
    required this.selected,
    required this.onTap,
    this.liveEtaMinutes,
    this.liveDistanceKm,
  });

  final Hospital hospital;
  final bool selected;
  final int? liveEtaMinutes;
  final double? liveDistanceKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badgeBg =
        hospital.isLowBays ? AppColors.amberSoft : AppColors.greenSoft;
    final badgeText =
        hospital.isLowBays ? AppColors.amberText : AppColors.greenText;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? const Color(0xFFDC2626)
                  : const Color(0xFFE2E8F0),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hospital.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          hospital.specialty,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${liveEtaMinutes ?? hospital.etaMinutes} min',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace',
                          color: selected
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        '${(liveDistanceKm ?? hospital.distanceKm).toStringAsFixed(1)} km',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontFamily: 'monospace',
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      hospital.baysLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      selected ? 'Selected Route' : hospital.statusLabel,
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? const Color(0xFFDC2626)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
