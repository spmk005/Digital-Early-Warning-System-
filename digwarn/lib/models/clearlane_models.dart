enum TrafficSide { leftHand, rightHand }

enum CivilianAlertState { monitoring, approaching, critical, passed }

class AlertLogEntry {
  AlertLogEntry({
    required this.id,
    required this.unitId,
    required this.timestamp,
    required this.minDistanceM,
    required this.direction,
    required this.roadName,
    this.cleared = false,
  });

  final String id;
  final String unitId;
  final DateTime timestamp;
  double minDistanceM;
  String direction;
  String roadName;
  bool cleared;

  String get formattedMinDistance {
    if (minDistanceM >= 1000) {
      return '${(minDistanceM / 1000).toStringAsFixed(1)} km';
    }
    return '${minDistanceM.round()} m';
  }
}

class ClearLaneSettings {
  const ClearLaneSettings({
    this.alertRadiusM = 1500,
    this.earlyWarningM = 1000,
    this.criticalAlertM = 400,
    this.audioChime = true,
    this.voiceReadout = false,
    this.screenEdgeFlash = true,
    this.vibrationFeedback = true,
    this.autoDarkMode = true,
    this.trafficSide = TrafficSide.rightHand,
    this.showRangeCircle = true,
    this.liveLocation = true,
  });

  final double alertRadiusM;
  final double earlyWarningM;
  final double criticalAlertM;
  final bool audioChime;
  final bool voiceReadout;
  final bool screenEdgeFlash;
  final bool vibrationFeedback;
  final bool autoDarkMode;
  final TrafficSide trafficSide;
  final bool showRangeCircle;
  final bool liveLocation;

  ClearLaneSettings copyWith({
    double? alertRadiusM,
    double? earlyWarningM,
    double? criticalAlertM,
    bool? audioChime,
    bool? voiceReadout,
    bool? screenEdgeFlash,
    bool? vibrationFeedback,
    bool? autoDarkMode,
    TrafficSide? trafficSide,
    bool? showRangeCircle,
    bool? liveLocation,
  }) {
    final nextRadius = alertRadiusM ?? this.alertRadiusM;
    final nextEarly = (earlyWarningM ?? this.earlyWarningM).clamp(300.0, nextRadius);
    final nextCritical = (criticalAlertM ?? this.criticalAlertM).clamp(150.0, nextEarly - 50.0);
    return ClearLaneSettings(
      alertRadiusM: nextRadius,
      earlyWarningM: nextEarly,
      criticalAlertM: nextCritical,
      audioChime: audioChime ?? this.audioChime,
      voiceReadout: voiceReadout ?? this.voiceReadout,
      screenEdgeFlash: screenEdgeFlash ?? this.screenEdgeFlash,
      vibrationFeedback: vibrationFeedback ?? this.vibrationFeedback,
      autoDarkMode: autoDarkMode ?? this.autoDarkMode,
      trafficSide: trafficSide ?? this.trafficSide,
      showRangeCircle: showRangeCircle ?? this.showRangeCircle,
      liveLocation: liveLocation ?? this.liveLocation,
    );
  }
}
