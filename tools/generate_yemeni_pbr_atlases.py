#!/usr/bin/env python3
"""
Generate authentic Yemeni (Ibb & Ba'dan) 1024x1024 PBR Texture Atlases (Diffuse + Normal + Roughness)
composited directly over real CC0 Poly Haven stone, basalt, asphalt, and paving photographs.
Uses Pillow + HarfBuzz (raqm) + Cairo.ttf for crisp connected Arabic shopfront signage.
"""
import math
import pathlib
import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance, ImageChops

ROOT = pathlib.Path(__file__).resolve().parent.parent
PBR = ROOT / "assets" / "textures" / "pbr_yemen"
OUT = ROOT / "assets" / "textures" / "yemen_atlases"
OUT.mkdir(parents=True, exist_ok=True)
FONT_PATH = str(ROOT / "assets" / "fonts" / "Cairo.ttf")

SZ = 1024

def load_pbr(prefix: str, size: int = SZ):
    diff_p = PBR / f"{prefix}_diff.jpg"
    if not diff_p.exists() and prefix == "ibb_cream_stone":
        prefix = "ibb_yellow_stone"
        diff_p = PBR / f"{prefix}_diff.jpg"
    diff = Image.open(diff_p).convert("RGB").resize((size, size), Image.Resampling.LANCZOS)
    nor_p = PBR / f"{prefix}_nor.jpg"
    nor = Image.open(nor_p).convert("RGB").resize((size, size), Image.Resampling.LANCZOS) if nor_p.exists() else Image.new("RGB", (size, size), (128, 128, 255))
    rough_p = PBR / f"{prefix}_rough.jpg"
    rough = Image.open(rough_p).convert("L").resize((size, size), Image.Resampling.LANCZOS) if rough_p.exists() else Image.new("L", (size, size), 215)
    return diff, nor, rough

def tile_pbr(prefix: str, repeat: int = 2, size: int = SZ):
    s = size // repeat
    d0, n0, r0 = load_pbr(prefix, s)
    diff = Image.new("RGB", (size, size))
    nor = Image.new("RGB", (size, size))
    rough = Image.new("L", (size, size))
    for gy in range(repeat):
        for gx in range(repeat):
            diff.paste(d0, (gx * s, gy * s))
            nor.paste(n0, (gx * s, gy * s))
            rough.paste(r0, (gx * s, gy * s))
    return diff, nor, rough

def tint_rgb(img: Image.Image, mult, sat=1.0, bright=1.0):
    if sat != 1.0:
        img = ImageEnhance.Color(img).enhance(sat)
    if bright != 1.0:
        img = ImageEnhance.Brightness(img).enhance(bright)
    r, g, b = img.split()
    r = r.point(lambda v: max(0, min(255, int(v * mult[0]))))
    g = g.point(lambda v: max(0, min(255, int(v * mult[1]))))
    b = b.point(lambda v: max(0, min(255, int(v * mult[2]))))
    return Image.merge("RGB", (r, g, b))

def stamp_rect_normal(nor: Image.Image, box, depth=42, flat_center=True):
    """Add crisp 3D recessed bevel normal relief around box = (x0, y0, x1, y1)."""
    draw = ImageDraw.Draw(nor)
    x0, y0, x1, y1 = box
    if flat_center:
        draw.rectangle([x0, y0, x1, y1], fill=(128, 128, 255))
    bw = max(4, min(10, (x1 - x0) // 16))
    # Top edge faces down (-Y in OpenGL normal -> green lower), bottom faces up (green higher)
    draw.rectangle([x0, y0, x1, y0 + bw], fill=(128, max(20, 128 - depth), 220))
    draw.rectangle([x0, y1 - bw, x1, y1], fill=(128, min(240, 128 + depth), 220))
    draw.rectangle([x0, y0, x0 + bw, y1], fill=(min(240, 128 + depth), 128, 220))
    draw.rectangle([x1 - bw, y0, x1, y1], fill=(max(20, 128 - depth), 128, 220))

def draw_qamariya_window(dd: ImageDraw.ImageDraw, dn: ImageDraw.ImageDraw, dr: ImageDraw.ImageDraw,
                         nor_img: Image.Image, cx: int, y_top: int, w: int, h: int, style: str = "ibb"):
    """Draw authentic Yemeni arched Qamariya stained-glass fanlight + recessed timber window."""
    x0 = cx - w // 2
    x1 = cx + w // 2
    arch_h = int(w * 0.48)
    y_arch_bot = y_top + arch_h
    y_bot = y_top + h

    # White Yemeni carved gypsum (جص) surround
    pad = 10 if style != "rural" else 7
    dd.pieslice([x0 - pad, y_top - pad, x1 + pad, y_top + w + pad], 180, 360, fill=(238, 232, 218))
    dd.rectangle([x0 - pad, y_arch_bot, x1 + pad, y_bot + 10], fill=(238, 232, 218))
    # Subtle drop shadow under sill
    dd.rectangle([x0 - pad - 4, y_bot + 10, x1 + pad + 4, y_bot + 20], fill=(70, 62, 52))
    dn.rectangle([x0 - pad, y_bot + 4, x1 + pad, y_bot + 14], fill=(128, 195, 225))
    dr.rectangle([x0 - pad, y_top - pad, x1 + pad, y_bot + 10], fill=215)

    # Stained-glass Qamariya fanlight (subtle authentic Yemeni glass, never cartoon neon!)
    dd.pieslice([x0, y_top, x1, y_top + w], 180, 360, fill=(32, 38, 46))
    colors = [(118, 48, 42), (146, 118, 56), (42, 86, 72), (48, 72, 104), (138, 96, 52)]
    for k, col in enumerate(colors):
        a0 = 188 + k * 33
        a1 = a0 + 27
        dd.pieslice([x0 + 6, y_top + 6, x1 - 6, y_top + w - 6], a0, a1, fill=col, outline=(228, 222, 208), width=2)
    r_in = w // 4
    dd.pieslice([cx - r_in, y_arch_bot - r_in, cx + r_in, y_arch_bot + r_in], 180, 360, fill=(228, 220, 204), outline=(48, 42, 36), width=2)
    dr.pieslice([x0, y_top, x1, y_top + w], 180, 360, fill=58)

    # Recessed dark timber window frame & glass below the Qamariya
    dd.rectangle([x0, y_arch_bot, x1, y_bot], fill=(42, 32, 24))
    gx0, gx1 = x0 + 8, x1 - 8
    gy0, gy1 = y_arch_bot + 8, y_bot - 8
    dd.rectangle([gx0, gy0, gx1, gy1], fill=(26, 34, 42))
    dd.polygon([(gx0, gy0), (gx0 + (gx1 - gx0) // 2, gy0), (gx0, gy0 + (gy1 - gy0) // 2)], fill=(44, 58, 70))
    dd.rectangle([cx - 3, y_arch_bot, cx + 3, y_bot], fill=(56, 40, 28))
    mid_y = (gy0 + gy1) // 2
    dd.rectangle([x0, mid_y - 3, x1, mid_y + 3], fill=(56, 40, 28))
    dr.rectangle([gx0, gy0, gx1, gy1], fill=34)
    stamp_rect_normal(nor_img, (x0, y_arch_bot, x1, y_bot), depth=52, flat_center=True)

def draw_modern_yemeni_window(dd: ImageDraw.ImageDraw, dn: ImageDraw.ImageDraw, dr: ImageDraw.ImageDraw,
                              nor_img: ImageDraw.ImageDraw, cx: int, y_top: int, w: int, h: int):
    """Authentic modern Ibb city rectangular aluminum-framed window with stone lintel & sill."""
    x0 = cx - w // 2
    x1 = cx + w // 2
    y_bot = y_top + h
    # Concrete/stone lintel & recessed sill
    dd.rectangle([x0 - 10, y_top - 12, x1 + 10, y_top], fill=(196, 190, 178))
    dd.rectangle([x0 - 8, y_bot, x1 + 8, y_bot + 12], fill=(182, 176, 164))
    dd.rectangle([x0 - 8, y_bot + 12, x1 + 8, y_bot + 20], fill=(78, 72, 64))
    # Dark anodized aluminum frame + tinted reflective glass
    dd.rectangle([x0, y_top, x1, y_bot], fill=(54, 58, 62))
    gx0, gx1 = x0 + 7, x1 - 7
    gy0, gy1 = y_top + 7, y_bot - 7
    dd.rectangle([gx0, gy0, gx1, gy1], fill=(28, 42, 52))
    dd.polygon([(gx0, gy0), (gx0 + (gx1 - gx0) // 2, gy0), (gx0, gy0 + (gy1 - gy0) // 2)], fill=(48, 68, 82))
    # Sliding twin sash divider + horizontal security bars
    dd.rectangle([cx - 3, y_top, cx + 3, y_bot], fill=(64, 68, 72))
    for bar_y in range(gy0 + 36, gy1 - 12, 36):
        dd.line([(gx0, bar_y), (gx1, bar_y)], fill=(42, 46, 50), width=2)
    dr.rectangle([gx0, gy0, gx1, gy1], fill=28)
    stamp_rect_normal(nor_img, (x0, y_top, x1, y_bot), depth=44, flat_center=True)

def draw_belt_course(diff, nor, rough, basalt_d, basalt_n, y0, h, is_gypsum=False):
    dd = ImageDraw.Draw(diff)
    dn = ImageDraw.Draw(nor)
    dr = ImageDraw.Draw(rough)
    if is_gypsum:
        dd.rectangle([0, y0, SZ, y0 + h], fill=(228, 222, 208))
        for x in range(0, SZ, 24):
            dd.polygon([(x, y0 + h), (x + 12, y0 + 4), (x + 24, y0 + h)], fill=(204, 196, 178))
        dn.rectangle([0, y0, SZ, y0 + 5], fill=(128, 190, 225))
        dn.rectangle([0, y0 + h - 5, SZ, y0 + h], fill=(128, 70, 225))
        dr.rectangle([0, y0, SZ, y0 + h], fill=210)
    else:
        crop_d = basalt_d.crop((0, y0 % (SZ - h), SZ, (y0 % (SZ - h)) + h))
        crop_n = basalt_n.crop((0, y0 % (SZ - h), SZ, (y0 % (SZ - h)) + h))
        diff.paste(crop_d, (0, y0))
        nor.paste(crop_n, (0, y0))
        dn.rectangle([0, y0, SZ, y0 + 4], fill=(128, 180, 225))
        dn.rectangle([0, y0 + h - 4, SZ, y0 + h], fill=(128, 80, 225))
        dr.rectangle([0, y0, SZ, y0 + h], fill=225)

def draw_yemeni_arcade_shopfronts(diff, nor, rough, bays):
    """
    Draw realistic ground-floor Ibb commercial stone/concrete arcade bays (y = 690..1024):
    Weathered corrugated steel roll-up shutters (أبواب شتر), recessed glass entrances, concrete lintels,
    and muted fascia trim — ZERO fake repetitive cartoon signs so REAL OSM/Overture 3D signs shine!
    """
    dd = ImageDraw.Draw(diff)
    dn = ImageDraw.Draw(nor)
    dr = ImageDraw.Draw(rough)

    y_band = 686
    # Heavy dressed basalt/concrete overhang lintel
    dd.rectangle([0, y_band - 16, SZ, y_band], fill=(72, 68, 62))
    dn.rectangle([0, y_band - 16, SZ, y_band], fill=(128, 72, 220))
    # Subtle continuous dark fascia strip (no repeated fake Arabic text!)
    dd.rectangle([0, y_band, SZ, y_band + 48], fill=(64, 62, 58))
    dd.rectangle([0, y_band + 48, SZ, y_band + 56], fill=(42, 40, 38))
    dr.rectangle([0, y_band, SZ, y_band + 48], fill=165)

    col_w = SZ // len(bays)
    for idx, bay in enumerate(bays):
        x0 = idx * col_w + 18
        x1 = (idx + 1) * col_w - 18
        cx = (x0 + x1) // 2

        # Muted stone/metal signboard fascia panel (clean architectural texture without fake text clutter)
        fy0, fy1 = y_band + 6, y_band + 44
        f_col = bay["fascia"]
        dd.rectangle([x0, fy0, x1, fy1], fill=f_col, outline=(196, 190, 178), width=2)
        dr.rectangle([x0, fy0, x1, fy1], fill=110)
        stamp_rect_normal(nor, (x0, fy0, x1, fy1), depth=22, flat_center=True)

        # Shop opening: either realistic glass storefront with upper shutter box OR full corrugated metal shutter
        dy0, dy1 = y_band + 62, SZ - 8
        # Stone threshold curb at bottom
        dd.rectangle([x0 - 6, dy1 - 10, x1 + 6, SZ], fill=(96, 92, 86))

        if bay.get("glass", False):
            # Upper rolled shutter box
            sh_bot = dy0 + 54
            sc = bay.get("shutter", (102, 108, 114))
            dd.rectangle([x0 + 6, dy0, x1 - 6, sh_bot], fill=sc)
            for ry in range(dy0, sh_bot, 7):
                dd.line([(x0 + 6, ry), (x1 - 6, ry)], fill=tuple(max(0, c - 30) for c in sc), width=2)
                dn.line([(x0 + 6, ry), (x1 - 6, ry)], fill=(128, 86, 230), width=2)
            # Recessed tinted glass commercial aluminum storefront
            dd.rectangle([x0 + 6, sh_bot, x1 - 6, dy1 - 10], fill=(42, 46, 50))
            dd.rectangle([x0 + 14, sh_bot + 8, x1 - 14, dy1 - 18], fill=(34, 38, 40))
            # Subtle warm interior shop ceiling light reflection
            dd.rectangle([x0 + 36, sh_bot + 14, x1 - 36, sh_bot + 26], fill=(168, 158, 134))
            # Glass door aluminum vertical mullions
            dd.rectangle([cx - 3, sh_bot, cx + 3, dy1 - 10], fill=(116, 122, 128))
            dd.rectangle([x0 + 14, (sh_bot + dy1) // 2, x1 - 14, (sh_bot + dy1) // 2 + 5], fill=(92, 98, 104))
            dr.rectangle([x0 + 14, sh_bot + 8, x1 - 14, dy1 - 18], fill=38)
        else:
            # Classic weathered Yemeni corrugated metal roll-up shutter (باب شتر حديد)
            sc = bay.get("shutter", (94, 104, 112))
            dd.rectangle([x0 + 6, dy0, x1 - 6, dy1 - 10], fill=sc)
            for ry in range(dy0, dy1 - 10, 8):
                dd.line([(x0 + 6, ry), (x1 - 6, ry)], fill=tuple(max(0, c - 32) for c in sc), width=2)
                dd.line([(x0 + 6, ry + 3), (x1 - 6, ry + 3)], fill=tuple(min(255, c + 14) for c in sc), width=1)
                dn.line([(x0 + 6, ry), (x1 - 6, ry)], fill=(128, 84, 230), width=2)
                dn.line([(x0 + 6, ry + 4), (x1 - 6, ry + 4)], fill=(128, 172, 230), width=2)
            dd.rectangle([cx - 20, dy1 - 32, cx + 20, dy1 - 14], fill=(48, 52, 56))
            dr.rectangle([x0 + 6, dy0, x1 - 6, dy1 - 10], fill=138)
        stamp_rect_normal(nor, (x0 + 4, dy0, x1 - 4, dy1 - 8), depth=42, flat_center=False)

def save_set(name: str, diff: Image.Image, nor: Image.Image, rough: Image.Image):
    diff.resize((512, 512), Image.Resampling.LANCZOS).save(OUT / f"{name}_diff.jpg", quality=86, subsampling=0)
    nor.resize((512, 512), Image.Resampling.LANCZOS).save(OUT / f"{name}_nor.jpg", quality=84)
    print(f"Saved PBR atlas set: {name} (512x512 diff/nor)")

def build_all():
    basalt_d, basalt_n, basalt_r = tile_pbr("ibb_basalt", repeat=2)
    basalt_d = tint_rgb(basalt_d, (0.58, 0.56, 0.54), sat=0.72)

    # 1. FACADE A — Traditional Ibb Yellow Dressed Stone + Ground-Floor Yemeni Commercial Shutters (ZERO cartoon signs!)
    d, n, r = tile_pbr("ibb_yellow_stone", repeat=2)
    d = tint_rgb(d, (1.02, 0.96, 0.85), sat=0.84, bright=1.00)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 0, 24, is_gypsum=True)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 336, 22, is_gypsum=False)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 666, 20, is_gypsum=True)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [64, 392]:
        for col in range(4):
            cx = 128 + col * 256
            draw_qamariya_window(dd, dn, dr, n, cx, fy, 114, 222, "ibb")
    draw_yemeni_arcade_shopfronts(d, n, r, [
        {"fascia": (48, 72, 62), "shutter": (96, 108, 114), "glass": True},
        {"fascia": (52, 64, 82), "shutter": (86, 102, 116), "glass": False},
        {"fascia": (78, 56, 48), "shutter": (106, 104, 98), "glass": True},
    ])
    save_set("facade_ibb_shop_a", d, n, r)

    # 2. FACADE B — Modern Ibb Concrete-Plaster & Basalt Commercial Block (realistic Al-Muwassalat / Al-Majd street look!)
    d, n, r = tile_pbr("ibb_cream_stone", repeat=2)
    d = tint_rgb(d, (0.94, 0.93, 0.89), sat=0.58, bright=1.02)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 0, 22, is_gypsum=False)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 338, 18, is_gypsum=False)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 664, 22, is_gypsum=False)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [74, 404]:
        for col in range(4):
            cx = 128 + col * 256
            draw_modern_yemeni_window(dd, dn, dr, n, cx, fy, 134, 194)
    draw_yemeni_arcade_shopfronts(d, n, r, [
        {"fascia": (58, 66, 76), "shutter": (88, 98, 108), "glass": False},
        {"fascia": (72, 66, 56), "shutter": (104, 110, 112), "glass": True},
        {"fascia": (48, 68, 66), "shutter": (84, 96, 102), "glass": False},
    ])
    save_set("facade_ibb_shop_b", d, n, r)

    # 3. FACADE C — Classic Multi-Story Ibb Residential Stone (mix of stone + realistic rectangular/arched windows)
    d, n, r = tile_pbr("ibb_yellow_stone", repeat=2)
    d = tint_rgb(d, (0.95, 0.90, 0.80), sat=0.78, bright=0.98)
    for by in [0, 332, 668]:
        draw_belt_course(d, n, r, basalt_d, basalt_n, by, 22, is_gypsum=(by == 332))
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [60, 392, 724]:
        for col in range(4):
            cx = 128 + col * 256
            if (col + fy) % 3 == 0:
                draw_qamariya_window(dd, dn, dr, n, cx, fy, 108, 220, "ibb")
            else:
                draw_modern_yemeni_window(dd, dn, dr, n, cx, fy + 16, 126, 196)
    save_set("facade_ibb_stone_res", d, n, r)

    # 4. FACADE D — Ba'dan Mountain Village Basalt & Limestone House (حجر جبلي بازلتي + نوافذ تقليدية بجبس أبيض)
    d, n, r = tile_pbr("ibb_basalt", repeat=2)
    d = tint_rgb(d, (0.92, 0.87, 0.79), sat=0.76, bright=0.95)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 0, 24, is_gypsum=True)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 496, 18, is_gypsum=True)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [96, 584]:
        for col in range(3):
            cx = 172 + col * 340
            draw_qamariya_window(dd, dn, dr, n, cx, fy, 106, 226, "rural")
    save_set("facade_ibb_rural", d, n, r)

    # 5. FACADE E — Modern Hospital / Hotel Landmark Facade (مستشفى المجد / فندق تاج إب)
    d, n, r = tile_pbr("ibb_cream_stone", repeat=2)
    d = tint_rgb(d, (1.04, 1.03, 1.00), sat=0.58, bright=1.06)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [44, 376, 708]:
        dd.rectangle([0, fy - 18, SZ, fy - 4], fill=(224, 228, 232))
        dn.rectangle([0, fy - 18, SZ, fy - 4], fill=(128, 195, 225))
        for col in range(4):
            wx0 = 32 + col * 256
            wx1 = wx0 + 192
            wy1 = fy + 242
            dd.rectangle([wx0, fy, wx1, wy1], fill=(32, 64, 88), outline=(206, 214, 222), width=5)
            dd.polygon([(wx0 + 6, fy + 6), (wx0 + 115, fy + 6), (wx0 + 6, fy + 150)], fill=(58, 106, 138))
            dd.line([((wx0 + wx1) // 2, fy), ((wx0 + wx1) // 2, wy1)], fill=(192, 200, 210), width=4)
            dr.rectangle([wx0 + 5, fy + 5, wx1 - 5, wy1 - 5], fill=24)
            stamp_rect_normal(n, (wx0, fy, wx1, wy1), depth=36, flat_center=True)
    save_set("facade_hospital_modern", d, n, r)

    # 6. ROAD DUAL BOULEVARD & MOUNTAIN ASPHALT (baked directly on real Poly Haven asphalt_04!)
    for mode in ["dual", "mountain"]:
        ad, an, ar = load_pbr("yemen_asphalt", SZ)
        ad = tint_rgb(ad, (0.76, 0.77, 0.80), sat=0.65, bright=0.92)
        dd = ImageDraw.Draw(ad)
        dr = ImageDraw.Draw(ar)
        # Subtle warm Yemeni dust near outer shoulders
        for x in range(0, 68):
            a = (1.0 - x / 68.0) * 0.42
            for sx in [x, SZ - 1 - x]:
                col_strip = ad.crop((sx, 0, sx + 1, SZ))
                dust_strip = Image.new("RGB", (1, SZ), (124, 108, 86))
                ad.paste(Image.blend(col_strip, dust_strip, a), (sx, 0))
        # Subtle darkened tire wear paths in both lanes
        for lane_cx in ([270, 754] if mode == "dual" else [300, 724]):
            for off in [-58, 58]:
                tx = lane_cx + off
                strip = ad.crop((tx - 24, 0, tx + 24, SZ))
                dark = ImageEnhance.Brightness(strip).enhance(0.84)
                ad.paste(dark, (tx - 24, 0))
        # Crisp painted Yemeni shoulder white lines
        for wx in [36, SZ - 58]:
            dd.rectangle([wx, 0, wx + 22, SZ], fill=(232, 230, 222))
            dr.rectangle([wx, 0, wx + 22, SZ], fill=170)
        if mode == "dual":
            # Dashed white lane dividers in each carriageway
            for lx in [268, 756]:
                for y in range(60, SZ, 256):
                    dd.rectangle([lx - 7, y, lx + 7, min(SZ, y + 120)], fill=(224, 222, 214))
                    dr.rectangle([lx - 7, y, lx + 7, min(SZ, y + 120)], fill=175)
        else:
            # Mountain highway yellow dashed centerline
            for y in range(48, SZ, 224):
                dd.rectangle([SZ // 2 - 11, y, SZ // 2 + 11, min(SZ, y + 116)], fill=(232, 184, 48))
                dr.rectangle([SZ // 2 - 11, y, SZ // 2 + 11, min(SZ, y + 116)], fill=165)
        save_set(f"road_{mode}_pbr", ad, an, ar)

    # 7. SIDEWALK & MEDIAN CURB PBR (baked directly on real Poly Haven precast_stone_paving!)
    pd, pn, pr = tile_pbr("ibb_paving", repeat=2)
    pd = tint_rgb(pd, (0.94, 0.90, 0.84), sat=0.78, bright=0.95)
    # Sidewalk with weathered Yemeni Yellow & Black curbs on right edge (u = 0.84..1.0)
    sd, sn, sr = pd.copy(), pn.copy(), pr.copy()
    sdd = ImageDraw.Draw(sd)
    for y in range(0, SZ, 128):
        is_y = ((y // 128) % 2 == 0)
        c = (212, 170, 34) if is_y else (30, 30, 32)
        curb_crop = sd.crop((864, y, SZ, min(SZ, y + 128)))
        paint_blk = Image.new("RGB", curb_crop.size, c)
        sd.paste(Image.blend(curb_crop, paint_blk, 0.84), (864, y))
    sdd.line([(864, 0), (864, SZ)], fill=(54, 50, 46), width=5)
    save_set("ibb_sidewalk_pbr", sd, sn, sr)

    # Median with weathered Yemeni Yellow & Black curbs on BOTH edges + dusty stone paver center
    md, mn, mr = pd.copy(), pn.copy(), pr.copy()
    for y in range(0, SZ, 128):
        is_y = ((y // 128) % 2 == 0)
        c = (216, 174, 34) if is_y else (28, 28, 30)
        for x0, x1 in [(0, 152), (SZ - 152, SZ)]:
            curb_crop = md.crop((x0, y, x1, min(SZ, y + 128)))
            paint_blk = Image.new("RGB", curb_crop.size, c)
            md.paste(Image.blend(curb_crop, paint_blk, 0.86), (x0, y))
    save_set("ibb_median_pbr", md, mn, mr)

    # 8. SHAS 79 REAR TAILGATE & YEMEN LICENSE PLATE TEXTURE
    tg = Image.new("RGB", (512, 256), (212, 190, 148))
    td = ImageDraw.Draw(tg)
    # Subtle metallic panel ribbing
    for ry in [24, 196, 224]:
        td.line([(0, ry), (512, ry)], fill=(168, 148, 112), width=3)
        td.line([(0, ry + 3), (512, ry + 3)], fill=(232, 212, 174), width=2)
    f_toyo = ImageFont.truetype(FONT_PATH, 54)
    td.text((256, 42), "TOYOTA", font=f_toyo, fill=(142, 32, 26), anchor="ma")
    # Authentic Yemen license plate in lower center
    td.rectangle([162, 134, 350, 214], fill=(244, 244, 240), outline=(28, 30, 34), width=4)
    td.rectangle([162, 134, 350, 164], fill=(182, 26, 26))
    f_pl_top = ImageFont.truetype(FONT_PATH, 16)
    f_pl_num = ImageFont.truetype(FONT_PATH, 26)
    td.text((256, 135), "اليمن • إب", font=f_pl_top, fill=(255, 255, 255), anchor="ma", direction="rtl")
    td.text((256, 162), "14820  خص", font=f_pl_num, fill=(20, 22, 26), anchor="ma", direction="rtl")
    tg.save(OUT / "shas_tailgate_diff.jpg", quality=92)
    print("Saved shas_tailgate_diff.jpg")

    # 9. BOTANICAL LEAFY FOLIAGE CARD (RGBA alpha cutout for real Yemen boulevard/mountain trees!)
    fol = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    fd = ImageDraw.Draw(fol)
    rng = random.Random(77)
    # Dark woody twigs radiating from bottom center
    for angle_deg in [-55, -28, -6, 18, 45]:
        rad = math.radians(angle_deg - 90)
        x2 = 256 + int(math.cos(rad) * 190)
        y2 = 450 + int(math.sin(rad) * 190)
        fd.line([(256, 468), (x2, y2)], fill=(68, 48, 32, 255), width=8)
    # 140 overlapping realistic olive/ficus botanical leaves (varying deep Yemen greens + sunlit highlights)
    leaf_cols = [
        (36, 74, 30, 255), (46, 90, 34, 255), (58, 108, 42, 255),
        (72, 122, 48, 255), (28, 60, 24, 255), (86, 134, 54, 255)
    ]
    for _ in range(160):
        ang = rng.uniform(0, math.tau)
        dist = rng.uniform(0, 195)
        lx = int(256 + math.cos(ang) * dist * 0.96)
        ly = int(235 + math.sin(ang) * dist * 0.88)
        lw = rng.randint(18, 36)
        lh = rng.randint(10, 20)
        col = rng.choice(leaf_cols)
        fd.ellipse([lx - lw, ly - lh, lx + lw, ly + lh], fill=col)
    fol = fol.filter(ImageFilter.SMOOTH)
    fol.save(OUT / "foliage_yemen_tree.png")
    print("Saved foliage_yemen_tree.png")

if __name__ == "__main__":
    build_all()
