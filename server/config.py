import os

# MQTT Broker Settings
MQTT_BROKER = os.getenv("MQTT_BROKER", "broker.emqx.io")
MQTT_PORT = int(os.getenv("MQTT_PORT", "1883"))
MQTT_KEEPALIVE = int(os.getenv("MQTT_KEEPALIVE", "60"))

# MQTT Topic Namespaces
TOPIC_PREFIX = os.getenv("TOPIC_PREFIX", "v2x/demo")
TOPIC_CIVILIANS_SUB = f"{TOPIC_PREFIX}/civilians/+"
TOPIC_AMBULANCES_SUB = f"{TOPIC_PREFIX}/ambulances/+"
TOPIC_ALERT_TEMPLATE = f"{TOPIC_PREFIX}/alerts/{{civ_id}}"

# Geofencing & Lifecycle Thresholds
ALERT_RADIUS_METERS = float(os.getenv("ALERT_RADIUS_METERS", "100.0"))
STALE_TIMEOUT_SECONDS = float(os.getenv("STALE_TIMEOUT_SECONDS", "15.0"))
ALERT_COOLDOWN_SECONDS = float(os.getenv("ALERT_COOLDOWN_SECONDS", "5.0"))

# Dynamic Route Corridor Settings (Shapely)
CORRIDOR_HALF_WIDTH_METERS = float(os.getenv("CORRIDOR_HALF_WIDTH_METERS", "12.0"))
CORRIDOR_LOOKAHEAD_METERS = float(os.getenv("CORRIDOR_LOOKAHEAD_METERS", "200.0"))