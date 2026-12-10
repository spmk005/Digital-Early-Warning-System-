# Project Technical Decisions & Notes
**Project:** Intelligent Emergency Response & Routing System

## 1. Routing on Winding Indian Roads (A* Cost Function)
- **Decision:** Optimize A* for travel time + curvature (sinuosity) instead of raw distance.
- **Why:** Raw distance diverts ambulances onto narrow, twisting local shortcuts instead of faster National Highways.
- **Implementation Note:**
  - `g(n) = (edge_length / effective_speed) * (sinuosity ^ 0.5)`
  - `h(n) = Haversine(n, goal) / v_max` (keeps units in seconds so A* stays optimal).
  - Add a 1.5x–2.0x penalty on OSM `residential` / `unclassified` tags.

## 2. Road-Hugging Spatial Buffer (Avoid Cutting Across Hairpins)
- **Decision:** Build the 15m Shapely buffer using OSM edge `LineString` geometries, not straight lines between node IDs.
- **Why:** Connecting intersection nodes with straight lines cuts across hairpin bends and misses vehicles on the curve.
- **Implementation Note:** Stitch each edge's `geometry` attribute from OSMnx for the next 500m, then run `.buffer(15)`.

## 3. Urban GPS Drift Correction
- **Decision:** Snap raw GPS pings to the road network before running buffer checks.
- **Why:** Smartphone GPS drifts 20–30m near tall buildings, causing missed alerts inside a 15m corridor.
- **Implementation Note:** Use `osmnx.distance.nearest_edges()` before checking `polygon.contains()`.

## 4. Bidirectional MQTT Roles (EMQX)
- **Decision:** Both Ambulance and Civilian apps act as Publishers AND Subscribers.
- **Why:** Decouples heavy Python routing from mobile devices and avoids WebSocket battery/latency issues.
- **Implementation Note:**
  - Ambulance: Publishes GPS (1–2s) -> Subscribes to `vehicles/{id}/route`.
  - Civilian: Publishes GPS (5–10s) -> Subscribes to `alerts/users/{id}` (via `flutter_foreground_task`).

## 5. Redis vs. Supabase Separation
- **Decision:** Redis handles live coordinates; Supabase handles Auth and post-trip logs only.
- **Why:** Writing live GPS pings to PostgreSQL disk creates I/O bottlenecks.
- **Implementation Note:** Set a 30-second TTL on Redis civilian entries (`GEOADD` + expiry) to auto-clear parked/offline "ghost" cars.

## 6. Map Pre-Loading & Unified Flutter App
- **Decision:** Cache the test city's OSM graph locally as a `.graphml` file, and build one Flutter app with a role toggle (Ambulance / Civilian).
- **Why:** Avoids re-downloading OSM data on every backend restart and cuts Flutter codebase maintenance in half.
