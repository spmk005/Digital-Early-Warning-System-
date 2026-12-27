import 'package:latlong2/latlong.dart';

class Hospital {
  const Hospital({
    required this.id,
    required this.code,
    required this.name,
    required this.shortName,
    required this.specialty,
    required this.etaMinutes,
    required this.distanceKm,
    required this.erBaysOpen,
    required this.statusLabel,
    required this.isTraumaLevel1,
    required this.position,
  });

  final String id;
  final String code;
  final String name;
  final String shortName;
  final String specialty;
  final int etaMinutes;
  final double distanceKm;
  final int erBaysOpen;
  final String statusLabel;
  final bool isTraumaLevel1;
  final LatLng position;

  String get baysLabel =>
      erBaysOpen == 1 ? '1 ER Bay Left' : '$erBaysOpen ER Bays Open';

  bool get isLowBays => erBaysOpen <= 1;

  static const List<Hospital> demoHospitals = [
    Hospital(
      id: 'h1',
      code: 'H1',
      name: 'Mercy General Hospital',
      shortName: 'Mercy General',
      specialty: 'Level I Trauma · Cardiac & Stroke',
      etaMinutes: 4,
      distanceKm: 1.4,
      erBaysOpen: 3,
      statusLabel: 'Signal Priority Active',
      isTraumaLevel1: true,
      position: LatLng(10.0205, 76.3485),
    ),
    Hospital(
      id: 'h2',
      code: 'H2',
      name: 'St. Jude Medical Center',
      shortName: 'St. Jude Medical',
      specialty: 'Level II Trauma · General ER',
      etaMinutes: 6,
      distanceKm: 2.1,
      erBaysOpen: 1,
      statusLabel: 'Moderate Wait',
      isTraumaLevel1: false,
      position: LatLng(10.0218, 76.3382),
    ),
    Hospital(
      id: 'h3',
      code: 'H3',
      name: 'Metro Valley Hospital',
      shortName: 'Metro Valley',
      specialty: 'Level I Trauma · Pediatrics',
      etaMinutes: 9,
      distanceKm: 3.2,
      erBaysOpen: 5,
      statusLabel: 'Clear Corridor',
      isTraumaLevel1: true,
      position: LatLng(10.0110, 76.3510),
    ),
  ];
}
