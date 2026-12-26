import os
import math
import requests
import osmnx as ox
import networkx as nx
from dotenv import load_dotenv

load_dotenv(os.path.join(os.path.dirname(__file__), ".env"))
TOMTOM_API_KEY = os.getenv("TOMTOM_API_KEY")
GRAPH_PATH = os.path.join(os.path.dirname(__file__), "map.graphml")

_graph = None


def get_graph(center_lat, center_lng, dist_meters=5000):
    """Load cached OSM road network, or download and cache it on first run."""
    global _graph
    if _graph is not None:
        return _graph

    if os.path.exists(GRAPH_PATH):
        print(f"Loading cached road network from {GRAPH_PATH}...", flush=True)
        _graph = ox.load_graphml(GRAPH_PATH)
    else:
        print(f"Downloading OSM road network ({dist_meters}m radius)...", flush=True)
        _graph = ox.graph_from_point(
            (center_lat, center_lng), dist=dist_meters, network_type="drive"
        )
        _graph = ox.routing.add_edge_speeds(_graph)
        _graph = ox.routing.add_edge_travel_times(_graph)
        ox.save_graphml(_graph, GRAPH_PATH)
        print("Road network cached to map.graphml.", flush=True)

    return _graph


def get_tomtom_traffic(lat, lon):
    """Fetch live speed and road closure status from TomTom for a coordinate."""
    if not TOMTOM_API_KEY:
        return None
    url = "https://api.tomtom.com/traffic/services/4/flowSegmentData/absolute/10/json"
    try:
        res = requests.get(url, params={"point": f"{lat},{lon}", "key": TOMTOM_API_KEY}, timeout=4)
        res.raise_for_status()
        flow = res.json().get("flowSegmentData", {})
        return {
            "current_speed": flow.get("currentSpeed"),
            "free_flow_speed": flow.get("freeFlowSpeed"),
            "road_closure": flow.get("roadClosure", False),
        }
    except Exception as e:
        print(f"TomTom API warning: {e}", flush=True)
        return None


def _heuristic(u, v, G):
    """Straight-line travel time heuristic (seconds) for A*."""
    y1, x1 = G.nodes[u]["y"], G.nodes[u]["x"]
    y2, x2 = G.nodes[v]["y"], G.nodes[v]["x"]
    # Approx meters per degree, assuming max speed ~25 m/s (90 km/h)
    dist_m = math.hypot((y2 - y1) * 111320, (x2 - x1) * 111320 * math.cos(math.radians(y1)))
    return dist_m / 25.0


def compute_route(start_lat, start_lng, dest_lat, dest_lng):
    """Run A* on the OSM graph and return [[lat, lng], ...] coordinates."""
    G = get_graph(start_lat, start_lng)

    orig_node = ox.distance.nearest_nodes(G, X=start_lng, Y=start_lat)
    dest_node = ox.distance.nearest_nodes(G, X=dest_lng, Y=dest_lat)

    # Check live TomTom traffic at the midpoint and log it
    mid_lat, mid_lng = (start_lat + dest_lat) / 2, (start_lng + dest_lng) / 2
    traffic = get_tomtom_traffic(mid_lat, mid_lng)
    if traffic:
        print(
            f"[TomTom] Live speed: {traffic['current_speed']} km/h "
            f"(free-flow: {traffic['free_flow_speed']} km/h, closed: {traffic['road_closure']})",
            flush=True,
        )

    route_nodes = nx.astar_path(
        G,
        orig_node,
        dest_node,
        heuristic=lambda u, v: _heuristic(u, v, G),
        weight="travel_time",
    )

    coords = [[G.nodes[n]["y"], G.nodes[n]["x"]] for n in route_nodes]
    return coords