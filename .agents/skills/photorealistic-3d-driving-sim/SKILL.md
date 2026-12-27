---
name: photorealistic-3d-driving-sim
description: >-
  End-to-end blueprint and AI-assisted production pipeline for building
  photorealistic, real-world 3D driving and open-world vehicle simulators
  targeting Android mobile (60-120 FPS) and desktop in Godot 4.x (Vulkan
  Mobile + Jolt Physics). Use this skill whenever designing, upgrading,
  auditing, or generating assets, terrain, modular architecture, vehicles,
  Pacejka physics, automotive audio, shaders, or CI/CD Android APK builds
  for realistic 3D driving simulators (such as Yemen Drive or any real-map
  driving/open-world game).
---

# Photorealistic Real-World 3D Driving Simulator (AI + Godot 4.x Pipeline)

Use this runbook to achieve true **photorealistic, simulation-grade quality** on
Android mobile (`arm64-v8a`, 60–120 FPS) without falling into the common traps of
flat extruded boxes, primitive block cars, synthetic sine-wave audio, or GPU
stutter.

## Core Philosophy: What Separates AAA Realism from Indie Prototypes

1. **Zero Box-Primitive Hero Assets:** Never ship player vehicles, cockpits, or
   hero landmarks built from code-assembled `BoxMesh` primitives. Always use
   rigged, properly proportioned `.glb` meshes with real bevels, PBR clearcoat,
   ORM textures, and LOD chains.
2. **Real Depth on Architecture (No Flat Wallpaper Boxes):** Never paint windows
   and shopfronts onto flat quads alone. Pair OSM footprints with **Parallax
   Interior Mapping** shaders, **3D modular kitbash props** (cornices, awnings,
   balconies, rooftop tanks, AC units, cables) via `MultiMeshInstance3D`, and
   handcrafted/AI-assisted hero `.glb` landmarks.
3. **True Simulation Physics (Jolt + 4-Wheel ShapeCast/Raycast + Pacejka):**
   Model each vehicle as a single `RigidBody3D` supported by 4 independent
   spring-damper wheel casts, Pacejka Magic Formula slip curves, anti-roll bars,
   real Newtonian slope gravity, and impenetrable collision hulls (zero wall
   ghosting, zero vertical cliff elevator cheats).
4. **Multi-RPM Real Automotive Audio:** Replace raw oscillator hums with
   multi-RPM crossfading engine loops (idle/low/mid/high + off-throttle decel),
   slip-driven tire screech, surface-specific roll foley, suspension thuds, and
   master bus limiting.
5. **Strict Mobile Budgets & Visual QA Gates:** Never guess visual or
   performance quality. Enforce automated corridor clearance tests, VRAM/draw-call
   budgets, real in-engine headless screenshot capture, and human/agent visual
   inspection on every release.

---

## End-to-End Production Workflow

Follow these 7 stages in order. Consult the linked reference files only for the
stage you are actively executing (progressive disclosure):

### Stage 1 — Real-World GIS & Road Engineering
Read [real-world-gis-mapping.md](./references/real-world-gis-mapping.md).
- Ingest real **OpenStreetMap** road graphs + building footprints + **Copernicus
  GLO-30 / SRTM DEM** elevation + satellite color reference (strictly respecting
  ODbL / CC0 licenses; always display visible OSM attribution in-game).
- Build smooth road splines with grade clamping (`<= 14°` / 25% max on mountain
  passes), parabolic vertical curves, curve banking (superelevation), and exact
  terrain carving.
- Run the mandatory **3-Gate Automated Corridor Clearance Test** (`0` grade
  violations, `0` building-road overlaps, `0` terrain pokes).

### Stage 2 — AI-Assisted 3D Asset & PBR Pipeline
Read [ai-3d-asset-pipeline.md](./references/ai-3d-asset-pipeline.md).
- Source base PBR textures & 2K HDRIs from **Poly Haven / AmbientCG (CC0)**.
- Generate or source hero vehicles, cockpits, landmarks, vegetation, and street
  props through the **12-Stage AI-to-GLB Pipeline** (Brief → Concept → AI 3D
  Reconstruction via Tripo/Meshy/Hunyuan3D 2.0/TRELLIS 2 or verified CC0 →
  Watertight Cleanup → Retopology to Mobile Budget → UV Unwrap → PBR/ORM Bake →
  Part Rigging → 3-Tier LODs → `.glb` Export → Engine Import → Visual Sign-Off).
- Verify EVERY downloaded/generated file's magic bytes, triangle count, outward
  normals, scale (`1 unit = 1m`, `+Z` or `-Z` consistent forward axis), and
  license provenance in `assets/CREDITS.md`.

### Stage 3 — Photorealistic Mobile Rendering & Shaders (Godot 4.6+)
Read [godot-mobile-realism.md](./references/godot-mobile-realism.md).
- Target **Godot 4.6+ (Vulkan Mobile + Jolt Physics + Shader Baker)**.
- **Lighting & Atmosphere:** Precomputed 2K HDRI (`Sky.PROCESS_MODE_QUALITY` —
  NEVER `REALTIME`!), **AgX** or **ACES Filmic** tonemapping, height-based
  atmospheric aerial perspective fog, 1 shadow-casting `DirectionalLight3D`
  (`2-splits` or `4-splits` tuned to `120–160m`), and a localized
  `ReflectionProbe` on the hero vehicle for crisp paint/glass reflections.
- **Terrain:** 4-layer **Triplanar + Slope/Height/Road-Distance Splatmap
  GDShader** blending grass, rocky cliffs (`ny < 0.78`), dirt shoulders, and
  weathered asphalt seamlessly.
- **Architecture:** Outward CW winding + `CULL_BACK`, **Parallax Interior
  Mapping** shader on windows, and `MultiMeshInstance3D` modular kitbashing.
- **Dynamic Weather:** Wet asphalt roughness transition (`0.85 -> 0.16`), puddle
  reflections, rain particles, and cockpit windshield raindrop + wiper shader.

### Stage 4 — AAA Vehicle Physics, Cockpit & Ergonomic Controls
Read [vehicle-physics-and-audio.md](./references/vehicle-physics-and-audio.md).
- Implement **Jolt `RigidBody3D` + 4-wheel `ShapeCast3D`/multi-ray suspension**
  with Pacejka Magic Formula tires, friction circle, anti-roll bars, 6-speed +
  4L transfer case, and toggleable ABS/TCS/ESP assists.
- **Cockpit Framing Gate:** Driver eye height must guarantee **`> 80%` clear
  unobstructed road & horizon visibility** with steering wheel tucked cleanly in
  the bottom `16–20%` of viewport, live dashboard gauges, and touch free-look.
- **Mobile Touch Ergonomics Gate:** Separate Left/Right buttons by `>= 50px`
  with non-overlapping hitboxes (`<= 4px` padding), separate Gas/Brake by
  `>= 30px`, support `Buttons / Smooth Slider / Gyro Tilt`, progressive steering
  curves, Cruise Control, and toggleable haptics.
- **120Hz Smoothness:** Always enable `physics/common/physics_interpolation=true`
  and smooth camera follow so 60Hz physics has zero stutter on 120Hz phones.

### Stage 5 — Multi-RPM Automotive Audio & Living World
Read [vehicle-physics-and-audio.md](./references/vehicle-physics-and-audio.md).
- Route all buses through a master `AudioEffectLimiter` (zero phone speaker
  clipping).
- Use multi-RPM crossfading engine loops (idle/low/mid/high/decel) + slip-based
  tire screech + surface-aware gravel/asphalt roll + suspension impact thuds +
  3D spatial ambience (waterfalls, wind, birds, traffic doppler).
- Populate world with lane-following AI traffic (turn signals, headlights,
  player avoidance) and sidewalk pedestrians using pooled/instanced meshes.

### Stage 6 — Android Performance Budgets (Hard Limits)

| Metric | Target (Flagship Android 60–120 FPS) | Hard Ceiling |
|---|---|---|
| Draw Calls / Frame | `< 150` | `220` |
| Visible Triangles / Frame | `< 400k` | `600k` |
| Hero Player Vehicle | `15k – 28k tris` (LOD0) | `35k tris` |
| AI Traffic Vehicle | `3.5k – 6k tris` | `8k tris` |
| Texture Resolution | `1K` props/facades, `2K` hero/terrain | `2K` (ORM packed, ASTC/ETC2) |
| Static Memory (RAM) | `< 650 MB` | `1.1 GB` |
| Android APK Size (`arm64-v8a`) | `60 – 140 MB` | `200 MB` |
| Boot Time (Cold Start) | `< 4.0 s` | `6.0 s` |

### Stage 7 — CI/CD, Permanent Signing & Mandatory Visual QA Gate
1. **Static Validation:** Scan for GDScript typing pitfalls (`for x in [...]`,
   untyped `instantiate()`), verify all `res://assets/` paths exist, and run
   corridor clearance tests.
2. **Permanent Android Signing:** NEVER regenerate the release/debug keystore.
   Store base64 keystore in CI secrets and assert exact `SHA-256` fingerprint on
   every exported APK so updates install cleanly over previous builds.
3. **Zero Leaked Artifacts:** Assert `unzip -l app.apk` contains zero debug
   screenshots, raw Blender files, or unused datasets.
4. **Automated Real-Engine Screenshots + Visual Inspection:** Capture at least 6
   checkpoints (urban, junctions, mountain climbs, landmarks, and **driver
   cockpit**) via Godot + Xvfb in CI, download and **visually inspect every PNG**
   before publishing to the user. Fix any inside-out faces, floating props,
   blocked cockpit views, or UI overlaps BEFORE shipping.
