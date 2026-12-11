# End-to-End Session Lifecycle & Implementation Setup

**Project:** Digital Early Warning System (V2X Emergency Response & Routing)  
**Repository:** `Digital-Early-Warning-System-`

This document outlines the complete step-by-step execution flow of an emergency session—from pre-trip standby to destination arrival—mapped directly to the software modules, MQTT topics, and implementation tasks.

---

## 1. MQTT Topic Architecture Reference

| Topic Pattern | Publisher | Subscriber | Payload Purpose |
| :--- | :--- | :--- | :--- |
| `civilians/{userId}/location` | Civilian App | Python (`TelemetryService`) | Periodic GPS pings (every 5–10s) |
| `vehicles/{vehicleId}/control` | Ambulance App | Python (`AStarRouter`, `TripLogger`) | `trip_start` and `trip_end` handshakes |
| `vehicles/{vehicleId}/location` | Ambulance App | Python (`TelemetryService`) | High-frequency GPS & speed (every 1–2s) |
| `vehicles/{vehicleId}/route` | Python (`AlertPublisher`) | Ambulance App | Active A* route polyline coordinates |
| `alerts/users/{userId}` | Python (`AlertPublisher`) | Civilian App | Targeted yield warnings & clear signals |

---

## 2. Phase 1: Pre-Trip Initialization & Standby

Before an emergency trip begins, both mobile clients establish authenticated, persistent connections.

1. **Authentication (Supabase Auth)**
   * Ambulance and civilian drivers log into the unified Flutter app.
   * Supabase validates credentials and returns a **JWT (JSON Web Token)** containing the user's role (`ambulance` or `civilian`).
2. **MQTT Broker Connection (EMQX)**
   * Clients call `MqttService.connect()` passing their JWT.
   * EMQX enforces **Access Control Lists (ACLs)**—granting emergency vehicles publish rights to `vehicles/+/location` and `vehicles/+/control`, while restricting civilians to their own location and alert topics.
3. **Civilian Background Standby**
   * The civilian client initializes `flutter_foreground_task` to prevent OS background throttling from killing the TCP socket.
   * Every **5–10 seconds**, the app reads GPS via `geolocator` and publishes `{userId, lat, lon}` to `civilians/{userId}/location`.
   * Python's `TelemetryService` ingests the ping, runs Redis `GEOADD` to store coordinates in RAM, and sets a **30-second TTL** (automatically expiring parked/offline "ghost" vehicles).
   * The civilian client subscribes to `alerts/users/{userId}` and remains dormant.

---

## 3. Phase 2: Trip Initiation (Starting the Session)

1. **Destination Selection**
   * The ambulance driver switches to **Ambulance Mode**, selects the destination hospital on `flutter_map`, and taps **Start Emergency Trip**.
2. **Session Handshake**
   * The ambulance client publishes a `trip_start` payload (`{vehicleId, startLat, startLon, destLat, destLon, timestamp}`) to `vehicles/{vehicleId}/control`.
   * The client subscribes to `vehicles/{vehicleId}/route`.
3. **Initial Route Calculation (`AStarRouter`)**
   * The Python backend loads the pre-cached local `.graphml` road network into `NetworkX`.
   * Start and destination coordinates are snapped to the nearest road edges via `osmnx.distance.nearest_edges()`.
   * Live traffic speeds are fetched (Mappls/TomTom API) and the custom **A* algorithm** executes:
     * **Edge Cost:** $g(n) = \left(\frac{\text{edge\_length}}{\text{effective\_speed}}\right) \times \text{sinuosity}^{0.5}$ (with a $1.5\times\text{–}2.0\times$ penalty on narrow `residential` roads).
     * **Heuristic:** $h(n) = \frac{\text{Haversine}(n, \text{goal})}{v_{\max}}$ (keeps units in seconds so $h(n)$ remains admissible).
4. **Route Dispatch & Display**
   * `AlertPublisher` publishes the computed polyline to `vehicles/{vehicleId}/route`.
   * The ambulance app renders the active route on `flutter_map`.

---

## 4. Phase 3: Active Real-Time Loop (En Route)

While the ambulance is moving, this pipeline executes continuously every **1–2 seconds**:

1. **Ambulance Telemetry Streaming**
   * The ambulance app publishes `{vehicleId, lat, lon, speed, heading}` to `vehicles/{vehicleId}/location`.
2. **Map-Matching (GPS Drift Correction)**
   * `TelemetryService` forwards the ping to `ZoneEngine`.
   * `ZoneEngine` snaps the raw GPS coordinate to the active road centerline using `osmnx.distance.nearest_edges()` to correct 20–30m urban GPS drift.
3. **Route-Based Spatial Buffering (`ZoneEngine`)**
   * The engine slices the upcoming **500 meters** of the active A* route ahead of the snapped ambulance position.
   * It extracts and stitches the curved `LineString` geometries of each OSM edge (avoiding straight-line shortcuts across hairpin bends).
   * `Shapely` executes `.buffer(15)` on the stitched `LineString`, generating a **15-meter wide, road-hugging 2D polygon**.
4. **Candidate Filtering & Intersection Check**
   * `ZoneEngine` runs Redis `GEOSEARCH` around the ambulance's active zone to retrieve nearby civilian coordinates in sub-milliseconds.
   * Each candidate coordinate is snapped and tested with `polygon.contains(civilian_point)` to strictly filter out vehicles on parallel streets, cross-streets, or behind the ambulance.
5. **Targeted Alert Dispatch (`AlertPublisher`)**
   * For every civilian confirmed inside the polygon, `AlertPublisher` publishes `{warning: "YIELD", distanceMeters, etaSeconds, approachDirection}` to `alerts/users/{userId}`.
6. **Civilian Yield Warning**
   * The civilian app receives the MQTT alert, wakes the UI/audio layer, and triggers `showYieldWarning()` (full-screen red overlay + audio prompt).
   * Once the ambulance passes and the civilian exits the polygon on the next cycle, the warning is cleared.
7. **Dynamic Rerouting Check (Background)**
   * If the ambulance deviates from the path or live traffic detects a sudden congestion spike, `AStarRouter` recalculates the route and pushes the updated polyline to `vehicles/{vehicleId}/route`.

---

## 5. Phase 4: Reaching the Destination & Trip Closure

1. **Arrival Detection**
   * Triggered automatically when the ambulance enters a **30-meter geofence** around the destination hospital, or manually when the driver taps **End Trip**.
2. **Session Teardown**
   * The ambulance app publishes `{vehicleId, tripId, endTime, finalLat, finalLon}` (`trip_end`) to `vehicles/{vehicleId}/control`.
   * High-frequency GPS streaming stops and the client unsubscribes from `vehicles/{vehicleId}/route`.
   * The Python backend halts spatial buffering for that `vehicleId` and clears any active civilian alerts.
3. **Asynchronous Trip Logging (`TripLogger`)**
   * Decoupled from the real-time MQTT loop, `TripLogger` compiles the session summary (timestamps, total distance, final GeoJSON route, alerts dispatched).
   * It executes `saveTrip()` and `closeTrip()` via the Supabase client to persist the record in the PostgreSQL `trip_logs` table.

---

## 6. Implementation Checklist

- [ ] **Phase 1 Setup:** Configure Supabase Auth (roles/JWT) and EMQX ACLs in Docker.
- [ ] **Phase 1 Setup:** Implement Redis `GEOADD` with 30s TTL in `TelemetryService`.
- [ ] **Phase 2 Setup:** Pre-cache local city `.graphml` via `OSMnx` and implement custom A* (`router.py`).
- [ ] **Phase 3 Setup:** Build `ZoneEngine` with `LineString` stitching, `.buffer(15)`, and `polygon.contains()`.
- [ ] **Phase 3 Setup:** Verify end-to-end loop using a Python GPS simulator script before connecting Flutter.
- [ ] **Phase 4 Setup:** Implement 30m arrival geofence and asynchronous Supabase `TripLogger`.