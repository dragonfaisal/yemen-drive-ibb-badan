#!/usr/bin/env python3
"""
Bakes REAL satellite-observed green agricultural fields / highland meadows directly from
Esri World Imagery (Zoom 17) into data/proof_almuwassalat_almajd.json terrain.urbanMask:
  - bit 0 (1): Urban / built-up / dirt ground
  - bit 1 (2): REAL satellite-verified green farmland / orchard (مزارع إب الخضراء)
This eliminates invented brown dirt over the lush emerald fields between CP2, CP3 & Al-Majd!
"""
import io
import json
import math
import urllib.request
from pathlib import Path
from PIL import Image

START_LAT, START_LON = 13.950788, 44.176117
M_LAT = 111320.0
M_LON = 111320.0 * math.cos(math.radians(START_LAT))


def xz_to_latlon(x, z):
    return START_LAT - z / M_LAT, START_LON + x / M_LON


def latlon_to_tile_xy(lat, lon, zoom):
    n = 2.0 ** zoom
    lat_rad = math.radians(lat)
    tx = (lon + 180.0) / 360.0 * n
    ty = (1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n
    return tx, ty


def fetch_tile(zoom, tx, ty, cache):
    key = (zoom, tx, ty)
    if key not in cache:
        url = f"https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{zoom}/{ty}/{tx}"
        req = urllib.request.Request(url, headers={"User-Agent": "YemenDriveRealPipeline/1.0"})
        with urllib.request.urlopen(req, timeout=15) as r:
            cache[key] = Image.open(io.BytesIO(r.read())).convert("RGB")
    return cache[key]


def main():
    p = Path("data/proof_almuwassalat_almajd.json")
    d = json.loads(p.read_text(encoding="utf-8"))
    t = d["terrain"]
    gs = int(t["gridSize"])
    min_x, max_x = float(t["minX"]), float(t["maxX"])
    min_z, max_z = float(t["minZ"]), float(t["maxZ"])
    umask = list(t["urbanMask"])
    road = d["road"]

    # Zoom 16 (~2.3m/px) covers the entire 181x181 terrain grid cleanly in ~20 fast tiles
    zoom = 16
    tile_cache = {}
    green_cells = 0
    urban_cells = 0

    for iz in range(gs):
        wz = min_z + (max_z - min_z) * (iz / (gs - 1))
        for ix in range(gs):
            wx = min_x + (max_x - min_x) * (ix / (gs - 1))
            lat, lon = xz_to_latlon(wx, wz)
            fx, fy = latlon_to_tile_xy(lat, lon, zoom)
            tx, ty = int(fx), int(fy)
            im = fetch_tile(zoom, tx, ty, tile_cache)
            px = min(255, max(0, int((fx - tx) * 256)))
            py = min(255, max(0, int((fy - ty) * 256)))
            # 3x3 average for clean noise-free greenness detection
            sr = sg = sb = cnt = 0
            for oy in (-1, 0, 1):
                for ox in (-1, 0, 1):
                    cx = min(255, max(0, px + ox))
                    cy = min(255, max(0, py + oy))
                    r, g, b = im.getpixel((cx, cy))
                    sr += r; sg += g; sb += b; cnt += 1
            r = sr / cnt; g = sg / cnt; b = sb / cnt
            exg = (2.0 * g - r - b)
            is_green = (exg > 16.0 and g > r + 5.0 and g > b + 10.0 and g > 48.0)

            idx = iz * gs + ix
            orig_urban = (umask[idx] & 1) != 0
            if is_green:
                # Real satellite-confirmed green agricultural field / meadow!
                umask[idx] = 2
                green_cells += 1
            else:
                umask[idx] = 1 if orig_urban else 0
                if orig_urban:
                    urban_cells += 1

    # Keep immediate road asphalt + 10m sidewalk strip urban/paved (no grass poking through sidewalks!)
    dx_g = (max_x - min_x) / (gs - 1)
    dz_g = (max_z - min_z) / (gs - 1)
    for rp in road:
        rx, rz = rp["x"], rp["z"]
        hw = float(rp.get("w", 7.82)) + 4.0
        ix0 = max(0, int((rx - hw - min_x) / dx_g))
        ix1 = min(gs - 1, int((rx + hw - min_x) / dx_g) + 1)
        iz0 = max(0, int((rz - hw - min_z) / dz_g))
        iz1 = min(gs - 1, int((rz + hw - min_z) / dz_g) + 1)
        for iz in range(iz0, iz1 + 1):
            wz = min_z + iz * dz_g
            for ix in range(ix0, ix1 + 1):
                wx = min_x + ix * dx_g
                if math.hypot(wx - rx, wz - rz) <= hw:
                    umask[iz * gs + ix] = 1

    t["urbanMask"] = umask
    d["meta"]["satelliteVegetationBaked"] = True
    d["meta"]["satelliteGreenCells"] = green_cells
    d["meta"]["satelliteUrbanCells"] = urban_cells
    p.write_text(json.dumps(d, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"[SAT LANDUSE] Baked Esri Z16 real vegetation mask ({len(tile_cache)} tiles): green={green_cells} ({green_cells*100.0/(gs*gs):.1f}%), urban={urban_cells}")


if __name__ == "__main__":
    main()
