#!/usr/bin/env python3
"""
Builds the focused Short Proof Corridor dataset:
  مثلث المواصلات ← تقاطع المجد الرباعي ← بداية طلعة بعدان (1.66 km)
Directly derived from real OpenStreetMap + OSRM + DEM data in seg1_almuwassalat_almaydan.json.
Trims terrain cleanly around the proof corridor (+950m scenic mountain backdrop margin)
so Jabal Ba'dan towers authentically behind Al-Majd while cutting terrain mesh size by >60%
for locked 60-120 FPS on Android mobile.
"""
import json
import math
from pathlib import Path

SRC = Path("data/seg1_almuwassalat_almaydan.json")
DST = Path("data/proof_almuwassalat_almajd.json")

ROAD_END_IDX = 420  # 421 points (~1.66 km: Al-Muwassalat -> Al-Majd 4-Way -> Lower Tal'at Ba'dan)


def sample_bilinear(heights, gs, min_x, max_x, min_z, max_z, wx, wz):
    u = max(0.0, min(1.0, (wx - min_x) / max(1.0, max_x - min_x))) * (gs - 1)
    v = max(0.0, min(1.0, (wz - min_z) / max(1.0, max_z - min_z))) * (gs - 1)
    x0 = min(gs - 2, int(math.floor(u)))
    z0 = min(gs - 2, int(math.floor(v)))
    fx = u - x0
    fz = v - z0
    h00 = heights[z0 * gs + x0]
    h10 = heights[z0 * gs + x0 + 1]
    h01 = heights[(z0 + 1) * gs + x0]
    h11 = heights[(z0 + 1) * gs + x0 + 1]
    return (h00 * (1 - fx) + h10 * fx) * (1 - fz) + (h01 * (1 - fx) + h11 * fx) * fz


def sample_urban(mask, gs, min_x, max_x, min_z, max_z, wx, wz):
    u = max(0.0, min(1.0, (wx - min_x) / max(1.0, max_x - min_x))) * (gs - 1)
    v = max(0.0, min(1.0, (wz - min_z) / max(1.0, max_z - min_z))) * (gs - 1)
    ix = min(gs - 1, max(0, int(round(u))))
    iz = min(gs - 1, max(0, int(round(v))))
    return mask[iz * gs + ix]


def main():
    d = json.loads(SRC.read_text(encoding="utf-8"))
    road = d["road"][: ROAD_END_IDX + 1]
    branches = d.get("almajdBranches", {})

    # Compute exact cumulative length and max longitudinal grade
    total_dist = 0.0
    max_grade_pct = 0.0
    max_step_y = 0.0
    for i in range(1, len(road)):
        dx = road[i]["x"] - road[i - 1]["x"]
        dy = road[i]["y"] - road[i - 1]["y"]
        dz = road[i]["z"] - road[i - 1]["z"]
        horiz = math.hypot(dx, dz)
        seg_l = math.sqrt(dx * dx + dy * dy + dz * dz)
        total_dist += seg_l
        if horiz > 0.1:
            g = abs(dy) / horiz * 100.0
            if g > max_grade_pct:
                max_grade_pct = g
        if abs(dy) > max_step_y:
            max_step_y = abs(dy)

    # Bounding box for buildings (road + Al-Majd cross arms + 240m urban buffer)
    xs = [p["x"] for p in road]
    zs = [p["z"] for p in road]
    for arr in branches.values():
        xs.extend(p["x"] for p in arr)
        zs.extend(p["z"] for p in arr)

    bmin_x, bmax_x = min(xs) - 240.0, max(xs) + 240.0
    bmin_z, bmax_z = min(zs) - 240.0, max(zs) + 240.0

    # Keep buildings inside proof corridor, re-chunked into 350m streaming chunks
    kept_buildings = []
    for b in d["buildings"]:
        poly = b["poly"]
        cx = sum(pt[0] for pt in poly) / len(poly)
        cz = sum(pt[1] for pt in poly) / len(poly)
        if bmin_x <= cx <= bmax_x and bmin_z <= cz <= bmax_z:
            # Find nearest road index in proof corridor
            best_i = 0
            best_d2 = 1e18
            for i in range(0, len(road), 2):
                d2 = (road[i]["x"] - cx) ** 2 + (road[i]["z"] - cz) ** 2
                if d2 < best_d2:
                    best_d2 = d2
                    best_i = i
            nb = dict(b)
            nb["ch"] = int((best_i * 4.0) / 350.0)
            kept_buildings.append(nb)

    # Keep side streets inside proof corridor
    kept_sides = []
    for ss in d.get("sideStreets", []):
        pts = ss.get("points", [])
        if any(bmin_x <= p["x"] <= bmax_x and bmin_z <= p["z"] <= bmax_z for p in pts):
            kept_sides.append(ss)

    # Keep real POIs along proof corridor (filter out old "جولة المجد" label since it is a 4-way junction!)
    kept_pois = []
    for p in d.get("pois", []):
        if p["ri"] <= ROAD_END_IDX:
            if "جولة المجد" in p["name"]:
                continue
            np = dict(p)
            np["ch"] = int((p["ri"] * 4.0) / 350.0)
            kept_pois.append(np)

    # Crop and resample terrain to crisp 181x181 grid covering corridor + 850m Jabal Ba'dan scenic backdrop
    src_t = d["terrain"]
    s_gs = int(src_t["gridSize"])
    s_minx, s_maxx = float(src_t["minX"]), float(src_t["maxX"])
    s_minz, s_maxz = float(src_t["minZ"]), float(src_t["maxZ"])
    s_h = src_t["heights"]
    s_u = src_t.get("urbanMask", [0] * len(s_h))

    t_minx = max(s_minx, min(xs) - 700.0)
    t_maxx = min(s_maxx, max(xs) + 950.0)
    t_minz = max(s_minz, min(zs) - 950.0)
    t_maxz = min(s_maxz, max(zs) + 650.0)

    new_gs = 181
    new_h = []
    new_u = []
    for iz in range(new_gs):
        wz = t_minz + (t_maxz - t_minz) * (iz / (new_gs - 1))
        for ix in range(new_gs):
            wx = t_minx + (t_maxx - t_minx) * (ix / (new_gs - 1))
            h_val = sample_bilinear(s_h, s_gs, s_minx, s_maxx, s_minz, s_maxz, wx, wz)
            u_val = sample_urban(s_u, s_gs, s_minx, s_maxx, s_minz, s_maxz, wx, wz)
            new_h.append(round(h_val, 3))
            new_u.append(int(u_val))

    # Guarantee zero terrain pokes under proof road & Al-Majd branches after resampling
    dx_g = (t_maxx - t_minx) / (new_gs - 1)
    dz_g = (t_maxz - t_minz) / (new_gs - 1)
    for rp in road:
        rx, ry, rz = rp["x"], rp["y"], rp["z"]
        hw = float(rp.get("w", 7.82)) + 2.8
        ix0 = max(0, int((rx - hw - t_minx) / dx_g))
        ix1 = min(new_gs - 1, int((rx + hw - t_minx) / dx_g) + 1)
        iz0 = max(0, int((rz - hw - t_minz) / dz_g))
        iz1 = min(new_gs - 1, int((rz + hw - t_minz) / dz_g) + 1)
        for iz in range(iz0, iz1 + 1):
            wz = t_minz + iz * dz_g
            for ix in range(ix0, ix1 + 1):
                wx = t_minx + ix * dx_g
                if math.hypot(wx - rx, wz - rz) <= hw:
                    idx_g = iz * new_gs + ix
                    if new_h[idx_g] > ry - 0.14:
                        new_h[idx_g] = round(ry - 0.14, 3)

    for arr in branches.values():
        for bp in arr:
            rx, ry, rz = bp["x"], bp["y"], bp["z"]
            hw = 9.5
            ix0 = max(0, int((rx - hw - t_minx) / dx_g))
            ix1 = min(new_gs - 1, int((rx + hw - t_minx) / dx_g) + 1)
            iz0 = max(0, int((rz - hw - t_minz) / dz_g))
            iz1 = min(new_gs - 1, int((rz + hw - t_minz) / dz_g) + 1)
            for iz in range(iz0, iz1 + 1):
                wz = t_minz + iz * dz_g
                for ix in range(ix0, ix1 + 1):
                    wx = t_minx + ix * dx_g
                    if math.hypot(wx - rx, wz - rz) <= hw:
                        idx_g = iz * new_gs + ix
                        if new_h[idx_g] > ry - 0.14:
                            new_h[idx_g] = round(ry - 0.14, 3)

    meta = dict(d["meta"])
    meta["routeName"] = "مقطع الإثبات: مثلث المواصلات ← تقاطع المجد الرباعي ← بداية طلعة بعدان (1.66 كم)"
    meta["totalDistanceMeters"] = round(total_dist, 1)
    meta["maxGradePercent"] = round(max_grade_pct, 2)
    meta["maxStepMeters"] = round(max_step_y, 3)
    meta["dualEndIndex"] = ROAD_END_IDX
    meta["waterfallIndex"] = -1
    meta["chunkLengthMeters"] = 350.0
    meta["chunkCount"] = int(total_dist / 350.0) + 1
    meta["buildingCount"] = len(kept_buildings)

    checkpoints = [
        {"id": "cp1_almuwassalat", "name": "1. مثلث المواصلات — بداية الشارع المزدوج", "index": 18},
        {"id": "cp2_mid_boulevard", "name": "2. شارع المواصلات المزدوج — وسط المقطع", "index": 120},
        {"id": "cp3_before_almajd", "name": "3. تقاطع المجد الرباعي (يمين مستشفى المجد • شمال ميتم)", "index": 229},
        {"id": "cp4_after_almajd", "name": "4. بداية طلعة بعدان المزدوجة (بعد تقاطع المجد)", "index": 269},
        {"id": "cp5_talat_badan_end", "name": "5. طلعة بعدان — نهاية مقطع الإثبات القصير (1.66 كم)", "index": 398},
    ]

    out = {
        "meta": meta,
        "checkpoints": checkpoints,
        "almajdBranches": branches,
        "terrain": {
            "gridSize": new_gs,
            "minX": round(t_minx, 2),
            "maxX": round(t_maxx, 2),
            "minZ": round(t_minz, 2),
            "maxZ": round(t_maxz, 2),
            "heights": new_h,
            "urbanMask": new_u,
        },
        "road": road,
        "sideStreets": kept_sides,
        "buildings": kept_buildings,
        "pois": kept_pois,
    }

    DST.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"[PROOF CORRIDOR] Built {DST} ({DST.stat().st_size / 1024:.1f} KB)")
    print(f"  Road points: {len(road)} | Length: {total_dist:.1f} m | Max Grade: {max_grade_pct:.2f}% | Max Step: {max_step_y:.3f} m")
    print(f"  Buildings: {len(kept_buildings)} | POIs: {len(kept_pois)} | SideStreets: {len(kept_sides)} | Terrain: {new_gs}x{new_gs}")


if __name__ == "__main__":
    main()
