import json
import math
import time
import paho.mqtt.client as mqtt

BROKER = "broker.emqx.io"
PORT = 1883
ALERT_RADIUS_METERS = 500.0
DISTANCE_JITTER_METERS = 5.0

civilians = {}        # { "civ_1": (lat, lng) }
last_amb_state = {}   # { "amb_1": (lat, lng, timestamp) }
last_pair_dist = {}   # { ("amb_1", "civ_1"): dist_m }
active_alerts = set() # { ("amb_1", "civ_1") }

COMPASS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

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

def bearing_compass(lat1, lon1, lat2, lon2):
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dlambda = math.radians(lon2 - lon1)
    y = math.sin(dlambda) * math.cos(phi2)
    x = math.cos(phi1) * math.sin(phi2) - math.sin(phi1) * math.cos(phi2) * math.cos(dlambda)
    deg = (math.degrees(math.atan2(y, x)) + 360) % 360
    return COMPASS[int((deg + 22.5) // 45) % 8]

def on_connect(client, userdata, flags, reason_code, properties):
    print(f"CONNECTED to {BROKER}:{PORT} (code: {reason_code})", flush=True)
    client.subscribe("v2x/demo/civilians/+")
    client.subscribe("v2x/demo/ambulances/+")
    print(f"Waiting for GPS updates (alert radius: {ALERT_RADIUS_METERS}m)...", flush=True)

def on_message(client, userdata, msg):
    topic = msg.topic
    try:
        data = json.loads(msg.payload.decode())
        lat, lng = float(data["lat"]), float(data["lng"])
    except Exception as e:
        print(f"Bad payload on {topic}: {e}", flush=True)
        return

    if topic.startswith("v2x/demo/civilians/"):
        civ_id = topic.split("/")[-1]
        civilians[civ_id] = (lat, lng)
        print(f"[Civilian] {civ_id} -> ({lat:.5f}, {lng:.5f})", flush=True)

    elif topic.startswith("v2x/demo/ambulances/"):
        amb_id = topic.split("/")[-1]
        now = time.monotonic()
        direction = None
        speed_mps = 0.0
        prev_amb = last_amb_state.get(amb_id)
        if prev_amb is not None:
            p_lat, p_lng, p_ts = prev_amb
            moved = haversine_meters(p_lat, p_lng, lat, lng)
            dt = now - p_ts
            if moved > 1.0 and dt > 0:
                direction = bearing_compass(p_lat, p_lng, lat, lng)
                speed_mps = moved / dt
        last_amb_state[amb_id] = (lat, lng, now)

        print(f"[Ambulance] {amb_id} -> ({lat:.5f}, {lng:.5f})", flush=True)

        for civ_id, (c_lat, c_lng) in civilians.items():
            pair = (amb_id, civ_id)
            dist = haversine_meters(lat, lng, c_lat, c_lng)
            prev_dist = last_pair_dist.get(pair)
            last_pair_dist[pair] = dist

            approaching = prev_dist is None or dist <= prev_dist + DISTANCE_JITTER_METERS
            if dist <= ALERT_RADIUS_METERS and approaching:
                payload = {
                    "type": "EV_NEARBY",
                    "ambulance_id": amb_id,
                    "distance_m": round(dist, 1),
                    "lat": lat,
                    "lng": lng,
                    "approaching": True,
                    "movement": "Moving toward you" if speed_mps > 1.0 else "Nearby",
                }
                if direction:
                    payload["direction"] = direction
                if speed_mps > 1.5:
                    payload["eta_s"] = max(1, round(dist / speed_mps))
                client.publish(f"v2x/demo/alerts/{civ_id}", json.dumps(payload), qos=1)
                active_alerts.add(pair)
                print(f"  --> ALERT sent to {civ_id} ({dist:.1f} m away, dir={direction})", flush=True)
            elif pair in active_alerts:
                clear_payload = json.dumps({
                    "type": "EV_CLEAR",
                    "ambulance_id": amb_id,
                    "distance_m": round(dist, 1),
                    "approaching": False,
                })
                client.publish(f"v2x/demo/alerts/{civ_id}", clear_payload, qos=1)
                active_alerts.discard(pair)
                print(f"  --> CLEAR sent to {civ_id} ({dist:.1f} m away)", flush=True)

print("Starting master.py...", flush=True)
client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
client.on_connect = on_connect
client.on_message = on_message
client.connect(BROKER, PORT, 60)
client.loop_forever()
