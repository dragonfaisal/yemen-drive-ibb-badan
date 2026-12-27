# Real-World GIS-to-3D Corridor Pipeline (OSM + DEM + Satellite)

When recreating real-world roads and cities (e.g., Yemen highland passes,
urban boulevards, mountain switchbacks), random procedural worlds instantly
break player recognition. Follow this deterministic geospatial pipeline:

## 1. Authoritative Open Data Sources (Offline-Safe & Legal)
- **Road Graph, Lane Count, One-Way, Bridges & Building Footprints:**
  - **OpenStreetMap (Overpass API)** — ODbL license (MUST display visible in-game credit: *"Map & Building Data © OpenStreetMap contributors (ODbL)"*).
  - Query exact named highways, roundabouts, intersections, POIs (hospitals, hotels, mosques, petrol stations, markets), and building polygons along a corridor buffer (`300–600m` from road centerline).
- **Real Terrain Elevation (DEM):**
  - **Copernicus GLO-30 DEM (30m)** or **NASA SRTM 1-Arc-Second (30m)** (free/open license).
  - Pre-bake offline into compact heightgrids or spline-aligned corridor JSON — NEVER rely on runtime tile servers for an offline Android APK!
- **Visual & Color Reference:**
  - Use satellite imagery (Sentinel-2 / Esri World Imagery) + real street photos ONLY as design/color/landmark references to match soil tones, vegetation density, road markings, and building architecture authentically.

## 2. Road Spline & Terrain Carving Engineering
1. **Smooth Spline Resampling:** Resample OSM polyline at uniform `4m` intervals using Catmull-Rom interpolation.
2. **Vertical Grade Smoothing & Clamping:**
   - DEM data has 30m quantization stairs! Apply multi-pass Gaussian/Savitzky-Golay smoothing along the road centerline AND strictly clamp longitudinal road grade to real drivable limits (`<= 14°` / `25%` max even on extreme mountain switchbacks).
3. **Dual-Carriageway & Junction Geometry:**
   - Preserve real road cross-sections: urban divided boulevards (`asphalt + black-white curb + central median island + sidewalks + streetlights`), 4-way intersections (e.g., Al-Majd junction with overhead directional gantries), and mountain two-lane passes (with outer stone safety parapet walls & reflector posts).
4. **Seamless Terrain Carving:**
   - Within `road_half_width + shoulder_margin`, blend terrain height smoothly (`smoothstep`) to the road elevation with a tiny downward bias (`-0.06m` under the ribbon) so terrain **NEVER pokes through asphalt**!
   - Outside the corridor, restore full real DEM mountains and valleys smoothly.

## 3. Clean OSM Building Polygon Pre-Processing (Zero Distorted/Black Buildings)
Raw OSM building polygons contain micro-jogs (`< 1m`), collinear vertices,
self-intersections, and hillside base height mismatches. Always sanitize them
at build time in Python:
1. Enforce consistent polygon winding (`signed_area > 0` in XZ) and verify **outward CW triangle winding** in Godot with `CULL_BACK`!
2. Remove micro-edges (`< 1.25m`), collinear points (`cos > 0.992`), self-intersecting polygons, and tiny artifacts (`< 16 m²`).
3. Compute each building's terrain heights: `minY`, `maxY`, and **centroid height `cY`**. Cap downhill plinth height relative to `cY` (`f_top = max(cY + 0.35, maxY - 1.2)`, `f_bot = max(minY - 1.4, f_top - 4.8)`) to eliminate ugly 15m dark cliff obelisks on steep mountains!
4. Snap shopfront/commercial facade UVs to integer horizontal tiles ONLY on wide walls (`>= 5.4m`); use clean local stone on narrow side edges so signs are never squashed or sliced in half.
5. Enforce safe lateral clearance from road + sidewalk outer edges (`0` building-road overlaps!).

## 4. Mandatory 3-Gate Automated Corridor Clearance Test
Run a Python validation script in CI on EVERY commit before building the APK:
- **Gate 1 (Grade Check):** `0` segments exceeding max drivable grade or abrupt vertical step (`> 0.65m` per 4m).
- **Gate 2 (Building Overlap Check):** `0` building polygon vertices intruding into the road + sidewalk corridor.
- **Gate 3 (Terrain Poke Check):** `0` terrain mesh vertices rising above the road ribbon surface.
- Fail the CI build immediately if any gate reports `> 0` violations!
