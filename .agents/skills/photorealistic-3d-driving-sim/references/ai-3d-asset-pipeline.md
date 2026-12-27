# AI-Assisted 3D Asset & PBR Pipeline (12-Stage Production Standard)

A raw AI 3D generator output is NEVER game-ready. Always run every hero asset
(vehicles, cockpits, landmarks, vegetation, street furniture) through this
deterministic 12-stage pipeline before importing into Godot.

## The 12-Stage Pipeline

| # | Stage | Deliverable | What Breaks If Skipped | Mobile Target |
|---|---|---|---|---|
| 1 | **Brief & Scale Spec** | Exact real-world dimensions (`m`), pivot (`bottom-center`), forward axis, triangle & texture budget | Wrong scale, floating pivots, repeated rework | `1 unit = 1m`, `+Z` or `-Z` consistent |
| 2 | **Concept / Reference** | Clean multi-view 2D reference (front, side, 3/4, rear) on neutral background | Asymmetric errors, melted details, wrong cultural proportions | 1–4 orthographic/3/4 refs |
| 3 | **3D Source / AI Gen** | Raw high-detail mesh from **Tripo P2**, **Hunyuan3D 2.0**, **TRELLIS 2**, **Meshy**, or verified **CC0** repo | Low-detail primitive boxes that kill realism | Best model per asset class (see below) |
| 4 | **Watertight Cleanup** | Manifold closed shell, zero holes, unified outward normals, zero internal junk faces | Inside-out black walls, broken normal bakes, porous colliders | 0 non-manifold edges, CW/CCW verified |
| 5 | **Part Separation** | Logical named sub-nodes (`Body`, `Wheel_FL..RR`, `SteeringWheel`, `Glass`, `Lights`) | Wheels cannot steer/spin/suspend independently | Rigid hierarchy with local wheel pivots |
| 6 | **Retopology / Decimation** | Clean edge flow at target triangle budget (`< 65,535` verts/mesh for 16-bit index safety) | GPU bottlenecks, ugly shading creases | Hero car `15k–28k`, prop `0.5k–3k` |
| 7 | **UV Unwrap** | Clean `0–1` UV islands with seam hiding & `4–8px` mipmap padding | Stretched signs, seam bleed on mipmaps | Consistent texel density (`256–512 px/m`) |
| 8 | **PBR + ORM Baking** | `Albedo` (sRGB), `Normal` (OpenGL `+Y`), `ORM` packed (`R=AO, G=Rough, B=Metal`) | Flat plastic look under HDRI lighting | `1K` props/facades, `2K` hero car |
| 9 | **Rigging (If Animated)** | Skeleton + weights (max 4 bone influences/vertex) for characters/drivers/wipers | Static mannequins | Pedestrians `<= 30` bones |
| 10 | **LOD Generation** | 3 LOD tiers sharing the same UVs & materials (`100% / 50% / 20%` tris) | Distant objects cost full foreground GPU budget | Auto-LOD in Godot + manual proxy HLOD |
| 11 | **GLB Export** | Single self-contained `.glb` (glTF 2.0 binary) with embedded PBR materials | Missing loose textures, broken material slots | `.glb` (never `.obj` for hero assets) |
| 12 | **Engine QA & Provenance** | Verified in Godot viewport + logged in `assets/CREDITS.md` (source + license) | Licensing risks, style drift | 100% CC0 / MIT / verified license |

## Best AI & Open-Source Tooling Matrix (2026)

| Asset Category | Recommended AI / Open Tools | Post-Processing (Headless Blender Python) |
|---|---|---|
| **Hard-Surface Props & Vehicles** (cars, signs, kiosks, petrol pumps, streetlights) | **Tripo (Smart Mesh / P2)**, **Meshy**, **Rodin**, or **CC0/Sketchfab CC0** base models | Boolean/manifold repair, wheel separation, sharp edge split, auto-normal recalc, LOD0–LOD2 |
| **Organic & Complex Open Shapes** (trees, foliage clusters, mountain boulders, lanterns, ornate arches) | **TRELLIS 2**, **Hunyuan3D 2.0/Studio**, **Poly Haven CC0** | Alpha-card foliage baking (never 100k-tri individual leaves on mobile!), decimate + normal bake |
| **Seamless PBR Surfaces** (asphalt, limestone, basalt, terraced soil, concrete curbs, weathered plaster) | **Poly Haven API (`api.polyhaven.com`)**, **AmbientCG (CC0)**, **InstaMAT / Material Maker** | Resize to `1024x1024` (or `2048` hero), pack `AO+Rough+Metal` into single ORM PNG/WebP |
| **Cultural Signage & Arabic Facades** | Python `Pillow` + **HarfBuzz (`raqm`)** RTL Arabic typography composited onto real PBR stone/metal bases | Bake matching albedo + normal + roughness atlases; snap UVs to integer tiles on wide walls only |
| **HDRI Skies & Lighting** | **Poly Haven 2K `.hdr`** (morning, golden hour, overcast, twilight) | Verify valid `#?RADIANCE` header; load with `Sky.PROCESS_MODE_QUALITY` |

## Mandatory Asset Verification Gate (Run After Every Download/Generation)
1. **Magic-Byte Check:** Confirm `.glb` starts with `glTF`, `.hdr` with `#?RADIANCE`, `.jpg` with `FF D8`, `.png` with `89 50 4E 47`, `.ogg` with `OggS`, `.mp3` with `ID3`/`FF FB`. Reject HTML error pages immediately.
2. **Normal & Winding Audit:** Confirm zero inverted normals (test under directional sun + `CULL_BACK` — never mask bad normals with `CULL_DISABLED` unless thin foliage!).
3. **Budget Check:** Audit total `assets/` folder size so final `arm64-v8a` APK remains lean (`< 150 MB`).
