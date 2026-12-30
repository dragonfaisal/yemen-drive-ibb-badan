---
name: yemen-drive-real-sim-architecture
description: Permanent engineering skill for Yemen Drive and real-world Android 3D driving simulators in Godot 4.6+ (Vulkan Mobile + Jolt Physics). Enforces data-first GIS pipelines (OSM + grade-bounded DEM + Esri Z17/Z18 satellite verification + explicit UNCONFIRMED audit), 250m velocity-predictive cellular streaming with zero-leak Jolt physics unloading, 3-tier LOD/HLOD, strict mobile GPU/VRAM budgets (ASTC/ETC2, <200 draw calls, <450k tris), and measured before/after QA gates.
---

# Yemen Drive — Real-Data & Zero-Stutter Mobile Simulator Architecture

Follow this strict engineering contract on every milestone. **Never invent unverified real-world geography and never claim performance without measured metrics.**

## 1. Data-First Pipeline (ZERO Guessing)
1. **OpenStreetMap / Overpass:** Road centerlines, dual-carriageway widths, building footprint polygons, named POIs, `landuse`/`natural`.
2. **DEM Elevation & Bounded Smoothing:** Real DEM (`Mapzen Terrarium Z13` / `Copernicus GLO-30`) with grade-bounded smoothing and mandatory **Before vs After** measurements (`tools/audit_real_data_pipeline.py`).
3. **Satellite Visual Verification:** Real Esri World Imagery Z17/Z18 overlay with extracted roads/buildings/checkpoints + satellite-derived real vegetation mask.
4. **Explicit «غير مؤكد» Registry:** Every missing real-world detail is flagged `غير مؤكد` and confirmed with Faisal before hardcoding.
5. **Short Proof Corridor Gate:** Prove everything on `مثلث المواصلات ← تقاطع المجد الرباعي ← بداية طلعة بعدان (1.66 كم)` before expanding.

## 2. Six-Pillar Zero-Stutter Mobile Architecture
1. **250m Velocity-Predictive Cellular Streaming + Zero-Leak Jolt Unloading (`ACTIVE_NEAR <= 260m`, `HLOD_MID 260–760m`, `UNLOADED_FAR > 760m`, `physics_leak_delta == 0`).**
2. **3-Tier LOD/HLOD** (`visibility_range_begin/end` with `15m` fade margin + 1-draw-call merged cell HLOD proxy).
3. **Runtime-Verified Jolt Physics 3D** (`physics_engine`, `PhysicsServer3D.get_class()`, `grounded=4/4`, `max_building_penetration_m=0.000`).
4. **Mobile GPU/VRAM Discipline** (`import_etc2_astc=true`, `gltfpack` decimation, `<200` draw calls, `<130 MB` static RAM, `<100 MB` arm64 APK).
5. **Realism Inside Budget** (`SHADOW_PARALLEL_2_SPLITS`, `Sky.PROCESS_MODE_QUALITY`, `ReflectionProbe.UPDATE_ONCE`, AgX, real 4-layer `.ogg` engine audio).
6. **Measured Frame Pacing** (120Hz physics interpolation, startup shader pre-warm, live on-device `FPS / Avg ms / P95 ms / Draw Calls / Active Cells / Jolt Colliders / RAM` HUD monitor).
