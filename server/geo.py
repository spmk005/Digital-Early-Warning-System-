import math


def is_valid_coord(lat: float, lng: float) -> bool:
    """Validate that latitude and longitude are finite numbers within Earth's bounds."""
    if not isinstance(lat, (int, float)) or not isinstance(lng, (int, float)):
        return False
    if math.isnan(lat) or math.isnan(lng) or math.isinf(lat) or math.isinf(lng):
        return False
    return -90.0 <= lat <= 90.0 and -180.0 <= lng <= 180.0


def haversine_meters(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Calculate the great-circle distance in meters between two GPS coordinates."""
    earth_radius_m = 6_371_000.0
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)

    a = (
        math.sin(dphi / 2.0) ** 2
        + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2.0) ** 2
    )
    return 2.0 * earth_radius_m * math.atan2(math.sqrt(a), math.sqrt(1.0 - a))


def is_within_radius(
    amb_lat: float,
    amb_lng: float,
    civ_lat: float,
    civ_lng: float,
    radius_m: float,
) -> tuple[bool, float]:
    """Return (is_inside, distance_meters). Swap this for Shapely corridor logic later."""
    dist = haversine_meters(amb_lat, amb_lng, civ_lat, civ_lng)
    return dist <= radius_m, dist