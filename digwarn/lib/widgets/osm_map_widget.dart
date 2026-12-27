import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/hospital.dart';
import '../theme/app_colors.dart';

class OsmMapWidget extends StatelessWidget {
  const OsmMapWidget({
    super.key,
    required this.currentPosition,
    this.isAmbulance = false,
    this.destination,
    this.ambulancePosition,
    this.extraAmbulancePositions = const [],
    this.routePoints = const [],
    this.corridorPoints = const [],
    this.corridorColor = AppColors.clAmber,
    this.alertRangeMeters,
    this.alertRangeColor = AppColors.clGreen,
    this.dashedRangeCircle = false,
    this.rangeCircleLabel,
    this.hospitals = const [],
    this.selectedHospitalId,
    this.onHospitalTap,
    this.onTap,
    this.mapController,
    this.initialZoom = 14.0,
    this.routeColor = AppColors.teal,
    this.routeOutlineColor,
    this.useYouMarker = false,
    this.useBlueDotMarker = false,
    this.showHeadingCone = false,
    this.headingDegrees = 0.0,
    this.darkTiles = false,
    this.showZoomControls = false,
    this.zoomControlsBottom = 72.0,
    this.useDarkHospitalBadge = false,
    this.useCrossAmbulancePin = false,
    this.onMapReady,
  });

  final LatLng currentPosition;
  final bool isAmbulance;
  final LatLng? destination;
  final LatLng? ambulancePosition;
  final List<LatLng> extraAmbulancePositions;
  final List<LatLng> routePoints;
  final List<LatLng> corridorPoints;
  final Color corridorColor;
  final double? alertRangeMeters;
  final Color alertRangeColor;
  final bool dashedRangeCircle;
  final String? rangeCircleLabel;
  final List<Hospital> hospitals;
  final String? selectedHospitalId;
  final void Function(Hospital hospital)? onHospitalTap;
  final void Function(TapPosition tapPosition, LatLng point)? onTap;
  final MapController? mapController;
  final double initialZoom;
  final Color routeColor;
  final Color? routeOutlineColor;
  final bool useYouMarker;
  final bool useBlueDotMarker;
  final bool showHeadingCone;
  final double headingDegrees;
  final bool darkTiles;
  final bool showZoomControls;
  final double zoomControlsBottom;
  final bool useDarkHospitalBadge;
  final bool useCrossAmbulancePin;
  final VoidCallback? onMapReady;

  static const ColorFilter _darkTileFilter = ColorFilter.matrix(<double>[
    -0.65, 0, 0, 0, 178,
    0, -0.62, 0, 0, 182,
    0, 0, -0.52, 0, 198,
    0, 0, 0, 1, 0,
  ]);

  List<LatLng> _buildCirclePolygon(LatLng center, double radiusMeters) {
    const steps = 64;
    const metersPerDegLat = 111139.0;
    final metersPerDegLng =
        metersPerDegLat * math.cos(center.latitude * math.pi / 180.0);
    final pts = <LatLng>[];
    for (int i = 0; i <= steps; i++) {
      final angle = (2 * math.pi * i) / steps;
      final dLat = (radiusMeters * math.sin(angle)) / metersPerDegLat;
      final dLng = (radiusMeters * math.cos(angle)) / metersPerDegLng;
      pts.add(LatLng(center.latitude + dLat, center.longitude + dLng));
    }
    return pts;
  }

  @override
  Widget build(BuildContext context) {
    final tileLayer = TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.example.digwarn',
    );

    final circleLabelPoint =
        (alertRangeMeters != null && alertRangeMeters! > 0 && rangeCircleLabel != null)
            ? LatLng(
                currentPosition.latitude + (alertRangeMeters! / 111139.0) + 0.00028,
                currentPosition.longitude,
              )
            : null;

    final mapWidget = FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: currentPosition,
        initialZoom: initialZoom,
        minZoom: 3.0,
        maxZoom: 19.0,
        onTap: onTap,
        onMapReady: onMapReady,
        backgroundColor:
            darkTiles ? const Color(0xFF141D2E) : const Color(0xFFEFF3F8),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        if (darkTiles)
          ColorFiltered(colorFilter: _darkTileFilter, child: tileLayer)
        else
          tileLayer,
        if (alertRangeMeters != null && alertRangeMeters! > 0)
          CircleLayer(
            circles: [
              CircleMarker(
                point: currentPosition,
                radius: alertRangeMeters!,
                useRadiusInMeter: true,
                color: alertRangeColor.withValues(
                  alpha: dashedRangeCircle
                      ? 0.08
                      : (darkTiles ? 0.11 : 0.09),
                ),
                borderColor: dashedRangeCircle
                    ? Colors.transparent
                    : alertRangeColor.withValues(alpha: 0.55),
                borderStrokeWidth: dashedRangeCircle ? 0 : 1.8,
              ),
            ],
          ),
        if (alertRangeMeters != null &&
            alertRangeMeters! > 0 &&
            dashedRangeCircle)
          PolylineLayer(
            polylines: [
              Polyline(
                points: _buildCirclePolygon(currentPosition, alertRangeMeters!),
                color: alertRangeColor.withValues(alpha: 0.85),
                strokeWidth: 2.0,
                pattern: StrokePattern.dashed(segments: const [8, 6]),
              ),
            ],
          ),
        if (corridorPoints.isNotEmpty)
          PolylineLayer(
            polylines: [
              Polyline(
                points: corridorPoints,
                color: corridorColor.withValues(alpha: 0.28),
                strokeWidth: 14,
                strokeCap: StrokeCap.round,
              ),
              Polyline(
                points: corridorPoints,
                color: corridorColor.withValues(alpha: 0.85),
                strokeWidth: 4,
                strokeCap: StrokeCap.round,
              ),
            ],
          ),
        if (routePoints.isNotEmpty)
          PolylineLayer(
            polylines: [
              Polyline(
                points: routePoints,
                color: routeOutlineColor ??
                    routeColor.withValues(alpha: darkTiles ? 0.35 : 0.22),
                strokeWidth: routeOutlineColor != null ? 8 : (darkTiles ? 9 : 10),
                strokeCap: StrokeCap.round,
                strokeJoin: StrokeJoin.round,
              ),
              Polyline(
                points: routePoints,
                color: routeOutlineColor != null ? Colors.white : routeColor,
                strokeWidth: routeOutlineColor != null ? 2.8 : 3.5,
                pattern: StrokePattern.dashed(segments: const [8, 6]),
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (circleLabelPoint != null)
              Marker(
                point: circleLabelPoint,
                width: 150,
                height: 22,
                child: IgnorePointer(
                  child: Center(
                    child: Text(
                      rangeCircleLabel!,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: alertRangeColor,
                        shadows: const [
                          Shadow(
                            color: Colors.white,
                            blurRadius: 4,
                          ),
                          Shadow(
                            color: Colors.white,
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            for (final hospital in hospitals)
              Marker(
                point: hospital.position,
                width: 34,
                height: 34,
                child: GestureDetector(
                  onTap: onHospitalTap == null
                      ? null
                      : () => onHospitalTap!(hospital),
                  child: useDarkHospitalBadge
                      ? _DarkHospitalBadge(selected: hospital.id == selectedHospitalId)
                      : _HospitalMarker(
                          code: hospital.code,
                          selected: hospital.id == selectedHospitalId,
                        ),
                ),
              ),
            if (destination != null &&
                !hospitals.any((h) =>
                    h.position.latitude == destination!.latitude &&
                    h.position.longitude == destination!.longitude))
              Marker(
                point: destination!,
                width: 38,
                height: 38,
                child: const Icon(
                  Icons.location_on,
                  color: AppColors.teal,
                  size: 36,
                ),
              ),
            for (final pos in extraAmbulancePositions)
              Marker(
                point: pos,
                width: 34,
                height: 34,
                child: const _CompactAmbulanceMarker(),
              ),
            if (ambulancePosition != null && !isAmbulance)
              Marker(
                point: ambulancePosition!,
                width: 52,
                height: 52,
                child: _AmbulanceCrossMarker(color: routeColor),
              ),
            Marker(
              point: currentPosition,
              width: showHeadingCone ? 76 : (useBlueDotMarker ? 34 : 42),
              height: showHeadingCone
                  ? 76
                  : (useBlueDotMarker
                      ? 34
                      : useYouMarker
                          ? 30
                          : 42),
              child: isAmbulance
                  ? (useCrossAmbulancePin
                      ? const _AmbulanceCrossMarker(color: Color(0xFFDC2626))
                      : const _AmbulancePin())
                  : useBlueDotMarker
                      ? _BlueLocationDot(
                          showHeadingCone: showHeadingCone,
                          headingDegrees: headingDegrees,
                        )
                      : useYouMarker
                          ? const _YouMarker()
                          : const Icon(
                              Icons.my_location,
                              color: AppColors.teal,
                              size: 30,
                            ),
            ),
          ],
        ),
      ],
    );

    if (!showZoomControls || mapController == null) {
      return mapWidget;
    }

    void zoomBy(double delta) {
      try {
        final cam = mapController!.camera;
        final next = (cam.zoom + delta).clamp(3.0, 19.0);
        mapController!.move(cam.center, next);
      } catch (_) {}
    }

    return Stack(
      children: [
        mapWidget,
        Positioned(
          right: 14,
          bottom: zoomControlsBottom,
          child: Material(
            color: darkTiles ? const Color(0xFF1E293B) : Colors.white,
            elevation: 3,
            shadowColor: Colors.black.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () => zoomBy(1.0),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(12)),
                  child: SizedBox(
                    width: 42,
                    height: 40,
                    child: Icon(
                      Icons.add_rounded,
                      size: 20,
                      color: darkTiles ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ),
                Container(
                  width: 28,
                  height: 1,
                  color: darkTiles
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
                InkWell(
                  onTap: () => zoomBy(-1.0),
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(12)),
                  child: SizedBox(
                    width: 42,
                    height: 40,
                    child: Icon(
                      Icons.remove_rounded,
                      size: 20,
                      color: darkTiles ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BlueLocationDot extends StatelessWidget {
  const _BlueLocationDot({
    this.showHeadingCone = false,
    this.headingDegrees = 0.0,
  });

  final bool showHeadingCone;
  final double headingDegrees;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (showHeadingCone)
          Transform.rotate(
            angle: headingDegrees * math.pi / 180.0,
            child: const SizedBox(
              width: 76,
              height: 76,
              child: CustomPaint(painter: _HeadingConePainter()),
            ),
          ),
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF2563EB).withValues(alpha: 0.22),
          ),
        ),
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF2563EB),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeadingConePainter extends CustomPainter {
  const _HeadingConePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.darkBlueDot.withValues(alpha: 0.42),
          AppColors.darkBlueDot.withValues(alpha: 0.0),
        ],
      ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2 - math.pi / 6,
      math.pi / 3,
      true,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CompactAmbulanceMarker extends StatelessWidget {
  const _CompactAmbulanceMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: AppColors.clRed,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.add, color: Colors.white, size: 17),
    );
  }
}

class _AmbulancePin extends StatelessWidget {
  const _AmbulancePin();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.alertRed.withValues(alpha: 0.22),
          ),
        ),
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Container(
            width: 14,
            height: 14,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.alertRed,
            ),
          ),
        ),
      ],
    );
  }
}

class _AmbulanceCrossMarker extends StatelessWidget {
  const _AmbulanceCrossMarker({this.color = const Color(0xFFBE0B26)});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.20),
          ),
        ),
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.38),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.add, color: Colors.white, size: 20),
        ),
      ],
    );
  }
}

class _YouMarker extends StatelessWidget {
  const _YouMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.teal,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: Colors.white, width: 1.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: const Text(
        'YOU',
        style: TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _DarkHospitalBadge extends StatelessWidget {
  const _DarkHospitalBadge({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? const Color(0xFF0F172A) : Colors.white,
        border: Border.all(
          color: selected ? Colors.white : const Color(0xFF0F172A),
          width: selected ? 2.5 : 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        'H',
        style: TextStyle(
          color: selected ? Colors.white : const Color(0xFF0F172A),
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _HospitalMarker extends StatelessWidget {
  const _HospitalMarker({
    required this.code,
    required this.selected,
  });

  final String code;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.teal : Colors.white,
        border: Border.all(
          color: AppColors.teal,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        code,
        style: TextStyle(
          color: selected ? Colors.white : AppColors.tealDark,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
