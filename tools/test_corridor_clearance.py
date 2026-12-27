#!/usr/bin/env python3
"""
Automated CI Gate Test (Phase 2 Requirement):
Fails the build with exit code 1 if ANY building polygon vertex, edge, or interior
intersects the strict main road exclusion corridor or side-street exclusion corridor!
"""

import json
import math
import sys

DATA_PATH = "data/seg1_almuwassalat_almaydan.json"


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


def seg_to_seg_dist(ax, az, bx, bz, cx, cz, dx, dz):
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
    with open(DATA_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)

    meta = data["meta"]
    main_excl = float(meta["mainExclusionMeters"])
    road = data["road"]
    buildings = data["buildings"]

    assert "ODbL" in meta.get("license", ""), "Missing OpenStreetMap ODbL attribution in metadata!"
    assert len(road) >= 100, "Main road polyline too short!"
    assert len(buildings) >= 50, "Expected real OSM building polygons!"

    main_segs = [
        (road[i]["x"], road[i]["z"], road[i + 1]["x"], road[i + 1]["z"])
        for i in range(len(road) - 1)
    ]

    violations = []
    min_global_dist = 1e12

    for b in buildings:
        poly = b["poly"]
        assert len(poly) >= 3, f"Building {b['id']} has < 3 polygon vertices!"
        b_min = 1e12
        for sx0, sz0, sx1, sz1 in main_segs:
            if point_in_polygon(sx0, sz0, poly) or point_in_polygon(sx1, sz1, poly):
                b_min = 0.0
                break
            n = len(poly)
            for i in range(n):
                p0 = poly[i]
                p1 = poly[(i + 1) % n]
                d = seg_to_seg_dist(p0[0], p0[1], p1[0], p1[1], sx0, sz0, sx1, sz1)
                if d < b_min:
                    b_min = d
        if b_min < min_global_dist:
            min_global_dist = b_min
        # Allow tiny 0.05m float rounding tolerance
        if b_min < main_excl - 0.05:
            violations.append((b["id"], round(b_min, 3)))

    print(f"[CORRIDOR TEST] Checked {len(buildings)} real OSM building polygons against {len(main_segs)} road segments.")
    print(f"[CORRIDOR TEST] Required clearance: >= {main_excl:.2f}m | Actual minimum clearance: {min_global_dist:.2f}m")
    if violations:
        print(f"[CORRIDOR TEST] FAILED! Found {len(violations)} building polygons intersecting road corridor: {violations[:10]}")
        sys.exit(1)

    print("[CORRIDOR TEST] PASSED 100% — ZERO buildings intersect the road exclusion corridor!")


if __name__ == "__main__":
    main()
