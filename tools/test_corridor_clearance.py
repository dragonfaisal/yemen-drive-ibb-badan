#!/usr/bin/env python3
"""
Yemen Drive — Audited Engineering Quality Gate (Fails CI on ANY Violation!)
Verifies on the ACTUAL built dataset:
  1. Per-segment grade caps: Seg 1 <= 5.0%, Seg 2 <= 2.5%, Seg 3 <= 9.0%, Seg 4 <= 12.0%, Seg 5 <= 10.0% (0 violations!)
  2. ZERO real OSM building polygons intersect the variable-width road corridor, Al-Majd 4-way arms, or Al-Majd junction.
  3. ZERO terrain height vertices poke above the road surface (ZERO "جبل وسط الطريق").
"""

import json
import math
import sys

DATA_PATH = sys.argv[1] if len(sys.argv) > 1 else "data/seg1_almuwassalat_almaydan.json"
SUB_CAPS = {1: 5.0, 2: 2.5, 3: 9.0, 4: 12.0, 5: 10.0}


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


def main():
    with open(DATA_PATH, encoding="utf-8") as f:
        data = json.load(f)

    meta = data["meta"]
    seg1_excl = float(meta["seg1ExclusionMeters"])
    seg3_excl = float(meta["seg3ExclusionMeters"])
    mtn_excl = float(meta["mountainExclusionMeters"])
    jc = meta["junctionCenter"]
    jr = float(meta["junctionClearRadius"])
    road = data["road"]
    buildings = data["buildings"]

    # 1. Verify Per-Segment Grade Caps on ACTUAL Built Road Points
    grade_violations = []
    max_step = 0.0
    for i in range(len(road) - 1):
        ds = max(0.5, math.hypot(road[i + 1]["x"] - road[i]["x"], road[i + 1]["z"] - road[i]["z"]))
        dy = abs(road[i + 1]["y"] - road[i]["y"])
        max_step = max(max_step, dy)
        g_pct = dy / ds * 100.0
        sg = int(road[i]["sg"])
        cap = SUB_CAPS.get(sg, 12.0)
        if g_pct > cap + 0.05:
            grade_violations.append((i, sg, round(g_pct, 2), cap))

    # 2. Verify ALL Building Polygons Against Variable Corridor + Al-Majd 4-Way Junction
    segs = []
    for i in range(len(road) - 1):
        sg = int(road[i]["sg"])
        req = seg1_excl if sg == 1 else (seg3_excl if sg in (2, 3) else mtn_excl)
        segs.append((road[i]["x"], road[i]["z"], road[i + 1]["x"], road[i + 1]["z"], req))

    buckets = {}
    for seg in segs:
        mx, mz = (seg[0] + seg[2]) * 0.5, (seg[1] + seg[3]) * 0.5
        buckets.setdefault((int(math.floor(mx / 100.0)), int(math.floor(mz / 100.0))), []).append(seg)

    b_violations = []
    for b in buildings:
        poly = [(p[0], p[1]) for p in b["poly"]]
        if min(math.hypot(p[0] - jc[0], p[1] - jc[2]) for p in poly) < jr - 0.05:
            b_violations.append((b["id"], "almajd_junction_overlap"))
            continue
        cx = sum(p[0] for p in poly) / len(poly)
        cz = sum(p[1] for p in poly) / len(poly)
        bx, bz = int(math.floor(cx / 100.0)), int(math.floor(cz / 100.0))
        near = []
        for dz in (-1, 0, 1):
            for dx in (-1, 0, 1):
                near.extend(buckets.get((bx + dx, bz + dz), ()))
        for sx0, sz0, sx1, sz1, req in near:
            if point_in_polygon(sx0, sz0, poly) or point_in_polygon(sx1, sz1, poly):
                b_violations.append((b["id"], "road_inside_building"))
                break
            d = min(
                segment_to_segment_dist(poly[i][0], poly[i][1], poly[(i + 1) % len(poly)][0], poly[(i + 1) % len(poly)][1], sx0, sz0, sx1, sz1)
                for i in range(len(poly))
            )
            if d < req - 0.05:
                b_violations.append((b["id"], f"corridor_overlap ({d:.2f}m < {req:.2f}m)"))
                break

    # 3. Verify ZERO Terrain Poke-Through Above Asphalt AND ZERO Under-Road Fall-Through Voids in Urban/Al-Majd!
    t = data["terrain"]
    gs = int(t["gridSize"])
    heights = t["heights"]
    min_x, max_x = float(t["minX"]), float(t["maxX"])
    min_z, max_z = float(t["minZ"]), float(t["maxZ"])
    dual_end = int(meta.get("dualEndIndex", 609))
    poke_count = 0
    urban_void_count = 0
    max_urban_gap = 0.0
    for i in range(0, len(road), 2):
        rp = road[i]
        u = max(0.0, min(1.0, (rp["x"] - min_x) / (max_x - min_x))) * (gs - 1)
        v = max(0.0, min(1.0, (rp["z"] - min_z) / (max_z - min_z))) * (gs - 1)
        x0, z0 = min(gs - 2, int(u)), min(gs - 2, int(v))
        fx, fz = u - x0, v - z0
        th = (heights[z0 * gs + x0] * (1 - fx) + heights[z0 * gs + x0 + 1] * fx) * (1 - fz) + \
             (heights[(z0 + 1) * gs + x0] * (1 - fx) + heights[(z0 + 1) * gs + x0 + 1] * fx) * fz
        if th > rp["y"] + 0.10:
            poke_count += 1
        if i <= dual_end:
            gap = rp["y"] - th
            max_urban_gap = max(max_urban_gap, gap)
            if gap > 0.65:
                urban_void_count += 1

    # 4. Verify ZERO Self-Overlapping Road Knots (e.g., folded tiny OSM roundabouts!)
    knot_count = 0
    for i in range(len(road)):
        for j in range(i + 5, min(len(road), i + 25)):
            if math.hypot(road[i]["x"] - road[j]["x"], road[i]["z"] - road[j]["z"]) < 5.0:
                knot_count += 1
                break

    print(f"[QUALITY GATE] Checked {len(buildings)} OSM polygons across {len(segs)} spline segments (max step {max_step:.2f}m).")
    print(f"[QUALITY GATE] Grade violations: {len(grade_violations)} | Building overlaps: {len(b_violations)} | Terrain poke: {poke_count} | Urban under-road voids: {urban_void_count} (max gap {max_urban_gap:.2f}m) | Self-overlap knots: {knot_count}")

    if grade_violations:
        print(f"[QUALITY GATE FAILED] Grade cap violations: {grade_violations[:5]}")
        sys.exit(1)
    if b_violations:
        print(f"[QUALITY GATE FAILED] Building overlaps: {b_violations[:5]}")
        sys.exit(1)
    if poke_count > 0:
        print(f"[QUALITY GATE FAILED] {poke_count} terrain points poke above asphalt!")
        sys.exit(1)
    if urban_void_count > 0:
        print(f"[QUALITY GATE FAILED] {urban_void_count} urban road points have >0.65m under-road fall-through void!")
        sys.exit(1)
    if knot_count > 0:
        print(f"[QUALITY GATE FAILED] {knot_count} self-overlapping road knots detected!")
        sys.exit(1)

    print("[QUALITY GATE] PASSED 100% — 0 grade violations, 0 building overlaps, 0 terrain pokes, 0 under-road voids, 0 road knots!")


if __name__ == "__main__":
    main()
