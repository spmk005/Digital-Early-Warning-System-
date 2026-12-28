import time
from dataclasses import dataclass


@dataclass
class VehicleState:
    lat: float
    lng: float
    last_seen: float  # monotonic timestamp in seconds


class VehicleStore:
    """In-memory store for active vehicles and alert states.
    Later, swap the internal dicts for Redis without changing main.py.
    """

    def __init__(self, stale_timeout_s: float = 15.0, alert_cooldown_s: float = 5.0):
        self.stale_timeout_s = stale_timeout_s
        self.alert_cooldown_s = alert_cooldown_s

        self._civilians: dict[str, VehicleState] = {}
        self._ambulances: dict[str, VehicleState] = {}

        # Maps (amb_id, civ_id) -> monotonic timestamp of last EV_NEARBY alert sent
        self._active_alerts: dict[tuple[str, str], float] = {}

    def update_civilian(self, civ_id: str, lat: float, lng: float) -> None:
        self._civilians[civ_id] = VehicleState(
            lat=lat, lng=lng, last_seen=time.monotonic()
        )

    def update_ambulance(self, amb_id: str, lat: float, lng: float) -> None:
        self._ambulances[amb_id] = VehicleState(
            lat=lat, lng=lng, last_seen=time.monotonic()
        )

    def prune_stale(self) -> list[tuple[str, str]]:
        """Remove stale vehicles and return any (amb_id, civ_id) alert pairs
        that should be sent an EV_CLEAR message because a vehicle went offline.
        """
        now = time.monotonic()

        stale_civs = [
            cid for cid, st in self._civilians.items()
            if now - st.last_seen > self.stale_timeout_s
        ]
        for cid in stale_civs:
            del self._civilians[cid]

        stale_ambs = [
            aid for aid, st in self._ambulances.items()
            if now - st.last_seen > self.stale_timeout_s
        ]
        for aid in stale_ambs:
            del self._ambulances[aid]

        stale_civ_set = set(stale_civs)
        stale_amb_set = set(stale_ambs)

        cleared_pairs: list[tuple[str, str]] = []
        for pair in list(self._active_alerts.keys()):
            aid, cid = pair
            if aid in stale_amb_set or cid in stale_civ_set:
                del self._active_alerts[pair]
                cleared_pairs.append(pair)

        return cleared_pairs

    def get_active_civilians(self) -> dict[str, VehicleState]:
        return dict(self._civilians)

    def should_send_alert(self, amb_id: str, civ_id: str) -> bool:
        """Return True if this is a new entry into the zone or cooldown has elapsed."""
        now = time.monotonic()
        pair = (amb_id, civ_id)
        last_sent = self._active_alerts.get(pair)

        if last_sent is None or (now - last_sent) >= self.alert_cooldown_s:
            self._active_alerts[pair] = now
            return True
        return False

    def clear_alert(self, amb_id: str, civ_id: str) -> bool:
        """Remove an active alert pair. Returns True if an alert was actually active
        (meaning the server should publish an EV_CLEAR message).
        """
        pair = (amb_id, civ_id)
        if pair in self._active_alerts:
            del self._active_alerts[pair]
            return True
        return False