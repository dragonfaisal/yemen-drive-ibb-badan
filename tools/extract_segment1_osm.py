#!/usr/bin/env python3
"""
Yemen Drive — Phase 1 Real-World GIS Pipeline (Segment 1 Pilot: Al-Muwassalat -> Al-Maydan, Ibb)
Sources:
  - OpenStreetMap via Overpass API (ODbL 1.0) — buildings (exact polygon footprints), roads, side streets, POIs, landuse
  - OSRM driving centerline along real OpenStreetMap road graph
  - AWS Open Data Mapzen Terrarium DEM (zoom 12 satellite elevation tiles)
Date: 2026-12-27

Implements:
  - Exact lat/lon -> local metric projection anchored at Al-Muwassalat Triangle (13.950788, 44.176117)
  - Strict geometric road exclusion corridor (main road + sidewalks + safety margin = 9.8m; side streets = 4.6m)
  - Removes any building polygon with ANY vertex/edge intersecting the corridor, producing an exact numerical report
  - High-resolution 201x201 flattened terrain DEM (~14m-20m spacing) + per-building footprint min/max ground height
"""

import urllib.request
import urllib.parse
import json
import math
import zlib
import struct
import os
import io
from datetime import datetime, timezone

OUT_DATA = "data/seg1_almuwassalat_almaydan.json"
OUT_REPORT = "data/seg1_corridor_report.json"

# Exact user-approved Segment 1 anchors:
# مثلث المواصلات -> طوالي جولة المجد -> طلعة بعدان والنقيل -> الميدان (بعدان)
START_LAT, START_LON = 13.950788, 44.176117   # 1. مثلث المواصلات / الاتصالات
MAJD_LAT, MAJD_LON = 13.952479, 44.184246     # 2. جولة المجد ومستشفى المجد
NAQIL_LAT, NAQIL_LON = 13.967640, 44.198580   # 3. رأس النقيل (طلعة بعدان)
MAYDAN_LAT, MAYDAN_LON = 13.958703, 44.210056 # 4. الميدان (بعدان) — مباشرة على الخط الرئيسي
TABI_LAT, TABI_LON = 13.980757, 44.254437     # نقطة توجيه لطبيع لضمان عدم الانعطاف لطريق فرعي عند الميدان

# Strict geometric exclusion radii (meters from centerline)
MAIN_ROAD_HALF_WIDTH = 5.4   # 10.8m two-lane asphalt
SIDEWALK_WIDTH = 2.6         # continuous sidewalk / shoulder clearance on both sides
SAFETY_MARGIN = 1.8          # clearance margin so walls never touch sidewalk
MAIN_EXCLUSION_M = MAIN_ROAD_HALF_WIDTH + SIDEWALK_WIDTH + SAFETY_MARGIN  # 9.8m strict!
SIDE_ROAD_EXCLUSION_M = 4.6  # 4.6m half-width exclusion around major side streets

M_LAT = 111320.0
M_LON = 111320.0 * math.cos(math.radians(START_LAT))


def latlon_to_xz(lat, lon):
    return (lon - START_LON) * M_LON, -(lat - START_LAT) * M_LAT


def xz_to_latlon(x, z):
    return START_LAT - z / M_LAT, START_LON + x / M_LON


def fetch_osrm_segment1():
    # Route cleanly Al-Muwassalat -> Al-Majd -> Tabi', then trim cleanly at Al-Maydan (Ba'dan) so zero dead-end spur U-turns!
    url = (
        f"https://router.project-osrm.org/route/v1/driving/"
        f"{START_LON},{START_LAT};{MAJD_LON},{MAJD_LAT};{TABI_LON},{TABI_LAT}"
        f"?overview=full&geometries=geojson"
    )
    req = urllib.request.Request(url, headers={"User-Agent": "YemenDrivePhase1/1.0"})
    with urllib.request.urlopen(req, timeout=25) as r:
        data = json.loads(r.read().decode())
    rt = data["routes"][0]
    raw_coords = rt["geometry"]["coordinates"]

    # Trim cleanly at Al-Maydan (Ba'dan) main road point
    maydan_xz = latlon_to_xz(MAYDAN_LAT, MAYDAN_LON)
    pts_all = [latlon_to_xz(c[1], c[0]) for c in raw_coords]
    best_i, best_d = len(pts_all) - 1, 1e18
    for i, (px, pz) in enumerate(pts_all):
        d = math.hypot(px - maydan_xz[0], pz - maydan_xz[1])
        if d < best_d:
            best_d = d
            best_i = i
    pts_xz = pts_all[:best_i + 1]

    cum = [0.0]
    for i in range(1, len(pts_xz)):
        cum.append(cum[-1] + math.hypot(pts_xz[i][0] - pts_xz[i - 1][0], pts_xz[i][1] - pts_xz[i - 1][1]))
    total_m = cum[-1]
    print(f"OSRM Segment 1 (Al-Muwassalat -> Al-Majd -> Naqil -> Al-Maydan): {total_m/1000:.2f} km, {len(pts_xz)} raw vertices")

    # High-resolution 10m resampling along the 8.91 km highway (~892 crisp points!)
    step_m = 10.0
    n_s = int(total_m / step_m) + 1
    resampled = []
    j = 0
    for s in range(n_s):
        td = min(s * step_m, total_m)
        while j < len(cum) - 2 and cum[j + 1] < td:
            j += 1
        seg = max(1e-6, cum[j + 1] - cum[j])
        t = (td - cum[j]) / seg
        resampled.append((
            pts_xz[j][0] + (pts_xz[j + 1][0] - pts_xz[j][0]) * t,
            pts_xz[j][1] + (pts_xz[j + 1][1] - pts_xz[j][1]) * t,
        ))
    # Gentle 1-pass smoothing preserving exact endpoints & mountain hairpins
    sm = [resampled[0]]
    for i in range(1, len(resampled) - 1):
        sm.append((
            0.15 * resampled[i - 1][0] + 0.70 * resampled[i][0] + 0.15 * resampled[i + 1][0],
            0.15 * resampled[i - 1][1] + 0.70 * resampled[i][1] + 0.15 * resampled[i + 1][1],
        ))
    sm.append(resampled[-1])
    return sm, total_m


# --- Pure-Python AWS Mapzen Terrarium DEM ---
def latlon_to_tile_px(lat, lon, zoom=12):
    n = 2 ** zoom
    xf = (lon + 180.0) / 360.0 * n
    lr = math.radians(lat)
    yf = (1.0 - math.log(math.tan(lr) + 1.0 / math.cos(lr)) / math.pi) / 2.0 * n
    tx, ty = int(xf), int(yf)
    return tx, ty, (xf - tx) * 256.0, (yf - ty) * 256.0


def decode_png_rgb(raw_bytes):
    pos = 8
    w = h = ct = 0
    idat = bytearray()
    while pos < len(raw_bytes):
        ln = struct.unpack(">I", raw_bytes[pos:pos + 4])[0]
        tp = raw_bytes[pos + 4:pos + 8]
        ch = raw_bytes[pos + 8:pos + 8 + ln]
        pos += 12 + ln
        if tp == b"IHDR":
            w, h, _, ct = struct.unpack(">IIBB", ch[:10])
        elif tp == b"IDAT":
            idat.extend(ch)
        elif tp == b"IEND":
            break
    bpp = 3 if ct == 2 else 4
    raw = zlib.decompress(bytes(idat))
    stride = w * bpp
    rec = bytearray(h * stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        rs = y * (stride + 1) + 1
        os_ = y * stride
        for x in range(stride):
            v = raw[rs + x]
            a = rec[os_ + x - bpp] if x >= bpp else 0
            b = rec[os_ - stride + x] if y > 0 else 0
            c = rec[os_ - stride + x - bpp] if (x >= bpp and y > 0) else 0
            if f == 0:
                val = v
            elif f == 1:
                val = (v + a) & 255
            elif f == 2:
                val = (v + b) & 255
            elif f == 3:
                val = (v + ((a + b) >> 1)) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                val = (v + (a if (pa <= pb and pa <= pc) else (b if pb <= pc else c))) & 255
            else:
                val = v
            rec[os_ + x] = val
    return w, h, bpp, rec


tile_cache = {}


def sample_dem_bilinear(lat, lon, zoom=13):
    tx, ty, fx, fy = latlon_to_tile_px(lat, lon, zoom)
    key = (zoom, tx, ty)
    if key not in tile_cache:
        turl = f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{zoom}/{tx}/{ty}.png"
        with urllib.request.urlopen(urllib.request.Request(turl, headers={"User-Agent": "YemenDrivePhase1/1.0"}), timeout=20) as r:
            tile_cache[key] = decode_png_rgb(r.read())
    w, h, bpp, buf = tile_cache[key]
    x0 = max(0, min(w - 2, int(fx)))
    y0 = max(0, min(h - 2, int(fy)))
    ux = max(0.0, min(1.0, fx - x0))
    uy = max(0.0, min(1.0, fy - y0))

    def px_elev(px, py):
        i = (py * w + px) * bpp
        return (buf[i] * 256.0 + buf[i + 1] + buf[i + 2] / 256.0) - 32768.0

    e00 = px_elev(x0, y0)
    e10 = px_elev(x0 + 1, y0)
    e01 = px_elev(x0, y0 + 1)
    e11 = px_elev(x0 + 1, y0 + 1)
    return (e00 * (1 - ux) + e10 * ux) * (1 - uy) + (e01 * (1 - ux) + e11 * ux) * uy


# --- Exact 2D Computational Geometry for Strict Corridor Exclusion ---
def point_to_segment_dist(px, pz, ax, az, bx, bz):
    vx, vz = bx - ax, bz - az
    l2 = vx * vx + vz * vz
    if l2 < 1e-9:
        return math.hypot(px - ax, pz - az)
    t = max(0.0, min(1.0, ((px - ax) * vx + (pz - az) * vz) / l2))
    return math.hypot(px - (ax + t * vx), pz - (az + t * vz))


def segments_intersect(ax, az, bx, bz, cx, cz, dx, dz):
    def orient(p1x, p1z, p2x, p2z, p3x, p3z):
        return (p2x - p1x) * (p3z - p1z) - (p2z - p1z) * (p3x - p1x)
    o1 = orient(ax, az, bx, bz, cx, cz)
    o2 = orient(ax, az, bx, bz, dx, dz)
    o3 = orient(cx, cz, dx, dz, ax, az)
    o4 = orient(cx, cz, dx, dz, bx, bz)
    return (o1 * o2 < 0.0) and (o3 * o4 < 0.0)


def segment_to_segment_dist(ax, az, bx, bz, cx, cz, dx, dz):
    if segments_intersect(ax, az, bx, bz, cx, cz, dx, dz):
        return 0.0
    return min(
        point_to_segment_dist(ax, az, cx, cz, dx, dz),
        point_to_segment_dist(bx, bz, cx, cz, dx, dz),
        point_to_segment_dist(cx, cz, ax, az, bx, bz),
        point_to_segment_dist(dx, dz, ax, az, bx, bz),
    )


def point_in_polygon(px, pz, poly):
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if ((zi > pz) != (zj > pz)) and (px < (xj - xi) * (pz - zi) / (zj - zi + 1e-12) + xi):
            inside = not inside
        j = i
    return inside


def polygon_min_dist_to_polyline(poly, seg_list):
    """Exact minimum Euclidean distance between a closed polygon (vertices+edges+interior) and a polyline."""
    best = 1e12
    n = len(poly)
    for sx0, sz0, sx1, sz1 in seg_list:
        # Check if segment midpoint or endpoints lie inside polygon
        if point_in_polygon(sx0, sz0, poly) or point_in_polygon(sx1, sz1, poly) or point_in_polygon((sx0 + sx1) * 0.5, (sz0 + sz1) * 0.5, poly):
            return 0.0
        for i in range(n):
            p0 = poly[i]
            p1 = poly[(i + 1) % n]
            d = segment_to_segment_dist(p0[0], p0[1], p1[0], p1[1], sx0, sz0, sx1, sz1)
            if d < best:
                best = d
                if best <= 0.001:
                    return 0.0
    return best


def signed_polygon_area(poly):
    a = 0.0
    n = len(poly)
    for i in range(n):
        x0, z0 = poly[i]
        x1, z1 = poly[(i + 1) % n]
        a += x0 * z1 - x1 * z0
    return a * 0.5


def simplify_polygon(poly, tol=0.35):
    """Clean duplicate vertices and nearly-collinear points while keeping true OSM footprint shape."""
    cleaned = []
    for p in poly:
        if not cleaned or math.hypot(p[0] - cleaned[-1][0], p[1] - cleaned[-1][1]) > 0.25:
            cleaned.append(p)
    if len(cleaned) >= 2 and math.hypot(cleaned[0][0] - cleaned[-1][0], cleaned[0][1] - cleaned[-1][1]) <= 0.25:
        cleaned.pop()
    if len(cleaned) < 3:
        return []
    # Ensure consistent winding (CCW in XZ -> positive signed area)
    if signed_polygon_area(cleaned) < 0:
        cleaned.reverse()
    return [(round(p[0], 2), round(p[1], 2)) for p in cleaned]


def fetch_overpass_segment1(bbox):
    s, w, n, e = bbox
    q = f"""
[out:json][timeout:45];
(
  way["building"]({s},{w},{n},{e});
  way["highway"~"^(trunk|primary|secondary|tertiary|unclassified|residential)$"]({s},{w},{n},{e});
  way["landuse"]({s},{w},{n},{e});
  node["name"]({s},{w},{n},{e});
  way["name"]["amenity"]({s},{w},{n},{e});
  way["name"]["shop"]({s},{w},{n},{e});
);
out center tags geom;
"""
    req = urllib.request.Request(
        "https://overpass.openstreetmap.fr/api/interpreter",
        data=("data=" + urllib.parse.quote(q)).encode(),
        headers={"User-Agent": "YemenDrivePhase1/1.0"},
    )
    with urllib.request.urlopen(req, timeout=50) as r:
        return json.loads(r.read().decode()).get("elements", [])


def main():
    road_xz, total_m = fetch_osrm_segment1()

    # Sample & smooth elevations along Segment 1 highway
    road_elevs = [sample_dem_bilinear(*xz_to_latlon(x, z)) for x, z in road_xz]
    for _ in range(8):
        sm = [road_elevs[0]]
        for i in range(1, len(road_elevs) - 1):
            sm.append(0.25 * road_elevs[i - 1] + 0.5 * road_elevs[i] + 0.25 * road_elevs[i + 1])
        sm.append(road_elevs[-1])
        road_elevs = sm

    base_alt = road_elevs[0]
    road_points = [
        {"x": round(road_xz[i][0], 2), "y": round(road_elevs[i] - base_alt, 2), "z": round(road_xz[i][1], 2)}
        for i in range(len(road_xz))
    ]
    main_segs = [
        (road_xz[i][0], road_xz[i][1], road_xz[i + 1][0], road_xz[i + 1][1])
        for i in range(len(road_xz) - 1)
    ]

    # Compute exact lat/lon bbox around Segment 1 + 260m corridor margin
    xs = [p[0] for p in road_xz]
    zs = [p[1] for p in road_xz]
    min_rx, max_rx = min(xs), max(xs)
    min_rz, max_rz = min(zs), max(zs)

    lat_s, lon_w = xz_to_latlon(min_rx - 260.0, max_rz + 260.0)
    lat_n, lon_e = xz_to_latlon(max_rx + 260.0, min_rz - 260.0)
    print(f"Querying Overpass for Segment 1 bbox: ({lat_s:.5f}, {lon_w:.5f}, {lat_n:.5f}, {lon_e:.5f})")
    elems = fetch_overpass_segment1((lat_s, lon_w, lat_n, lon_e))
    print(f"Fetched {len(elems)} raw OSM elements")

    # 1. Build High-Resolution 251x251 Flattened Terrain DEM (~15m-18m spacing across city + Jabal Ba'dan!)
    margin = 550.0
    t_min_x, t_max_x = min_rx - margin, max_rx + margin
    t_min_z, t_max_z = min_rz - margin, max_rz + margin
    grid_size = 251
    print(f"Terrain span: {t_max_x - t_min_x:.0f}m x {t_max_z - t_min_z:.0f}m -> cell ~{(t_max_x-t_min_x)/(grid_size-1):.1f}m x {(t_max_z-t_min_z)/(grid_size-1):.1f}m")

    heights = []
    for iz in range(grid_size):
        wz = t_min_z + (t_max_z - t_min_z) * (iz / (grid_size - 1))
        for ix in range(grid_size):
            wx = t_min_x + (t_max_x - t_min_x) * (ix / (grid_size - 1))
            heights.append(sample_dem_bilinear(*xz_to_latlon(wx, wz)) - base_alt)

    # Flatten road corridor smoothly with hairpin-safe radius (16m flat shelf, ramp to 44m)
    # Inside asphalt (±6.2m) dip gently by -0.22m so terrain never pokes through road
    cell_sz = 100.0
    r_buckets = {}
    for i in range(len(road_points)):
        p = road_points[i]
        r_buckets.setdefault((int(math.floor(p["x"] / cell_sz)), int(math.floor(p["z"] / cell_sz))), []).append((p["x"], p["y"], p["z"], i))

    urban_mask = bytearray(grid_size * grid_size)
    for iz in range(grid_size):
        wz = t_min_z + (t_max_z - t_min_z) * (iz / (grid_size - 1))
        cbz = int(math.floor(wz / cell_sz))
        for ix in range(grid_size):
            wx = t_min_x + (t_max_x - t_min_x) * (ix / (grid_size - 1))
            cbx = int(math.floor(wx / cell_sz))
            best_d2 = 95.0 * 95.0
            best_y = None
            best_ri = 999999
            for dz in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    for rx, ry, rz, ri in r_buckets.get((cbx + dx, cbz + dz), ()):
                        d2 = (wx - rx) ** 2 + (wz - rz) ** 2
                        if d2 < best_d2:
                            best_d2 = d2
                            best_y = ry
                            best_ri = ri
            idx = iz * grid_size + ix
            if best_y is not None:
                dist = math.sqrt(best_d2)
                if dist < 16.0:
                    dip = -0.22 if dist < 6.5 else -0.05
                    heights[idx] = best_y + dip
                elif dist < 44.0:
                    t = (dist - 16.0) / (44.0 - 16.0)
                    t = t * t * (3.0 - 2.0 * t)
                    heights[idx] = (best_y - 0.05) * (1.0 - t) + heights[idx] * t
                # Urban dusty stone ground ONLY in Ibb city (Al-Muwassalat -> Al-Majd -> Al-Jawri, ri < 310)
                # Above 3.1km (Tal'at Ba'dan / Al-Naqil / Al-Maydan), keep green terraced Yemeni mountains!
                if best_ri < 310 and dist < 95.0:
                    urban_mask[idx] = 1
                elif dist < 14.0:
                    urban_mask[idx] = 1

    def sample_flattened_terrain(wx, wz):
        u = max(0.0, min(1.0, (wx - t_min_x) / max(1.0, t_max_x - t_min_x))) * (grid_size - 1)
        v = max(0.0, min(1.0, (wz - t_min_z) / max(1.0, t_max_z - t_min_z))) * (grid_size - 1)
        x0 = min(grid_size - 2, int(math.floor(u)))
        z0 = min(grid_size - 2, int(math.floor(v)))
        fx = u - x0
        fz = v - z0
        h00 = heights[z0 * grid_size + x0]
        h10 = heights[z0 * grid_size + x0 + 1]
        h01 = heights[(z0 + 1) * grid_size + x0]
        h11 = heights[(z0 + 1) * grid_size + x0 + 1]
        return (h00 * (1 - fx) + h10 * fx) * (1 - fz) + (h01 * (1 - fx) + h11 * fx) * fz

    # 2. Extract Real OSM Side Streets branching off the main corridor
    side_streets = []
    side_segs_all = []
    for el in elems:
        tags = el.get("tags", {})
        hw = tags.get("highway", "")
        if hw in ("trunk", "primary", "secondary", "tertiary", "unclassified", "residential") and el.get("geometry"):
            pts = [latlon_to_xz(g["lat"], g["lon"]) for g in el["geometry"]]
            if len(pts) < 2:
                continue
            # Keep road segments within 170m of main highway, excluding segments overlapping the main highway centerline itself
            clipped_pts = []
            for px, pz in pts:
                d_main = min(point_to_segment_dist(px, pz, *ms) for ms in main_segs)
                if d_main <= 165.0:
                    clipped_pts.append((px, pz, d_main))
            if len(clipped_pts) >= 2:
                # Skip ways that are purely the main highway itself (avg dist < 5m)
                avg_d = sum(p[2] for p in clipped_pts) / len(clipped_pts)
                if avg_d < 5.2:
                    continue
                s_pts = [
                    {"x": round(p[0], 2), "y": round(sample_flattened_terrain(p[0], p[1]) + 0.14, 2), "z": round(p[1], 2)}
                    for p in clipped_pts
                ]
                width_m = 7.4 if hw in ("trunk", "primary", "secondary") else 5.8
                side_streets.append({
                    "id": el["id"], "highway": hw, "name": tags.get("name", ""), "width": width_m, "points": s_pts
                })
                for k in range(len(clipped_pts) - 1):
                    side_segs_all.append((clipped_pts[k][0], clipped_pts[k][1], clipped_pts[k + 1][0], clipped_pts[k + 1][1]))

    print(f"Extracted {len(side_streets)} real OSM side streets ({len(side_segs_all)} segments)")

    # 3. Extract Real OSM Landuse polygons (for metadata & urban density classification)
    landuses = []
    for el in elems:
        tags = el.get("tags", {})
        lu = tags.get("landuse", "")
        if lu and el.get("geometry") and len(el["geometry"]) >= 3:
            pts = simplify_polygon([latlon_to_xz(g["lat"], g["lon"]) for g in el["geometry"]])
            if len(pts) >= 3:
                landuses.append({"landuse": lu, "name": tags.get("name", ""), "poly": [[p[0], p[1]] for p in pts]})

    # 4. Extract Real OSM Building Footprint Polygons + STRICT Road Corridor Exclusion!
    raw_building_count = 0
    outside_corridor_count = 0
    removed_main_road = 0
    removed_side_road = 0
    removed_degenerate = 0
    kept_buildings = []
    removed_samples = []

    # Bucket side street segments for fast O(1) polygon checks
    side_buckets = {}
    for seg in side_segs_all:
        mx, mz = (seg[0] + seg[2]) * 0.5, (seg[1] + seg[3]) * 0.5
        side_buckets.setdefault((int(math.floor(mx / 100.0)), int(math.floor(mz / 100.0))), []).append(seg)

    main_buckets = {}
    for seg in main_segs:
        mx, mz = (seg[0] + seg[2]) * 0.5, (seg[1] + seg[3]) * 0.5
        main_buckets.setdefault((int(math.floor(mx / 100.0)), int(math.floor(mz / 100.0))), []).append(seg)

    for el in elems:
        tags = el.get("tags", {})
        if not tags.get("building") or not el.get("geometry"):
            continue
        raw_building_count += 1
        pts_raw = [latlon_to_xz(g["lat"], g["lon"]) for g in el["geometry"]]
        poly = simplify_polygon(pts_raw)
        if len(poly) < 3 or abs(signed_polygon_area(poly)) < 10.0:
            removed_degenerate += 1
            continue

        cx = sum(p[0] for p in poly) / len(poly)
        cz = sum(p[1] for p in poly) / len(poly)
        bx, bz = int(math.floor(cx / 100.0)), int(math.floor(cz / 100.0))

        # Gather nearby main road segments
        near_main = []
        for dz in (-1, 0, 1):
            for dx in (-1, 0, 1):
                near_main.extend(main_buckets.get((bx + dx, bz + dz), ()))
        if not near_main:
            outside_corridor_count += 1
            continue

        d_main = polygon_min_dist_to_polyline(poly, near_main)
        if d_main > 165.0:
            outside_corridor_count += 1
            continue

        # STRICT PHASE 2 GATE: Any building polygon whose vertex, edge, or interior enters MAIN_EXCLUSION_M (9.8m) is REMOVED!
        if d_main < MAIN_EXCLUSION_M:
            removed_main_road += 1
            if len(removed_samples) < 12:
                removed_samples.append({"osm_id": el["id"], "reason": "main_road_corridor", "min_dist_m": round(d_main, 2)})
            continue

        # Also check side-street exclusion (4.6m from side road centerlines)
        near_side = []
        for dz in (-1, 0, 1):
            for dx in (-1, 0, 1):
                near_side.extend(side_buckets.get((bx + dx, bz + dz), ()))
        if near_side:
            d_side = polygon_min_dist_to_polyline(poly, near_side)
            if d_side < SIDE_ROAD_EXCLUSION_M:
                removed_side_road += 1
                continue

        # Compute exact min/max ground height under EVERY vertex of this polygon -> Stone Foundation Plinth (zero float/sink!)
        v_heights = [sample_flattened_terrain(px, pz) for px, pz in poly]
        min_gy = min(v_heights)
        max_gy = max(v_heights)

        levels = 0
        try:
            levels = int(float(tags.get("building:levels", 0)))
        except Exception:
            levels = 0
        if levels <= 0:
            levels = 3 + (el["id"] % 3) if d_main < 45.0 else 2 + (el["id"] % 3)
        height_m = round(levels * 3.3 + 1.0, 1)

        btype = "shop" if d_main < 28.0 else "house"
        if tags.get("amenity") == "place_of_worship" or tags.get("building") == "mosque":
            btype = "mosque"
        elif tags.get("amenity") in ("hospital", "clinic"):
            btype = "hospital"

        # Palette index for authentic Ibb Yemen stone/concrete diversity (ochre limestone, warm cream, light basalt, concrete)
        style_idx = el["id"] % 4

        kept_buildings.append({
            "id": el["id"],
            "poly": [[p[0], p[1]] for p in poly],
            "minY": round(min_gy, 2),
            "maxY": round(max_gy, 2),
            "h": height_m,
            "k": btype,
            "s": style_idx,
            "rd": round(d_main, 2),
        })

    # 5. Extract Real Named POIs along Segment 1 (exact Arabic names from OSM!)
    pois = []
    seen_pois = set()
    for el in elems:
        tags = el.get("tags", {})
        nm = tags.get("name", "").strip()
        if not nm:
            continue
        la = el.get("lat") or el.get("center", {}).get("lat")
        lo = el.get("lon") or el.get("center", {}).get("lon")
        if la is None or lo is None:
            continue
        px, pz = latlon_to_xz(la, lo)
        d_main = min(point_to_segment_dist(px, pz, *ms) for ms in main_segs)
        if d_main > 85.0:
            continue
        key = (nm, round(px, 0), round(pz, 0))
        if key in seen_pois:
            continue
        seen_pois.add(key)
        kind = tags.get("amenity") or tags.get("shop") or tags.get("tourism") or tags.get("healthcare") or tags.get("place") or "landmark"
        # Find nearest road index
        best_ri = 0
        best_d2 = 1e18
        for i, (rx, rz) in enumerate(road_xz):
            d2 = (px - rx) ** 2 + (pz - rz) ** 2
            if d2 < best_d2:
                best_d2 = d2
                best_ri = i
        pois.append({
            "id": el["id"],
            "name": nm,
            "kind": kind,
            "x": round(px, 2),
            "y": round(sample_flattened_terrain(px, pz), 2),
            "z": round(pz, 2),
            "ri": best_ri,
            "rd": round(d_main, 2),
        })

    # Fixed 4 verification checkpoints along Segment 1 (for consistent Phase 1-5 screenshot comparisons!)
    def nearest_ri(lat, lon):
        tx, tz = latlon_to_xz(lat, lon)
        bi, bd = 0, 1e18
        for i, (rx, rz) in enumerate(road_xz):
            d = (rx - tx) ** 2 + (rz - tz) ** 2
            if d < bd:
                bd = d
                bi = i
        return bi

    n_rp = len(road_points)
    ri_majd = nearest_ri(MAJD_LAT, MAJD_LON)
    ri_naqil = nearest_ri(NAQIL_LAT, NAQIL_LON)
    checkpoints = [
        {"id": "cp1_almuwassalat", "name": "1. مثلث المواصلات (بداية المسار)", "index": 3},
        {"id": "cp2_almajd", "name": "2. جولة المجد ومستشفى المجد", "index": ri_majd},
        {"id": "cp3_ras_alnaqil", "name": "3. طلعة بعدان ورأس النقيل", "index": ri_naqil},
        {"id": "cp4_almaydan", "name": "4. الميدان - بعدان (نهاية المقطع 1)", "index": n_rp - 8},
    ]

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    dataset = {
        "meta": {
            "routeName": "مثلث المواصلات ← جولة المجد ← طلعة بعدان والنقيل ← الميدان (8.91 كم)",
            "fullRoutePlan": "مثلث المواصلات ← جولة المجد ← طلعة بعدان والنقيل ← الميدان ← طبيع ← سوق نجد العقماء ← الضوج (سارات) ← شوط الفرس (32.88 كم)",
            "source": "OpenStreetMap (Overpass API) + OSRM + Mapzen Terrarium DEM (Zoom 13)",
            "license": "OpenStreetMap data © OpenStreetMap contributors, ODbL 1.0 (https://www.openstreetmap.org/copyright)",
            "extractedAtUTC": now_iso,
            "originLat": START_LAT,
            "originLon": START_LON,
            "endLat": MAYDAN_LAT,
            "endLon": MAYDAN_LON,
            "baseAltitudeMeters": round(base_alt, 1),
            "totalDistanceMeters": round(total_m, 1),
            "mainExclusionMeters": MAIN_EXCLUSION_M,
            "sideExclusionMeters": SIDE_ROAD_EXCLUSION_M,
        },
        "checkpoints": checkpoints,
        "terrain": {
            "gridSize": grid_size,
            "minX": round(t_min_x, 1),
            "maxX": round(t_max_x, 1),
            "minZ": round(t_min_z, 1),
            "maxZ": round(t_max_z, 1),
            "cellSizeX": round((t_max_x - t_min_x) / (grid_size - 1), 1),
            "cellSizeZ": round((t_max_z - t_min_z) / (grid_size - 1), 1),
            "heights": [round(h, 2) for h in heights],
            "urbanMask": list(urban_mask),
        },
        "road": road_points,
        "sideStreets": side_streets,
        "buildings": kept_buildings,
        "pois": pois,
        "landuses": landuses,
    }

    os.makedirs("data", exist_ok=True)
    with open(OUT_DATA, "w", encoding="utf-8") as f:
        json.dump(dataset, f, ensure_ascii=False, separators=(",", ":"))

    report = {
        "extractedAtUTC": now_iso,
        "license": dataset["meta"]["license"],
        "segmentLengthMeters": round(total_m, 1),
        "mainRoadExclusionHalfWidthMeters": MAIN_EXCLUSION_M,
        "sideRoadExclusionHalfWidthMeters": SIDE_ROAD_EXCLUSION_M,
        "terrainGrid": f"{grid_size}x{grid_size}",
        "terrainCellMeters": f"{dataset['terrain']['cellSizeX']}m x {dataset['terrain']['cellSizeZ']}m",
        "rawOsmBuildingsInBbox": raw_building_count,
        "buildingsOutside165mCorridor": outside_corridor_count,
        "buildingsRemovedDegenerate": removed_degenerate,
        "buildingsRemovedMainRoadOverlap": removed_main_road,
        "buildingsRemovedSideRoadOverlap": removed_side_road,
        "buildingsKeptCleanPolygons": len(kept_buildings),
        "sideStreetsExtracted": len(side_streets),
        "namedPoisExtracted": len(pois),
        "landusePolygonsExtracted": len(landuses),
        "minKeptBuildingDistToMainRoadMeters": round(min((b["rd"] for b in kept_buildings), default=0.0), 2),
        "removedSamples": removed_samples,
    }
    with open(OUT_REPORT, "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)

    print("\n=== PHASE 1 EXTRACTION & CORRIDOR EXCLUSION SUMMARY ===")
    for k, v in report.items():
        if k != "removedSamples":
            print(f"  {k}: {v}")
    print(f"Saved {OUT_DATA} ({os.path.getsize(OUT_DATA)/1024:.1f} KB)")


if __name__ == "__main__":
    main()
