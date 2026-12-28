import math
from pyproj import Transformer
from shapely.geometry import LineString, Point
from shapely.ops import transform

# Transformer: WGS84 GPS (lng, lat) -> Web Mercator meters (x, y)
_TO_METERS = Transformer.from_crs("EPSG:4326", "EPSG:3857", always_xy=True).transform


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
    """Fallback circular geofence when no route polyline is provided."""
    dist = haversine_meters(amb_lat, amb_lng, civ_lat, civ_lng)
    return dist <= radius_m, dist


def _trim_line_to_meters(metric_line: LineString, max_meters: float) -> LineString:
    """Slice a LineString so it only extends `max_meters` ahead of the ambulance."""
    if metric_line.length <= max_meters:
        return metric_line

    coords = list(metric_line.coords)
    trimmed = [coords[0]]
    accumulated = 0.0

    for i in range(1, len(coords)):
        seg = LineString([coords[i - 1], coords[i]])
        seg_len = seg.length
        if accumulated + seg_len >= max_meters:
            remaining = max_meters - accumulated
            cut_point = seg.interpolate(remaining)
            trimmed.append((cut_point.x, cut_point.y))
            break
        trimmed.append(coords[i])
        accumulated += seg_len

    return LineString(trimmed)


def build_corridor(
    amb_lat: float,
    amb_lng: float,
    route_points: list[tuple[float, float]],
    half_width_m: float = 12.0,
    lookahead_m: float = 200.0,
):
    """Build a flexible metric polygon bending along `route_points` ahead of the ambulance.
    Returns None if fewer than 2 valid points exist.
    """
    full_path = [(amb_lat, amb_lng)] + [
        (lat, lng) for lat, lng in route_points if is_valid_coord(lat, lng)
    ]
    if len(full_path) < 2:
        return None

    # Shapely expects (x, y) -> (lng, lat)
    metric_line = transform(_TO_METERS, LineString([(lng, lat) for lat, lng in full_path]))
    if metric_line.length == 0:
        return None

    ahead_line = _trim_line_to_meters(metric_line, lookahead_m)

    # cap_style=2 (flat) keeps the corridor starting cleanly at the ambulance's front bumper.
    # join_style=1 (round) bends smoothly around road curves.
    return ahead_line.buffer(half_width_m, cap_style=2, join_style=1)


def is_in_corridor(
    corridor,
    amb_lat: float,
    amb_lng: float,
    civ_lat: float,
    civ_lng: float,
) -> tuple[bool, float]:
    """Check if a civilian is inside the dynamic corridor polygon.
    Returns (is_inside, straight_line_distance_m).
    """
    dist = haversine_meters(amb_lat, amb_lng, civ_lat, civ_lng)
    civ_metric_pt = transform(_TO_METERS, Point(civ_lng, civ_lat))
    return corridor.covers(civ_metric_pt), dist