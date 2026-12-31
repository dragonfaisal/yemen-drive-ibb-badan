#!/usr/bin/env python3
"""
Yemen Drive — Phase 0 Deterministic Corridor Extraction & Quantitative Data Audit
Engine-independent pipeline step (zero game-engine dependencies).

Sources (100% licensed, zero Google Maps/Earth, zero non-commercial FABDEM):
  1. OpenStreetMap via OSRM & Overpass API (ODbL)
  2. Copernicus DEM GLO-30 30m DSM via AWS Open Data (Copernicus License — commercial permitted w/ attribution)
  3. Overture Maps / GlobalBuildingAtlas LoD1 (ODbL / CDLA-Permissive-2.0) where available
  4. Faisal Layer-A Ground Truth (data/raw/faisal_ground_truth_layer_a.json)

Outputs:
  - data/raw/osrm_ibb_dalal_route.json
  - data/raw/osm_ibb_dalal_corridor.json
  - data/audit/corridor_audit_phase0.json
  - data/audit/licenses_manifest.json
"""

import json
import math
import urllib.parse
import urllib.request
from pathlib import Path
import numpy as np
import tifffile

SEED = 20261231
ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = ROOT / "data" / "raw"
AUDIT_DIR = ROOT / "data" / "audit"
DEM_CACHE = Path(
    "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/86805c7f-7260-4425-860f-0e2f576a00ce/scratch/dem_cache"
)
SCRATCH_DIR = DEM_CACHE.parent

ORIGIN_LAT = 13.950788
ORIGIN_LON = 44.176117
M_LAT = 110640.0
M_LON = 111320.0 * math.cos(math.radians(ORIGIN_LAT))

# Confirmed route stops (Hayssan center used only as corridor routing proximity for UNCONFIRMED Al-Dawj!)
STOPS = [
    {"seq": 1, "id": "al_muwassalat", "name_ar": "مثلث المواصلات — إب", "lat": 13.950788, "lon": 44.176117, "layer": "A"},
    {"seq": 2, "id": "al_majd", "name_ar": "مفترق المجد الرباعي", "lat": 13.952480, "lon": 44.184240, "layer": "A"},
    {"seq": 3, "id": "talat_badan", "name_ar": "طلعة بعدان (فندق تاج إب)", "lat": 13.963600, "lon": 44.189500, "layer": "A"},
    {"seq": 4, "id": "al_maydan", "name_ar": "سوق الميدان (شرق رأس النقيل)", "lat": 13.980900, "lon": 44.205500, "layer": "A"},
    {"seq": 5, "id": "tabi", "name_ar": "طبيع (مركز مديرية بعدان)", "lat": 13.980560, "lon": 44.254720, "layer": "A"},
    {"seq": 6, "id": "najd_al_aqma", "name_ar": "سوق نجد العقماء", "lat": 14.019280, "lon": 44.271060, "layer": "A"},
    {"seq": 7, "id": "al_dawj_approx", "name_ar": "الضوج — عزلة حيسان (غير مؤكد GPS)", "lat": 14.010360, "lon": 44.296260, "layer": "UNCONFIRMED"},
    {"seq": 8, "id": "shawt_al_faras", "name_ar": "شوط الفرس (الملعب والسوق)", "lat": 13.994010, "lon": 44.322050, "layer": "A"},
    {"seq": 9, "id": "dalal", "name_ar": "دلال (مجمع دلال وجبل قناصع)", "lat": 13.987970, "lon": 44.336420, "layer": "A"},
]


def latlon_to_local_m(lat: float, lon: float) -> tuple[float, float]:
    """Convert WGS84 (lat, lon) to float64 local meters (x=East, z=-North) anchored at Al-Muwassalat."""
    x = (lon - ORIGIN_LON) * M_LON
    z = -(lat - ORIGIN_LAT) * M_LAT
    return x, z


def haversine_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2.0 * r * math.asin(math.sqrt(a))


def fetch_url(url: str, data: bytes | None = None, timeout: int = 60) -> bytes:
    req = urllib.request.Request(
        url,
        data=data,
        headers={"User-Agent": "YemenDrive-Phase0-Pipeline/1.0 (ODbL+Copernicus Audit)"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def ensure_copernicus_dem() -> dict[str, np.ndarray]:
    """Download & cache real Copernicus DEM GLO-30 COG tiles (N13E044 & N14E044) — commercial-safe DSM."""
    DEM_CACHE.mkdir(parents=True, exist_ok=True)
    tiles = {
        "N13_E044": "https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_N13_00_E044_00_DEM/Copernicus_DSM_COG_10_N13_00_E044_00_DEM.tif",
        "N14_E044": "https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_N14_00_E044_00_DEM/Copernicus_DSM_COG_10_N14_00_E044_00_DEM.tif",
    }
    loaded = {}
    for key, url in tiles.items():
        local_path = DEM_CACHE / f"copernicus_glo30_{key}.tif"
        if not local_path.exists() or local_path.stat().st_size < 1_000_000:
            print(f"[DEM] Downloading Copernicus GLO-30 {key}...")
            raw = fetch_url(url, timeout=90)
            local_path.write_bytes(raw)
        arr = tifffile.imread(str(local_path))
        loaded[key] = arr
        print(f"[DEM] Loaded {key}: shape={arr.shape}, dtype={arr.dtype}, min={float(np.nanmin(arr)):.1f}m, max={float(np.nanmax(arr)):.1f}m")
    return loaded


def sample_copernicus_m(dems: dict[str, np.ndarray], lat: float, lon: float) -> float:
    """Bilinear sample of Copernicus DEM GLO-30 (1-degree 3600x3600 tile covering [N, N+1] x [E, E+1])."""
    lat_i = int(math.floor(lat))
    key = f"N{lat_i:02d}_E044"
    arr = dems[key]
    h, w = arr.shape
    # North-up GeoTIFF: row 0 = lat_i + 1.0, row h-1 = lat_i
    fy = (lat_i + 1.0 - lat) * (h - 1)
    fx = (lon - 44.0) * (w - 1)
    x0 = max(0, min(w - 2, int(math.floor(fx))))
    y0 = max(0, min(h - 2, int(math.floor(fy))))
    tx = max(0.0, min(1.0, fx - x0))
    ty = max(0.0, min(1.0, fy - y0))
    v00 = float(arr[y0, x0])
    v10 = float(arr[y0, x0 + 1])
    v01 = float(arr[y0 + 1, x0])
    v11 = float(arr[y0 + 1, x0 + 1])
    return (v00 * (1 - tx) + v10 * tx) * (1 - ty) + (v01 * (1 - tx) + v11 * tx) * ty


def fetch_osrm_route() -> dict:
    out_path = RAW_DIR / "osrm_ibb_dalal_route.json"
    if out_path.exists() and out_path.stat().st_size > 2000:
        print(f"[OSRM] Using cached route: {out_path}")
        return json.loads(out_path.read_text(encoding="utf-8"))
    coords = ";".join(f"{s['lon']:.6f},{s['lat']:.6f}" for s in STOPS)
    url = f"https://router.project-osrm.org/route/v1/driving/{coords}?overview=full&geometries=geojson&steps=true"
    print("[OSRM] Querying connected driving route Al-Muwassalat -> Dalaal...")
    raw = fetch_url(url, timeout=60)
    data = json.loads(raw.decode("utf-8"))
    if data.get("code") != "Ok":
        raise RuntimeError(f"OSRM route failed: {data}")
    out_path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    return data


def fetch_overpass_corridor() -> dict:
    out_path = RAW_DIR / "osm_ibb_dalal_corridor.json"
    if out_path.exists() and out_path.stat().st_size > 50000:
        print(f"[OSM] Using cached Overpass corridor extract: {out_path}")
        return json.loads(out_path.read_text(encoding="utf-8"))
    # Bounding box covering Al-Muwassalat (13.945, 44.170) to Dalaal & Najd Al-Aqma' (14.028, 44.345)
    bbox = "13.944,44.170,14.028,44.346"
    query = f"""[out:json][timeout:60];
(
  way["highway"]({bbox});
  way["building"]({bbox});
  node["name"]["amenity"]({bbox});
  node["name"]["shop"]({bbox});
  node["name"]["tourism"]({bbox});
  node["name"]["place"]({bbox});
  way["name"]["amenity"]({bbox});
  way["name"]["tourism"]({bbox});
);
out tags center;
"""
    payload = urllib.parse.urlencode({"data": query}).encode("utf-8")
    endpoints = [
        "https://overpass.kumi.systems/api/interpreter",
        "https://overpass.private.coffee/api/interpreter",
    ]
    last_err = None
    for ep in endpoints:
        try:
            print(f"[OSM] Querying Overpass corridor via {ep} ...")
            raw = fetch_url(ep, data=payload, timeout=90)
            data = json.loads(raw.decode("utf-8"))
            if len(data.get("elements", [])) > 100:
                out_path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
                print(f"[OSM] Saved {len(data['elements'])} elements -> {out_path.name} ({out_path.stat().st_size/1024:.1f} KB)")
                return data
        except Exception as exc:
            print(f"[OSM] Mirror failed ({ep}): {exc}")
            last_err = exc
    raise RuntimeError(f"All Overpass mirrors failed: {last_err}")


def smooth_grade_capped(dists: list[float], ys: list[float], max_grade: float = 0.14) -> list[float]:
    """Deterministic multi-pass grade-capped smoothing removing 30m DEM noise bumps while preserving true mountain altitude."""
    out = list(ys)
    n = len(out)
    # Gentle moving average first (window +/- 2)
    tmp = list(out)
    for i in range(1, n - 1):
        lo = max(0, i - 2)
        hi = min(n - 1, i + 2)
        tmp[i] = sum(out[lo : hi + 1]) / float(hi - lo + 1)
    out = tmp
    for _ in range(120):
        changed = False
        for i in range(n - 1):
            ds = max(1.0, dists[i + 1] - dists[i])
            max_dy = ds * max_grade
            dy = out[i + 1] - out[i]
            if abs(dy) > max_dy:
                excess = abs(dy) - max_dy
                sgn = 1.0 if dy > 0 else -1.0
                if i > 0:
                    out[i] += sgn * excess * 0.5
                if i + 1 < n - 1:
                    out[i + 1] -= sgn * excess * 0.5
                changed = True
        if not changed:
            break
    return out


def resample_polyline_ll(coords_lonlat: list[list[float]], step_m: float = 10.0) -> list[tuple[float, float, float]]:
    """Resample (lon, lat) polyline at uniform ~step_m intervals returning [(lat, lon, cum_dist_m), ...]."""
    pts = [(c[1], c[0]) for c in coords_lonlat]
    out = [(pts[0][0], pts[0][1], 0.0)]
    cum = 0.0
    carry = 0.0
    for i in range(len(pts) - 1):
        lat0, lon0 = pts[i]
        lat1, lon1 = pts[i + 1]
        seg = haversine_m(lat0, lon0, lat1, lon1)
        if seg < 0.1:
            continue
        pos = step_m - carry
        while pos <= seg:
            t = pos / seg
            la = lat0 + (lat1 - lat0) * t
            lo = lon0 + (lon1 - lon0) * t
            cum += step_m
            out.append((la, lo, cum))
            pos += step_m
        carry = seg - (pos - step_m)
    # Append exact endpoint
    last_seg = haversine_m(out[-1][0], out[-1][1], pts[-1][0], pts[-1][1])
    if last_seg > 0.5:
        out.append((pts[-1][0], pts[-1][1], cum + last_seg))
    return out


def main():
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    AUDIT_DIR.mkdir(parents=True, exist_ok=True)

    dems = ensure_copernicus_dem()
    osrm = fetch_osrm_route()
    osm = fetch_overpass_corridor()

    route0 = osrm["routes"][0]
    coords_ll = route0["geometry"]["coordinates"]  # [[lon, lat], ...]
    legs = route0["legs"]

    # 1. Resample route at 10m intervals & sample Copernicus DEM GLO-30
    resampled = resample_polyline_ll(coords_ll, step_m=10.0)
    dists = [p[2] for p in resampled]
    raw_elevs = [sample_copernicus_m(dems, p[0], p[1]) for p in resampled]
    smooth_elevs = smooth_grade_capped(dists, raw_elevs, max_grade=0.14)

    raw_grades = []
    smooth_grades = []
    total_climb = 0.0
    total_descent = 0.0
    for i in range(len(resampled) - 1):
        ds = max(1.0, dists[i + 1] - dists[i])
        raw_grades.append(abs(raw_elevs[i + 1] - raw_elevs[i]) / ds * 100.0)
        dy_s = smooth_elevs[i + 1] - smooth_elevs[i]
        smooth_grades.append(abs(dy_s) / ds * 100.0)
        if dy_s > 0:
            total_climb += dy_s
        else:
            total_descent += -dy_s

    # 2. Parse OSM elements: highway ways (surface tags), building footprints, named POIs
    nodes_ll = {}
    highways = []
    osm_buildings = []
    osm_pois = []
    for el in osm.get("elements", []):
        et = el.get("type")
        if et == "node":
            nodes_ll[el["id"]] = (el["lat"], el["lon"])
            tags = el.get("tags", {})
            if "name" in tags:
                osm_pois.append({
                    "id": el["id"],
                    "name": tags["name"],
                    "lat": el["lat"],
                    "lon": el["lon"],
                    "kind": tags.get("amenity") or tags.get("shop") or tags.get("tourism") or tags.get("place") or "poi",
                })
        elif et == "way":
            tags = el.get("tags", {})
            center = el.get("center")
            if "highway" in tags:
                highways.append({
                    "id": el["id"],
                    "highway": tags.get("highway"),
                    "surface": tags.get("surface", ""),
                    "lanes": tags.get("lanes", ""),
                    "width": tags.get("width", ""),
                    "name": tags.get("name", ""),
                    "lat": center["lat"] if center else None,
                    "lon": center["lon"] if center else None,
                })
            if "building" in tags and center:
                osm_buildings.append({
                    "id": el["id"],
                    "lat": center["lat"],
                    "lon": center["lon"],
                    "levels": tags.get("building:levels", ""),
                    "nodes": el.get("nodes", []),
                })
            if "name" in tags and ("amenity" in tags or "tourism" in tags) and center:
                osm_pois.append({
                    "id": el["id"],
                    "name": tags["name"],
                    "lat": center["lat"],
                    "lon": center["lon"],
                    "kind": tags.get("amenity") or tags.get("tourism") or "poi",
                })

    # Optional Overture building footprint comparison (cached from earlier licensed CDLA/ODbL fetch)
    overture_bldg_centers = []
    ov_path = SCRATCH_DIR / "ibb_overture_buildings.geojson"
    if ov_path.exists():
        ov_raw = json.loads(ov_path.read_text(encoding="utf-8"))
        for feat in ov_raw.get("features", []):
            geom = feat.get("geometry", {})
            if geom.get("type") == "Polygon" and geom.get("coordinates"):
                ring = geom["coordinates"][0]
                if ring:
                    clon = sum(p[0] for p in ring) / len(ring)
                    clat = sum(p[1] for p in ring) / len(ring)
                    overture_bldg_centers.append((clat, clon))

    # 3. Per-Stop Quantitative Coverage Audit (radius 600m around each stop for buildings/POIs/roads!)
    PAVED_SET = {"asphalt", "paved", "concrete", "cobblestone", "paving_stones", "sett"}
    UNPAVED_SET = {"unpaved", "dirt", "gravel", "compacted", "ground", "earth", "sand", "rock", "fine_gravel"}

    stop_audits = []
    cum_straight_m = 0.0
    cum_osrm_m = 0.0
    for idx, st in enumerate(STOPS):
        lat, lon = st["lat"], st["lon"]
        lx, lz = latlon_to_local_m(lat, lon)
        elev_m = sample_copernicus_m(dems, lat, lon)
        leg_osrm_m = float(legs[idx - 1]["distance"]) if idx > 0 else 0.0
        leg_straight_m = haversine_m(STOPS[idx - 1]["lat"], STOPS[idx - 1]["lon"], lat, lon) if idx > 0 else 0.0
        cum_osrm_m += leg_osrm_m
        cum_straight_m += leg_straight_m

        # Count OSM roads & surface tags within 600m
        r_total = r_paved = r_unpaved = r_missing = r_has_width = r_has_lanes = 0
        for hw in highways:
            if hw["lat"] is None:
                continue
            if haversine_m(lat, lon, hw["lat"], hw["lon"]) <= 600.0:
                r_total += 1
                sf = hw["surface"].lower()
                if sf in PAVED_SET:
                    r_paved += 1
                elif sf in UNPAVED_SET:
                    r_unpaved += 1
                else:
                    r_missing += 1
                if hw["width"]:
                    r_has_width += 1
                if hw["lanes"]:
                    r_has_lanes += 1

        osm_b_600 = sum(1 for b in osm_buildings if haversine_m(lat, lon, b["lat"], b["lon"]) <= 600.0)
        osm_b_levels = sum(1 for b in osm_buildings if b["levels"] and haversine_m(lat, lon, b["lat"], b["lon"]) <= 600.0)
        ov_b_600 = sum(1 for (blat, blon) in overture_bldg_centers if haversine_m(lat, lon, blat, blon) <= 600.0)
        near_pois = [p["name"] for p in osm_pois if haversine_m(lat, lon, p["lat"], p["lon"]) <= 600.0]

        stop_audits.append({
            "seq": st["seq"],
            "id": st["id"],
            "name_ar": st["name_ar"],
            "accuracy_layer": st["layer"],
            "lat": lat,
            "lon": lon,
            "local_m_float64": [round(lx, 3), round(elev_m - raw_elevs[0], 3), round(lz, 3)],
            "copernicus_elev_m": round(elev_m, 1),
            "leg_osrm_km": round(leg_osrm_m / 1000.0, 2),
            "cum_osrm_km": round(cum_osrm_m / 1000.0, 2),
            "leg_straight_km": round(leg_straight_m / 1000.0, 2),
            "osm_roads_600m": r_total,
            "osm_surface_paved": r_paved,
            "osm_surface_unpaved": r_unpaved,
            "osm_surface_missing": r_missing,
            "osm_surface_missing_pct": round(100.0 * r_missing / max(1, r_total), 1),
            "osm_roads_with_width": r_has_width,
            "osm_roads_with_lanes": r_has_lanes,
            "osm_buildings_600m": osm_b_600,
            "osm_buildings_with_levels": osm_b_levels,
            "overture_cached_buildings_600m": ov_b_600,
            "osm_named_pois_600m": len(near_pois),
            "sample_pois": near_pois[:6],
        })

    # Overall corridor surface tag statistics
    tot_hw = len(highways)
    tot_paved = sum(1 for hw in highways if hw["surface"].lower() in PAVED_SET)
    tot_unpaved = sum(1 for hw in highways if hw["surface"].lower() in UNPAVED_SET)
    tot_missing = tot_hw - tot_paved - tot_unpaved

    # Audit summary JSON
    audit_doc = {
        "phase": "Phase 0 — Full Corridor Audit & Engine Decision Gate",
        "seed": SEED,
        "origin_wgs84": {"name": "مثلث المواصلات — إب", "lat": ORIGIN_LAT, "lon": ORIGIN_LON, "copernicus_elev_m": round(raw_elevs[0], 1)},
        "floating_origin_contract": {
            "world_coords_precision": "float64",
            "rebase_interval_m": 2000.0,
            "max_float32_error_mm_within_2km": 0.244,
            "estimated_rebases_full_route": int(cum_osrm_m // 2000.0),
        },
        "route_summary": {
            "connected_osrm_km": round(cum_osrm_m / 1000.0, 2),
            "straight_polyline_km": round(cum_straight_m / 1000.0, 2),
            "sinuosity_ratio": round(cum_osrm_m / max(1.0, cum_straight_m), 2),
            "total_500m_chunks_full_route": int(math.ceil(cum_osrm_m / 500.0)),
            "min_elev_m": round(min(raw_elevs), 1),
            "max_elev_m": round(max(raw_elevs), 1),
            "total_climb_m": round(total_climb, 1),
            "total_descent_m": round(total_descent, 1),
            "raw_dem_grade_pct": {
                "median": round(float(np.median(raw_grades)), 2),
                "p95": round(float(np.percentile(raw_grades, 95)), 2),
                "max": round(float(max(raw_grades)), 2),
            },
            "smoothed_road_grade_pct": {
                "median": round(float(np.median(smooth_grades)), 2),
                "p95": round(float(np.percentile(smooth_grades, 95)), 2),
                "max": round(float(max(smooth_grades)), 2),
            },
        },
        "osm_corridor_totals": {
            "total_highway_ways": tot_hw,
            "surface_paved": tot_paved,
            "surface_unpaved": tot_unpaved,
            "surface_missing": tot_missing,
            "surface_missing_pct": round(100.0 * tot_missing / max(1, tot_hw), 1),
            "total_osm_buildings": len(osm_buildings),
            "total_osm_named_pois": len(osm_pois),
        },
        "stops": stop_audits,
        "unconfirmed_gaps": [
            {
                "item": "إحداثي ومفرق شلالات الضوج (عزلة حيسان)",
                "status": "غير مؤكد",
                "closure_plan": "إبقاء النقطة موسومة غير مؤكد حتى مرجع ميداني/GPX من فيصل؛ لا يُخترع إحداثي أو جسر.",
            },
            {
                "item": f"نقص وسم سطح الطريق في OSM ({round(100.0 * tot_missing / max(1, tot_hw), 1)}% بلا وسم surface)",
                "status": "غير مؤكد ميدانياً لكل متر",
                "closure_plan": "دمج طبقة HDX Yemen Road Surface Data + فيديو داش كام من فيصل لتوثيق الحفر والمقاطع غير المسفلتة.",
            },
            {
                "item": "شحّ بصمات مباني OSM في المقاطع الريفية (طبيع / نجد العقماء / شوط الفرس / دلال)",
                "status": "موثق رقمياً في جدول المحطات",
                "closure_plan": "سحب بصمات Overture Maps / Microsoft Building Footprints للممر الشرقي عند فتح المراحل 3–6، ووسم أي حشو بـ Layer D صراحةً.",
            },
            {
                "item": "معدل الإطارات الفعلي والحرارة بعد 30 دقيقة على هواتف اللاعبين",
                "status": "غير مقاس قبل تجربة الجهاز الفعلي",
                "closure_plan": "تشغيل شريحة 500م (Godot APK وWeb) على Samsung Galaxy S22 Ultra وتسجيل قراءة شاشة الأداء قبل أي توسع.",
            },
        ],
    }

    (AUDIT_DIR / "corridor_audit_phase0.json").write_text(
        json.dumps(audit_doc, ensure_ascii=False, indent=2), encoding="utf-8"
    )

    licenses = {
        "generated_utc": "2026-12-31",
        "forbidden_sources_checked": {
            "google_maps_earth_scraping": False,
            "fabdem_non_commercial": False,
        },
        "licensed_sources": [
            {"layer": "Road network, names, POIs, buildings", "source": "OpenStreetMap (Overpass & OSRM)", "license": "ODbL 1.0", "in_game_attribution": "© OpenStreetMap contributors"},
            {"layer": "30m Digital Surface Elevation Model", "source": "Copernicus DEM GLO-30 (AWS Open Data)", "license": "Copernicus DEM License (commercial permitted; no raw DEM redistribution)", "in_game_attribution": "Elevation: Copernicus DEM GLO-30 © DLR/Airbus/EU/ESA"},
            {"layer": "Building heights & footprints supplement", "source": "Overture Maps / GlobalBuildingAtlas LoD1 (TUM)", "license": "ODbL / CDLA-Permissive-2.0 / CC BY 4.0", "in_game_attribution": "Buildings: Overture Maps • GlobalBuildingAtlas"},
            {"layer": "Road surface audit supplement", "source": "HDX Yemen Road Surface Data", "license": "ODC-ODbL", "in_game_attribution": "Surface Data: HDX Yemen (ODC-ODbL)"},
            {"layer": "Far terrain color splatmap", "source": "EOX Sentinel-2 Cloudless Mosaic", "license": "CC BY 4.0", "in_game_attribution": "Sentinel-2 cloudless by EOX (CC BY 4.0)"},
            {"layer": "Confirmed local landmarks & road layout (Layer A)", "source": "Faisal (Road Owner Field Ground Truth)", "license": "Project Owner Asset", "in_game_attribution": "Field Ground Truth: Faisal"},
        ],
    }
    (AUDIT_DIR / "licenses_manifest.json").write_text(
        json.dumps(licenses, ensure_ascii=False, indent=2), encoding="utf-8"
    )

    print("\n================ PHASE 0 FULL CORRIDOR AUDIT SUMMARY ================")
    print(f"Connected OSRM Route Length : {audit_doc['route_summary']['connected_osrm_km']} km (straight polyline: {audit_doc['route_summary']['straight_polyline_km']} km, sinuosity {audit_doc['route_summary']['sinuosity_ratio']}x)")
    print(f"Total 500m Chunks (Full)    : {audit_doc['route_summary']['total_500m_chunks_full_route']} chunks")
    print(f"Copernicus DEM Elevation    : min {audit_doc['route_summary']['min_elev_m']}m -> max {audit_doc['route_summary']['max_elev_m']}m (climb +{audit_doc['route_summary']['total_climb_m']}m / descent -{audit_doc['route_summary']['total_descent_m']}m)")
    print(f"Raw DEM Grade (%)           : median {audit_doc['route_summary']['raw_dem_grade_pct']['median']}% | P95 {audit_doc['route_summary']['raw_dem_grade_pct']['p95']}% | max {audit_doc['route_summary']['raw_dem_grade_pct']['max']}%")
    print(f"Smoothed Road Grade (%)     : median {audit_doc['route_summary']['smoothed_road_grade_pct']['median']}% | P95 {audit_doc['route_summary']['smoothed_road_grade_pct']['p95']}% | max {audit_doc['route_summary']['smoothed_road_grade_pct']['max']}%")
    print(f"OSM Corridor Totals         : {tot_hw} highway ways ({audit_doc['osm_corridor_totals']['surface_missing_pct']}% missing surface!), {len(osm_buildings)} OSM buildings, {len(osm_pois)} named POIs")
    print("\nPer-Stop Coverage Table (600m radius):")
    for s in stop_audits:
        print(
            f"  {s['seq']}. {s['id']:<15} [{s['accuracy_layer']:<11}] | km={s['cum_osrm_km']:5.2f} | elev={s['copernicus_elev_m']:6.1f}m | "
            f"roads={s['osm_roads_600m']:3d} (no_surf={s['osm_surface_missing_pct']:5.1f}%) | OSM_bldgs={s['osm_buildings_600m']:4d} | POIs={s['osm_named_pois_600m']:3d}"
        )


if __name__ == "__main__":
    main()
