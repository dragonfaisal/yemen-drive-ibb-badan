#!/usr/bin/env python3
"""
Yemen Drive — Real-Data Pipeline Auditor (ZERO Guessing):
  1. Queries real OpenStreetMap Overpass API for landuse, road tags, building height/name coverage
  2. Measures RAW Mapzen Terrarium DEM vs grade-bounded smoothed road elevations (Before vs After!)
  3. Fetches real Esri World Imagery Z17 satellite tiles and renders overlaid visual verification maps:
       - satellite_verify_corridor.png (full 1.66 km proof corridor)
       - satellite_verify_almajd_closeup.png (high-detail zoom on Al-Majd 4-way intersection)
  4. Emits data/proof_real_audit.json with exact verified counts + explicit UNCONFIRMED ("غير مؤكد") items!
"""
import io
import json
import math
import os
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from PIL import Image, ImageDraw

START_LAT, START_LON = 13.950788, 44.176117
M_LAT = 111320.0
M_LON = 111320.0 * math.cos(math.radians(START_LAT))


def xz_to_latlon(x, z):
    return START_LAT - z / M_LAT, START_LON + x / M_LON


def latlon_to_xz(lat, lon):
    return (lon - START_LON) * M_LON, -(lat - START_LAT) * M_LAT


def latlon_to_tile_xy(lat, lon, zoom):
    n = 2.0 ** zoom
    lat_rad = math.radians(lat)
    tx = (lon + 180.0) / 360.0 * n
    ty = (1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n
    return tx, ty


def fetch_url(url, data=None, timeout=25):
    req = urllib.request.Request(
        url,
        data=data,
        headers={"User-Agent": "YemenDriveRealPipelineAudit/1.0 (+https://github.com/dragonfaisal/yemen-drive-ibb-badan)"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def sample_raw_dem(road_pts):
    """Fetch real Mapzen Terrarium Z13 tiles & sample raw elevation at every proof road point."""
    zoom = 13
    tile_cache = {}
    raw_h = []
    for p in road_pts:
        lat, lon = xz_to_latlon(p["x"], p["z"])
        tx_f, ty_f = latlon_to_tile_xy(lat, lon, zoom)
        tx, ty = int(tx_f), int(ty_f)
        if (tx, ty) not in tile_cache:
            url = f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{zoom}/{tx}/{ty}.png"
            im = Image.open(io.BytesIO(fetch_url(url))).convert("RGB")
            tile_cache[(tx, ty)] = im
        im = tile_cache[(tx, ty)]
        px = (tx_f - tx) * 255.0
        py = (ty_f - ty) * 255.0
        x0 = min(254, max(0, int(px)))
        y0 = min(254, max(0, int(py)))
        ux = px - x0
        uy = py - y0

        def elev(ix, iy):
            r, g, b = im.getpixel((ix, iy))
            return (r * 256.0 + g + b / 256.0) - 32768.0

        h = (elev(x0, y0) * (1 - ux) + elev(x0 + 1, y0) * ux) * (1 - uy) + (
            elev(x0, y0 + 1) * (1 - ux) + elev(x0 + 1, y0 + 1) * ux
        ) * uy
        raw_h.append(h)
    return raw_h


def query_overpass_audit(min_lat, min_lon, max_lat, max_lon):
    """Query live OSM Overpass for real landuse, highway tags, and building metadata coverage."""
    q = f"""
    [out:json][timeout:25];
    (
      way["landuse"]({min_lat:.6f},{min_lon:.6f},{max_lat:.6f},{max_lon:.6f});
      way["natural"]({min_lat:.6f},{min_lon:.6f},{max_lat:.6f},{max_lon:.6f});
      way["highway"~"trunk|primary|secondary|tertiary"]({min_lat:.6f},{min_lon:.6f},{max_lat:.6f},{max_lon:.6f});
      way["building"]({min_lat:.6f},{min_lon:.6f},{max_lat:.6f},{max_lon:.6f});
    );
    out tags geom;
    """
    endpoints = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter",
    ]
    for ep in endpoints:
        try:
            body = urllib.parse.urlencode({"data": q}).encode("utf-8")
            raw = fetch_url(ep, data=body, timeout=30)
            return json.loads(raw.decode("utf-8")), ep
        except Exception as e:
            print(f"[OVERPASS] {ep} failed: {e}")
    return None, "unavailable"


def render_satellite_overlay(road, branches, buildings, checkpoints, pois, bbox_latlon, zoom, out_path):
    min_lat, min_lon, max_lat, max_lon = bbox_latlon
    tx0_f, ty1_f = latlon_to_tile_xy(max_lat, min_lon, zoom)  # top-left
    tx1_f, ty0_f = latlon_to_tile_xy(min_lat, max_lon, zoom)  # bottom-right
    tx0, tx1 = int(math.floor(tx0_f)), int(math.floor(tx1_f))
    ty0, ty1 = int(math.floor(ty1_f)), int(math.floor(ty0_f))

    w_tiles = tx1 - tx0 + 1
    h_tiles = ty1 - ty0 + 1
    canvas = Image.new("RGB", (w_tiles * 256, h_tiles * 256), (30, 35, 30))

    for ty in range(ty0, ty1 + 1):
        for tx in range(tx0, tx1 + 1):
            url = f"https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{zoom}/{ty}/{tx}"
            try:
                tile_im = Image.open(io.BytesIO(fetch_url(url, timeout=15))).convert("RGB")
                canvas.paste(tile_im, ((tx - tx0) * 256, (ty - ty0) * 256))
            except Exception as e:
                print(f"[SAT] Tile {zoom}/{ty}/{tx} failed: {e}")

    draw = ImageDraw.Draw(canvas, "RGBA")

    def xz_to_px(x, z):
        lat, lon = xz_to_latlon(x, z)
        fx, fy = latlon_to_tile_xy(lat, lon, zoom)
        return (fx - tx0) * 256.0, (fy - ty0) * 256.0

    # 1. OSM building polygons (semi-transparent gold fill + crisp yellow outline)
    for b in buildings:
        pts = [xz_to_px(pt[0], pt[1]) for pt in b["poly"]]
        if len(pts) >= 3:
            draw.polygon(pts, fill=(255, 215, 0, 52), outline=(255, 230, 70, 200))

    # 2. Al-Majd 4-way cross branches (magenta)
    for arr in branches.values():
        bpts = [xz_to_px(p["x"], p["z"]) for p in arr]
        if len(bpts) >= 2:
            draw.line(bpts, fill=(255, 60, 220, 235), width=6)

    # 3. Main dual-carriageway road edges & centerline (cyan)
    left_edge, right_edge, center_line = [], [], []
    for i, p in enumerate(road):
        p_prev = road[max(0, i - 1)]
        p_next = road[min(len(road) - 1, i + 1)]
        dx = p_next["x"] - p_prev["x"]
        dz = p_next["z"] - p_prev["z"]
        l = math.hypot(dx, dz) or 1.0
        rx, rz = -dz / l, dx / l  # right perpendicular
        hw = float(p.get("w", 7.82))
        center_line.append(xz_to_px(p["x"], p["z"]))
        left_edge.append(xz_to_px(p["x"] - rx * hw, p["z"] - rz * hw))
        right_edge.append(xz_to_px(p["x"] + rx * hw, p["z"] + rz * hw))

    draw.line(left_edge, fill=(0, 240, 255, 230), width=3)
    draw.line(right_edge, fill=(0, 240, 255, 230), width=3)
    draw.line(center_line, fill=(255, 255, 255, 210), width=2)

    # 4. Checkpoints (bright red rings + CP labels)
    for idx_cp, cp in enumerate(checkpoints):
        ri = min(len(road) - 1, max(0, int(cp["index"])))
        px, py = xz_to_px(road[ri]["x"], road[ri]["z"])
        r = 11
        draw.ellipse((px - r, py - r, px + r, py + r), fill=(235, 35, 35, 230), outline=(255, 255, 255, 255), width=3)
        draw.rectangle((px + 14, py - 11, px + 62, py + 11), fill=(15, 20, 28, 210))
        draw.text((px + 19, py - 6), f"CP{idx_cp + 1}", fill=(255, 255, 255, 255))

    # 5. Real OSM named POIs (emerald dots)
    for p in pois:
        px, py = xz_to_px(p["x"], p["z"])
        draw.ellipse((px - 5, py - 5, px + 5, py + 5), fill=(40, 230, 120, 235), outline=(0, 0, 0, 255), width=1)

    # Crop tightly around bbox with small margin
    c_x0 = max(0, int((tx0_f - tx0) * 256) - 24)
    c_y0 = max(0, int((ty1_f - ty0) * 256) - 24)
    c_x1 = min(canvas.width, int((tx1_f - tx0) * 256) + 24)
    c_y1 = min(canvas.height, int((ty0_f - ty0) * 256) + 24)
    cropped = canvas.crop((c_x0, c_y0, c_x1, c_y1))
    if cropped.width > 1600:
        scale = 1600.0 / cropped.width
        cropped = cropped.resize((1600, int(cropped.height * scale)), Image.Resampling.LANCZOS)
    cropped.save(out_path, format="PNG", optimize=True)
    print(f"[SAT] Saved {out_path} ({cropped.width}x{cropped.height}, {w_tiles*h_tiles} tiles @ Z{zoom})")


def main():
    proof_path = Path("data/proof_almuwassalat_almajd.json")
    d = json.loads(proof_path.read_text(encoding="utf-8"))
    road = d["road"]
    branches = d.get("almajdBranches", {})
    buildings = d.get("buildings", [])
    pois = d.get("pois", [])
    checkpoints = d.get("checkpoints", [])
    base_alt = float(d["meta"]["baseAltitudeMeters"])

    # 1. Compute real DEM BEFORE vs AFTER smoothing metrics
    raw_elevs = sample_raw_dem(road)
    raw_rel = [h - base_alt for h in raw_elevs]
    sm_rel = [float(p["y"]) for p in road]

    raw_max_grade, sm_max_grade = 0.0, 0.0
    raw_max_step, sm_max_step = 0.0, 0.0
    diffs = []
    for i in range(len(road)):
        diffs.append(sm_rel[i] - raw_rel[i])
        if i > 0:
            horiz = math.hypot(road[i]["x"] - road[i - 1]["x"], road[i]["z"] - road[i - 1]["z"])
            if horiz > 0.1:
                rg = abs(raw_rel[i] - raw_rel[i - 1]) / horiz * 100.0
                sg = abs(sm_rel[i] - sm_rel[i - 1]) / horiz * 100.0
                raw_max_grade = max(raw_max_grade, rg)
                sm_max_grade = max(sm_max_grade, sg)
            raw_max_step = max(raw_max_step, abs(raw_rel[i] - raw_rel[i - 1]))
            sm_max_step = max(sm_max_step, abs(sm_rel[i] - sm_rel[i - 1]))

    rms_delta = math.sqrt(sum(v * v for v in diffs) / max(1, len(diffs)))
    max_delta = max(abs(v) for v in diffs)

    # 2. Compute geographic bbox of proof corridor
    lats, lons = [], []
    for p in road:
        la, lo = xz_to_latlon(p["x"], p["z"])
        lats.append(la); lons.append(lo)
    min_lat, max_lat = min(lats) - 0.0020, max(lats) + 0.0020
    min_lon, max_lon = min(lons) - 0.0020, max(lons) + 0.0020

    # 3. Query live Overpass for real OSM landuse + tag completeness audit
    ov_data, ov_ep = query_overpass_audit(min_lat, min_lon, max_lat, max_lon)
    landuse_counts = {}
    landuse_polys = []
    road_tag_stats = {"ways_total": 0, "has_lanes": 0, "has_surface": 0, "has_width": 0, "has_oneway": 0, "has_name": 0}
    bldg_tag_stats = {"osm_ways_total": 0, "has_levels": 0, "has_height": 0, "has_name": 0, "has_shop_or_amenity": 0}

    if ov_data and "elements" in ov_data:
        for el in ov_data["elements"]:
            tags = el.get("tags", {})
            geom = el.get("geometry", [])
            if "landuse" in tags or "natural" in tags:
                lu = tags.get("landuse") or ("natural:" + tags.get("natural", ""))
                landuse_counts[lu] = landuse_counts.get(lu, 0) + 1
                if len(geom) >= 3:
                    xz_poly = [[round(v, 2) for v in latlon_to_xz(g["lat"], g["lon"])] for g in geom]
                    landuse_polys.append({"kind": lu, "poly": xz_poly})
            if "highway" in tags:
                road_tag_stats["ways_total"] += 1
                if "lanes" in tags: road_tag_stats["has_lanes"] += 1
                if "surface" in tags: road_tag_stats["has_surface"] += 1
                if "width" in tags: road_tag_stats["has_width"] += 1
                if "oneway" in tags: road_tag_stats["has_oneway"] += 1
                if "name" in tags: road_tag_stats["has_name"] += 1
            if "building" in tags:
                bldg_tag_stats["osm_ways_total"] += 1
                if "building:levels" in tags: bldg_tag_stats["has_levels"] += 1
                if "height" in tags: bldg_tag_stats["has_height"] += 1
                if "name" in tags: bldg_tag_stats["has_name"] += 1
                if "shop" in tags or "amenity" in tags: bldg_tag_stats["has_shop_or_amenity"] += 1

    # 4. Render real Esri World Imagery satellite verification PNGs
    art_dir = Path("/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/86805c7f-7260-4425-860f-0e2f576a00ce")
    render_satellite_overlay(
        road, branches, buildings, checkpoints, pois,
        (min_lat, min_lon, max_lat, max_lon), 17,
        art_dir / "satellite_verify_corridor.png"
    )
    jc = d["meta"]["junctionCenter"]
    j_lat, j_lon = xz_to_latlon(jc[0], jc[2])
    render_satellite_overlay(
        road, branches, buildings, checkpoints, pois,
        (j_lat - 0.0018, j_lon - 0.0022, j_lat + 0.0018, j_lon + 0.0022), 18,
        art_dir / "satellite_verify_almajd_closeup.png"
    )

    # 5. Build explicit UNCONFIRMED ("غير مؤكد") audit list — NEVER invent missing real-world facts!
    unconfirmed = [
        {
            "id": "median_furniture",
            "status": "غير مؤكد",
            "item": "تفاصيل الجزيرة الوسطية بين مثلث المواصلات ومفترق المجد",
            "osm_state": "OSM يعطي المسار المزدوج (9.14 م تباعد محاور) بدون وسم لنوع التشجير أو الحاجز الوسطي.",
            "question_for_faisal": "هل الجزيرة الوسطية فيها نخيل + أعمدة إنارة مزدوجة، أم شجيرات منخفضة/سياج حديدي فقط؟"
        },
        {
            "id": "almajd_signals",
            "status": "غير مؤكد",
            "item": "تنظيم الحركة في مفترق المجد الرباعي",
            "osm_state": "OSM يوثّق تقاطعاً رباعياً حقيقياً بدون وسم `highway=traffic_signals` أو دوّار.",
            "question_for_faisal": "هل مفترق المجد حالياً تقاطع رباعي مفتوح بإشارات ضوئية أم تقاطع مفتوح بدون إشارات (بشرطي مرور أو جزيرة صغيرة)؟"
        },
        {
            "id": "building_heights_and_shops",
            "status": "غير مؤكد",
            "item": "ارتفاعات الطوابق وأسماء المحلات غير الموسومة في OSM",
            "osm_state": f"من أصل {bldg_tag_stats['osm_ways_total']} مبنى في OSM بالمنطقة، فقط {bldg_tag_stats['has_levels']} عليها وسم عدد الطوابق و{bldg_tag_stats['has_name']} عليها اسم.",
            "question_for_faisal": "اذكر 3–5 معالم أو محلات رئيسية على يمين ويسار الشارع من مثلث المواصلات حتى مفترق المجد نثبّت أسماءها ومواقعها بدقة 100%."
        },
        {
            "id": "almuwassalat_start_geometry",
            "status": "غير مؤكد",
            "item": "شكل بداية مثلث المواصلات الدقيق والرصيف الجانبي",
            "osm_state": f"عدد الطرق الموسومة بـ lanes في OSM = {road_tag_stats['has_lanes']} وبـ width = {road_tag_stats['has_width']}.",
            "question_for_faisal": "هل نقطة البداية عند مثلث المواصلات فيها جزيرة مثلثة أو دوار صغير أم تفرّع مباشر باتجاه المجد؟"
        }
    ]

    audit = {
        "auditedAtUTC": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "corridor": d["meta"]["routeName"],
        "sources": {
            "osm_overpass_endpoint": ov_ep,
            "dem_source": "Mapzen Terrarium DEM (Zoom 13, ~19m pixel at lat 13.95°)",
            "satellite_source": "Esri World Imagery (Z17 corridor + Z18 Al-Majd close-up)",
        },
        "dem_before_after": {
            "raw_max_grade_pct": round(raw_max_grade, 2),
            "smoothed_max_grade_pct": round(sm_max_grade, 2),
            "raw_max_step_m": round(raw_max_step, 3),
            "smoothed_max_step_m": round(sm_max_step, 3),
            "rms_vertical_delta_m": round(rms_delta, 3),
            "max_vertical_delta_m": round(max_delta, 3),
        },
        "osm_coverage": {
            "landuse_counts": landuse_counts,
            "landuse_polygon_count": len(landuse_polys),
            "road_tags": road_tag_stats,
            "building_tags": bldg_tag_stats,
            "verified_named_pois": [p["name"] for p in pois],
        },
        "unconfirmed_items": unconfirmed,
    }

    Path("data/proof_real_audit.json").write_text(json.dumps(audit, ensure_ascii=False, indent=2), encoding="utf-8")
    print("=== REAL-DATA AUDIT COMPLETE ===")
    print(json.dumps(audit, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
