import json
import math
import paho.mqtt.client as mqtt
from routing import compute_route

BROKER = "broker.emqx.io"
PORT = 1883
ALERT_RADIUS_METERS = 100.0

civilians = {}  # { "civ_1": (lat, lng) }


def haversine_meters(lat1, lon1, lat2, lon2):
    R = 6371000
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = (
        math.sin(dphi / 2) ** 2
        + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2) ** 2
    )
    return 2 * R * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def on_connect(client, userdata, flags, reason_code, properties):
    print(f"CONNECTED to {BROKER}:{PORT} (code: {reason_code})", flush=True)
    client.subscribe("v2x/demo/civilians/+")
    client.subscribe("v2x/demo/ambulances/+")
    client.subscribe("v2x/demo/route_request/+")
    print("Waiting for GPS updates and route requests...", flush=True)


def on_message(client, userdata, msg):
    topic = msg.topic
    try:
        data = json.loads(msg.payload.decode())
    except Exception as e:
        print(f"Bad payload on {topic}: {e}", flush=True)
        return

    if topic.startswith("v2x/demo/route_request/"):
        amb_id = topic.split("/")[-1]
        try:
            start_lat, start_lng = data["start"]
            dest_lat, dest_lng = data["dest"]
            print(f"[Route Request] {amb_id}: ({start_lat}, {start_lng}) -> ({dest_lat}, {dest_lng})", flush=True)
            coords = compute_route(start_lat, start_lng, dest_lat, dest_lng)
            payload = json.dumps({"ambulance_id": amb_id, "coordinates": coords})
            client.publish(f"v2x/demo/route/{amb_id}", payload, qos=1)
            print(f"  --> Published route ({len(coords)} points) to v2x/demo/route/{amb_id}", flush=True)
        except Exception as e:
            print(f"Route error for {amb_id}: {e}", flush=True)
        return

    try:
        lat, lng = data["lat"], data["lng"]
    except KeyError as e:
        print(f"Missing lat/lng on {topic}: {e}", flush=True)
        return

    if topic.startswith("v2x/demo/civilians/"):
        civ_id = topic.split("/")[-1]
        civilians[civ_id] = (lat, lng)
        print(f"[Civilian] {civ_id} -> ({lat:.5f}, {lng:.5f})", flush=True)

    elif topic.startswith("v2x/demo/ambulances/"):
        amb_id = topic.split("/")[-1]
        print(f"[Ambulance] {amb_id} -> ({lat:.5f}, {lng:.5f})", flush=True)

        for civ_id, (c_lat, c_lng) in civilians.items():
            dist = haversine_meters(lat, lng, c_lat, c_lng)
            if dist <= ALERT_RADIUS_METERS:
                alert = json.dumps({
                    "type": "EV_NEARBY",
                    "ambulance_id": amb_id,
                    "distance_m": round(dist, 1),
                })
                client.publish(f"v2x/demo/alerts/{civ_id}", alert, qos=1)
                print(f"  --> ALERT sent to {civ_id} ({dist:.1f} m away)", flush=True)


print("Starting master.py...", flush=True)
client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
client.on_connect = on_connect
client.on_message = on_message
client.connect(BROKER, PORT, 60)
client.loop_forever()