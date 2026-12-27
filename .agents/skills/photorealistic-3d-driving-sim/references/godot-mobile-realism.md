# Photorealistic Mobile Rendering & Optimization (Godot 4.6+ Vulkan Mobile)

Achieving photorealism at **60–120 FPS on Android GPUs** (Adreno 730 / Mali-G710)
requires combining modern PBR shaders with ruthless draw-call and overdraw discipline.

## 1. Engine & Renderer Baseline (Godot 4.6+)
- **Rendering Method:** `mobile` (Vulkan Mobile backend) with **Shader Baker** enabled to eliminate runtime shader-compilation hitches on Android.
- **Physics Engine:** **Jolt Physics** (`physics/3d/physics_engine="Jolt Physics"` — default in Godot 4.6) for faster broadphase raycasts, rock-solid CCD, and stable RigidBody3D vehicles.
- **120Hz Display Smoothness:**
  - Enable `physics/common/physics_interpolation=true` in `project.godot`.
  - Keep physics tick at `60 Hz` (or `30–60 Hz` tuned via Monitors) and let interpolation smooth every visual frame to 90/120Hz.
- **VRAM Compression:** Ensure Android texture import uses `VRAM Compressed` (`ASTC` / `ETC2`) and ORM packing (`R=AO, G=Roughness, B=Metallic`).

## 2. Lighting, Tonemapping & Atmospheric Depth (Biggest Realism Multiplier)
- **HDRI Sky:** Load a real 2K equirectangular `.hdr` into `PanoramaSkyMaterial`, and **ALWAYS set `sky.process_mode = Sky.PROCESS_MODE_QUALITY`** (computed once).
  - *Critical Anti-Pattern:* NEVER use `Sky.PROCESS_MODE_REALTIME` with a 2K HDRI on mobile — it re-convolves the radiance cubemap every frame and destroys FPS.
- **Tonemapping:** Use **`TONE_MAPPER_AGX`** (Godot 4.3+) or **`TONE_MAPPER_ACES`** with calibrated exposure (`0.95–1.10`) so bright sunlight on stone/car paint rolls off naturally without clipped plastic highlights.
- **Directional Sun Shadows:**
  - Single shadow-casting `DirectionalLight3D`.
  - Use `SHADOW_PARALLEL_2_SPLITS` (tight `110–140m` max distance) on mobile, `directional_shadow/size=1024` or `2048`, soft filter quality `1–2`.
  - Disable shadow casting (`CAST_SHADOW_OFF`) on distant tiny clutter, grass cards, and distant LODs.
- **Aerial Perspective (Height-Based Atmospheric Fog):**
  - Combine Godot's `fog_enabled` + `fog_aerial_perspective` (`0.45–0.75`) + `fog_height` / `fog_height_density` so distant mountain ridges wash softly into atmospheric blue-gold haze. (Note: `volumetric_fog` is Forward+ only — use depth/height fog on Mobile!).
- **Vehicle Reflections:** Attach a low-cost `ReflectionProbe` (low update mode `UPDATE_ONCE` per zone or periodic low-res update) or rely on the high-quality HDRI environment + `clearcoat = 0.95` on the player vehicle so metallic paint and tinted glass gleam realistically.

## 3. Photorealistic Shaders That Cost Almost Nothing on Mobile

### A. 4-Layer Triplanar Terrain Splatmap Shader
Replace stretched UV terrain with a single-pass `spatial` GDShader:
- Blend **Valley Grass / Terraced Soil**, **Exposed Mountain Cliff Rock** (driven by `1.0 - world_normal.y` for slopes `> 28°`), **High-Altitude Dry Scrub/Stone** (driven by `world_pos.y`), and **Roadside Dust/Gravel** (driven by distance-to-road vertex color channel).
- Use distance-scaled UV tiling (blend near detail scale + far macro scale) to eliminate visible texture repetition on massive mountains!

### B. Parallax Interior Mapping for Building Windows
- On building facade windows, use a cheap **single-step interior parallax shader** (or recessed dark interior cubemap/depth offset with subtle warm emissive masks at night).
- Result: Every building appears to have deep 3D rooms behind reflective glass with **zero extra polygons**.

### C. Modular Architectural Kitbashing (Ending the "Box City" Look)
Pair simplified OSM extruded shells (`CULL_BACK`, verified outward CW winding) with `MultiMeshInstance3D` instanced 3D details placed along wall edges and roofs:
- Protruding stone belt-courses & rooftop parapets.
- 3D recessed window frames / cultural arches (e.g., Yemeni Qamariyat frames) on near-road buildings (`visibility_range_end = 90m`).
- Shopfront corrugated roll-up shutters, fabric awnings, AC outdoor units, rooftop water tanks, satellite dishes, and street-level sidewalk clutter.

### D. Wet Road & Weather Shader
- Drive global shader uniform `u_wetness (0.0..1.0)`:
  - Darken asphalt albedo by `35%`, lower roughness from `0.85` down to `0.15` in noise-masked puddles, boost specular reflection of sky/headlights.
  - In cockpit mode, apply a lightweight scrolling raindrop normal overlay on the windshield wiped clean by animated wiper arcs.

## 4. Draw-Call, Culling & Profiling Checklist
1. **Instancing First:** ALL trees, bushes, boulders, street lamps, guard posts, traffic cars, rooftop props, and crowd elements MUST use `MultiMeshInstance3D` (1 draw call per mesh type).
2. **Spatial Chunk Streaming:** Partition large cities/corridors into `250–400m` spatial chunks toggled cleanly around the player, with distance HLOD proxies beyond `450m`.
3. **Occlusion Culling:** Enable `OcclusionCulling` with simplified coarse box `OccluderInstance3D` shells in dense urban corridors (measure via Monitors — disable in open mountain passes if CPU cost exceeds GPU savings).
4. **Anti-Aliasing:** Prefer `MSAA 2x` on Vulkan Mobile (sharp, zero motion ghosting) or `TAA` if testing on high-res displays; avoid `4x/8x MSAA` on high-DPI phones.
5. **Typed GDScript Always:** Type every variable, array (`Array[Vector3]`), argument, and return value; cache node references; never allocate arrays or call `get_node()` inside `_process()`/`_physics_process()`.
