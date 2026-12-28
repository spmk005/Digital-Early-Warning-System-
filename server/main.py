import json
import signal
import sys
import paho.mqtt.client as mqtt

import config
from geo import build_corridor, is_in_corridor, is_valid_coord, is_within_radius
from state import VehicleStore

store = VehicleStore(
    stale_timeout_s=config.STALE_TIMEOUT_SECONDS,
    alert_cooldown_s=config.ALERT_COOLDOWN_SECONDS,
)


def publish_alert(
    client: mqtt.Client,
    civ_id: str,
    amb_id: str,
    alert_type: str,
    distance_m: float | None = None,
) -> None:
    payload: dict[str, object] = {
        "type": alert_type,
        "ambulance_id": amb_id,
    }
    if distance_m is not None:
        payload["distance_m"] = round(distance_m, 1)

    topic = config.TOPIC_ALERT_TEMPLATE.format(civ_id=civ_id)
    client.publish(topic, json.dumps(payload), qos=1)


def handle_stale_vehicles(client: mqtt.Client) -> None:
    for amb_id, civ_id in store.prune_stale():
        publish_alert(client, civ_id, amb_id, "EV_CLEAR")
        print(f"  --> CLEAR sent to {civ_id} (stale vehicle: {amb_id})", flush=True)


def on_connect(client, userdata, flags, reason_code, properties):
    print(f"CONNECTED to {config.MQTT_BROKER}:{config.MQTT_PORT} (code: {reason_code})", flush=True)
    client.subscribe(config.TOPIC_CIVILIANS_SUB)
    client.subscribe(config.TOPIC_AMBULANCES_SUB)
    print("Waiting for GPS updates...", flush=True)


def on_message(client, userdata, msg):
    topic = msg.topic
    try:
        data = json.loads(msg.payload.decode())
        lat, lng = float(data["lat"]), float(data["lng"])
    except Exception as e:
        print(f"Bad payload on {topic}: {e}", flush=True)
        return

    if not is_valid_coord(lat, lng):
        print(f"Invalid coordinates on {topic}: ({lat}, {lng})", flush=True)
        return

    handle_stale_vehicles(client)

    civ_prefix = f"{config.TOPIC_PREFIX}/civilians/"
    amb_prefix = f"{config.TOPIC_PREFIX}/ambulances/"

    if topic.startswith(civ_prefix):
        civ_id = topic.split("/")[-1]
        store.update_civilian(civ_id, lat, lng)
        print(f"[Civilian] {civ_id} -> ({lat:.5f}, {lng:.5f})", flush=True)

    elif topic.startswith(amb_prefix):
        amb_id = topic.split("/")[-1]
        store.update_ambulance(amb_id, lat, lng)
        print(f"[Ambulance] {amb_id} -> ({lat:.5f}, {lng:.5f})", flush=True)

        raw_route = data.get("route", [])
        route_points = [
            (float(pt[0]), float(pt[1]))
            for pt in raw_route
            if isinstance(pt, (list, tuple)) and len(pt) >= 2
        ]

        corridor = build_corridor(
            lat,
            lng,
            route_points,
            half_width_m=config.CORRIDOR_HALF_WIDTH_METERS,
            lookahead_m=config.CORRIDOR_LOOKAHEAD_METERS,
        )

        for civ_id, civ in store.get_active_civilians().items():
            if corridor is not None:
                in_zone, dist = is_in_corridor(corridor, lat, lng, civ.lat, civ.lng)
            else:
                in_zone, dist = is_within_radius(
                    lat, lng, civ.lat, civ.lng, config.ALERT_RADIUS_METERS
                )

            if in_zone:
                if store.should_send_alert(amb_id, civ_id):
                    publish_alert(client, civ_id, amb_id, "EV_NEARBY", dist)
                    mode = "corridor" if corridor is not None else "radius"
                    print(f"  --> ALERT sent to {civ_id} ({dist:.1f} m away, {mode})", flush=True)
            else:
                if store.clear_alert(amb_id, civ_id):
                    publish_alert(client, civ_id, amb_id, "EV_CLEAR", dist)
                    print(f"  --> CLEAR sent to {civ_id} ({dist:.1f} m away)", flush=True)


def main():
    print("Starting V2X server...", flush=True)
    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
    client.on_connect = on_connect
    client.on_message = on_message

    def shutdown(sig, frame):
        print("\nShutting down server...", flush=True)
        client.disconnect()
        sys.exit(0)

    signal.signal(signal.SIGINT, shutdown)
    signal.signal(signal.SIGTERM, shutdown)

    client.connect(config.MQTT_BROKER, config.MQTT_PORT, config.MQTT_KEEPALIVE)
    client.loop_forever()


if __name__ == "__main__":
    main()