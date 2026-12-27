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
    diff = Image.open(PBR / f"{prefix}_diff.jpg").convert("RGB").resize((size, size), Image.Resampling.LANCZOS)
    nor = Image.open(PBR / f"{prefix}_nor.jpg").convert("RGB").resize((size, size), Image.Resampling.LANCZOS)
    rough = Image.open(PBR / f"{prefix}_rough.jpg").convert("L").resize((size, size), Image.Resampling.LANCZOS)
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

    # Stained-glass Qamariya fanlight (semicircular arch)
    dd.pieslice([x0, y_top, x1, y_top + w], 180, 360, fill=(28, 42, 62))
    # Colorful stained-glass petals inside the fanlight (authentic Yemeni red/amber/emerald/cobalt)
    colors = [(186, 48, 38), (222, 168, 44), (36, 132, 92), (48, 98, 168), (218, 134, 42)]
    for k, col in enumerate(colors):
        a0 = 188 + k * 33
        a1 = a0 + 27
        dd.pieslice([x0 + 6, y_top + 6, x1 - 6, y_top + w - 6], a0, a1, fill=col, outline=(240, 234, 220), width=2)
    # Inner golden-white gypsum filigree ring
    r_in = w // 4
    dd.pieslice([cx - r_in, y_arch_bot - r_in, cx + r_in, y_arch_bot + r_in], 180, 360, fill=(236, 228, 212), outline=(45, 38, 32), width=2)
    dr.pieslice([x0, y_top, x1, y_top + w], 180, 360, fill=55)

    # Recessed dark timber window frame & glass below the Qamariya
    dd.rectangle([x0, y_arch_bot, x1, y_bot], fill=(42, 29, 20))
    # Twin glass panes with subtle warm reflection gradient
    gx0, gx1 = x0 + 8, x1 - 8
    gy0, gy1 = y_arch_bot + 8, y_bot - 8
    dd.rectangle([gx0, gy0, gx1, gy1], fill=(24, 34, 44))
    # Subtle sky reflection diagonal streak on glass
    dd.polygon([(gx0, gy0), (gx0 + (gx1 - gx0) // 2, gy0), (gx0, gy0 + (gy1 - gy0) // 2)], fill=(48, 66, 82))
    # Timber mullions (center vertical + horizontal crossbar)
    dd.rectangle([cx - 3, y_arch_bot, cx + 3, y_bot], fill=(56, 38, 25))
    mid_y = (gy0 + gy1) // 2
    dd.rectangle([x0, mid_y - 3, x1, mid_y + 3], fill=(56, 38, 25))
    # Glossy glass roughness vs matte wood
    dr.rectangle([gx0, gy0, gx1, gy1], fill=34)
    stamp_rect_normal(nor_img, (x0, y_arch_bot, x1, y_bot), depth=52, flat_center=True)

def draw_belt_course(diff, nor, rough, basalt_d, basalt_n, y0, h, is_gypsum=False):
    dd = ImageDraw.Draw(diff)
    dn = ImageDraw.Draw(nor)
    dr = ImageDraw.Draw(rough)
    if is_gypsum:
        dd.rectangle([0, y0, SZ, y0 + h], fill=(236, 230, 216))
        # Traditional Yemeni sawtooth gypsum frieze (حزام جص يمني)
        for x in range(0, SZ, 24):
            dd.polygon([(x, y0 + h), (x + 12, y0 + 4), (x + 24, y0 + h)], fill=(214, 206, 188))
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

def draw_yemeni_shopfront_row(diff, nor, rough, shops):
    """Draw 3 realistic ground-floor Yemeni commercial shops (y = 700..1024) with connected Arabic signs."""
    dd = ImageDraw.Draw(diff)
    dn = ImageDraw.Draw(nor)
    dr = ImageDraw.Draw(rough)
    font_title = ImageFont.truetype(FONT_PATH, 34)
    font_sub = ImageFont.truetype(FONT_PATH, 19)

    y_band = 688
    # Heavy stone lintel above shops
    dd.rectangle([0, y_band - 14, SZ, y_band], fill=(64, 58, 52))
    dn.rectangle([0, y_band - 14, SZ, y_band], fill=(128, 70, 220))

    col_w = SZ // len(shops)
    for idx, sh in enumerate(shops):
        x0 = idx * col_w + 14
        x1 = (idx + 1) * col_w - 14
        cx = (x0 + x1) // 2

        # 1. Commercial Arabic Signboard (لافتة المحل التجارية)
        sy0, sy1 = y_band + 6, y_band + 82
        bg_col = sh["bg"]
        border_col = sh["border"]
        dd.rectangle([x0, sy0, x1, sy1], fill=bg_col, outline=border_col, width=4)
        # Subtle gloss highlight across signboard
        dd.rectangle([x0 + 4, sy0 + 4, x1 - 4, sy0 + 22], fill=tuple(min(255, c + 24) for c in bg_col))
        dr.rectangle([x0, sy0, x1, sy1], fill=68)
        stamp_rect_normal(nor, (x0, sy0, x1, sy1), depth=32, flat_center=True)

        # Crisp HarfBuzz RTL Arabic Shop Title + Subtitle
        dd.text((cx, sy0 + 2), sh["title"], font=font_title, fill=(252, 250, 240), anchor="ma", direction="rtl")
        dd.text((cx, sy0 + 44), sh["sub"], font=font_sub, fill=(246, 228, 158), anchor="ma", direction="rtl")

        # 2. Striped Awning (مظلة قماشية/حديدية مخططة)
        ay0, ay1 = sy1 + 4, sy1 + 36
        stripe_w = 24
        for sx in range(x0, x1, stripe_w):
            sc = sh["awning"] if ((sx - x0) // stripe_w) % 2 == 0 else (240, 236, 226)
            dd.rectangle([sx, ay0, min(x1, sx + stripe_w), ay1], fill=sc)
        dd.rectangle([x0, ay1, x1, ay1 + 10], fill=(32, 28, 24)) # awning cast shadow
        dn.rectangle([x0, ay0, x1, ay1], fill=(128, 178, 225))
        dr.rectangle([x0, ay0, x1, ay1], fill=185)

        # 3. Corrugated Roll-up Metal Shutter or Open Illuminated Shop Interior
        dy0, dy1 = ay1 + 10, SZ - 8
        if sh.get("open", False):
            # Open Yemeni grocery / pharmacy display with warm interior glow + upper half-rolled shutter
            shutter_bot = dy0 + 52
            dd.rectangle([x0 + 10, dy0, x1 - 10, shutter_bot], fill=(128, 134, 140))
            for ry in range(dy0, shutter_bot, 7):
                dd.line([(x0 + 10, ry), (x1 - 10, ry)], fill=(86, 92, 98), width=2)
                dn.line([(x0 + 10, ry), (x1 - 10, ry)], fill=(128, 86, 230), width=2)
            # Warm illuminated shop glass & shelves inside
            dd.rectangle([x0 + 10, shutter_bot, x1 - 10, dy1], fill=(56, 46, 34))
            # Glowing fluorescent light bar inside ceiling
            dd.rectangle([x0 + 28, shutter_bot + 8, x1 - 28, shutter_bot + 18], fill=(246, 238, 206))
            # Shelves with colored goods
            rng = random.Random(100 + idx)
            for shelf_y in range(shutter_bot + 42, dy1 - 18, 34):
                dd.rectangle([x0 + 18, shelf_y, x1 - 18, shelf_y + 5], fill=(92, 74, 52))
                for bx in range(x0 + 22, x1 - 26, 18):
                    gc = rng.choice([(195, 62, 48), (220, 175, 58), (52, 138, 84), (210, 212, 216), (48, 102, 168)])
                    dd.rectangle([bx, shelf_y - 18, bx + 13, shelf_y - 1], fill=gc)
            dr.rectangle([x0 + 10, shutter_bot, x1 - 10, dy1], fill=48)
        else:
            # Classic Yemen blue/grey/green corrugated steel shutter (باب شتر حديد)
            sc = sh.get("shutter", (96, 112, 126))
            dd.rectangle([x0 + 10, dy0, x1 - 10, dy1], fill=sc)
            for ry in range(dy0, dy1, 8):
                dd.line([(x0 + 10, ry), (x1 - 10, ry)], fill=tuple(max(0, c - 34) for c in sc), width=2)
                dd.line([(x0 + 10, ry + 3), (x1 - 10, ry + 3)], fill=tuple(min(255, c + 18) for c in sc), width=1)
                dn.line([(x0 + 10, ry), (x1 - 10, ry)], fill=(128, 84, 230), width=2)
                dn.line([(x0 + 10, ry + 4), (x1 - 10, ry + 4)], fill=(128, 172, 230), width=2)
            # Bottom lock plate
            dd.rectangle([cx - 18, dy1 - 24, cx + 18, dy1 - 8], fill=(42, 46, 52))
            dr.rectangle([x0 + 10, dy0, x1 - 10, dy1], fill=135)
        stamp_rect_normal(nor, (x0 + 8, dy0, x1 - 8, dy1), depth=44, flat_center=False)

def save_set(name: str, diff: Image.Image, nor: Image.Image, rough: Image.Image):
    diff.save(OUT / f"{name}_diff.jpg", quality=88, subsampling=0)
    nor.save(OUT / f"{name}_nor.jpg", quality=86)
    rough.save(OUT / f"{name}_rough.jpg", quality=82)
    print(f"Saved PBR atlas set: {name} (1024x1024 diff/nor/rough)")

def build_all():
    basalt_d, basalt_n, basalt_r = tile_pbr("ibb_basalt", repeat=2)
    basalt_d = tint_rgb(basalt_d, (0.58, 0.56, 0.54), sat=0.72)

    # 1. FACADE A — Ibb Yellow Stone Boulevard Commercial Building (حجر إب الأصفر + قمريات + محلات عربية)
    d, n, r = tile_pbr("ibb_yellow_stone", repeat=2)
    d = tint_rgb(d, (1.06, 0.98, 0.84), sat=0.92, bright=1.02)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 0, 26, is_gypsum=True)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 336, 22, is_gypsum=False)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 666, 22, is_gypsum=True)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [64, 392]:
        for col in range(4):
            cx = 128 + col * 256
            draw_qamariya_window(dd, dn, dr, n, cx, fy, 118, 225, "ibb")
    draw_yemeni_shopfront_row(d, n, r, [
        {"title": "بقالة الخير", "sub": "مواد غذائية • إب", "bg": (16, 86, 52), "border": (235, 198, 72), "awning": (22, 108, 66), "open": True},
        {"title": "صيدلية الشفاء", "sub": "خدمات 24 ساعة", "bg": (18, 72, 132), "border": (236, 242, 248), "awning": (26, 94, 158), "open": True},
        {"title": "مطعم ومطبخ إب", "sub": "سلتة • فحسة • مندي", "bg": (132, 32, 26), "border": (240, 194, 68), "awning": (152, 38, 30), "shutter": (92, 108, 122), "open": False},
    ])
    save_set("facade_ibb_shop_a", d, n, r)

    # 2. FACADE B — Ibb Warm Cream Dressed Sandstone + Basalt Ablaq + Commercial Row B
    d, n, r = tile_pbr("ibb_cream_stone", repeat=2)
    d = tint_rgb(d, (1.04, 0.99, 0.91), sat=0.88, bright=1.02)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 0, 28, is_gypsum=False)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 338, 24, is_gypsum=True)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 664, 24, is_gypsum=False)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [64, 392]:
        for col in range(4):
            cx = 128 + col * 256
            draw_qamariya_window(dd, dn, dr, n, cx, fy, 114, 220, "ibb")
    draw_yemeni_shopfront_row(d, n, r, [
        {"title": "تموينات المجد", "sub": "سوبرماركت شامل", "bg": (144, 66, 18), "border": (244, 212, 92), "awning": (166, 78, 22), "open": True},
        {"title": "بنشر وتغيير زيت", "sub": "إطارات وخدمات طريق", "bg": (34, 44, 58), "border": (236, 178, 44), "awning": (48, 62, 80), "shutter": (76, 98, 118), "open": False},
        {"title": "مخبز بعدان الآلي", "sub": "خبز ساخن يومياً", "bg": (118, 42, 24), "border": (242, 216, 126), "awning": (146, 56, 32), "open": True},
    ])
    save_set("facade_ibb_shop_b", d, n, r)

    # 3. FACADE C — Classic Multi-Story Ibb Residential Stone (حجر إب + أبلق بازلتي + قمريات 3 أدوار)
    d, n, r = tile_pbr("ibb_yellow_stone", repeat=2)
    d = tint_rgb(d, (0.98, 0.92, 0.80), sat=0.86, bright=0.98)
    for by in [0, 332, 668]:
        draw_belt_course(d, n, r, basalt_d, basalt_n, by, 24, is_gypsum=(by == 332))
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [54, 386, 718]:
        for col in range(4):
            cx = 128 + col * 256
            draw_qamariya_window(dd, dn, dr, n, cx, fy, 112, 228, "ibb")
    save_set("facade_ibb_stone_res", d, n, r)

    # 4. FACADE D — Ba'dan Mountain Village Stone House (حجر جبلي بازلتي + نوافذ تقليدية بجبس أبيض)
    d, n, r = tile_pbr("ibb_basalt", repeat=2)
    d = tint_rgb(d, (0.94, 0.88, 0.78), sat=0.82, bright=0.96)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 0, 26, is_gypsum=True)
    draw_belt_course(d, n, r, basalt_d, basalt_n, 496, 20, is_gypsum=True)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [96, 584]:
        for col in range(3):
            cx = 172 + col * 340
            draw_qamariya_window(dd, dn, dr, n, cx, fy, 110, 232, "rural")
    save_set("facade_ibb_rural", d, n, r)

    # 5. FACADE E — Modern Hospital / Hotel Landmark Facade (مستشفى المجد / فندق تاج إب)
    d, n, r = tile_pbr("ibb_cream_stone", repeat=2)
    d = tint_rgb(d, (1.06, 1.05, 1.02), sat=0.65, bright=1.08)
    dd, dn, dr = ImageDraw.Draw(d), ImageDraw.Draw(n), ImageDraw.Draw(r)
    for fy in [44, 376, 708]:
        # Architectural horizontal sun-louver cornice
        dd.rectangle([0, fy - 18, SZ, fy - 4], fill=(228, 232, 236))
        dn.rectangle([0, fy - 18, SZ, fy - 4], fill=(128, 195, 225))
        for col in range(4):
            wx0 = 32 + col * 256
            wx1 = wx0 + 192
            wy1 = fy + 242
            # Reflective teal-blue architectural curtain window
            dd.rectangle([wx0, fy, wx1, wy1], fill=(32, 68, 96), outline=(210, 218, 226), width=5)
            dd.polygon([(wx0 + 6, fy + 6), (wx0 + 115, fy + 6), (wx0 + 6, fy + 150)], fill=(62, 114, 148))
            dd.line([((wx0 + wx1) // 2, fy), ((wx0 + wx1) // 2, wy1)], fill=(195, 204, 214), width=4)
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
    # Sidewalk with weathered black/white Yemeni curb on right edge (u = 0.84..1.0)
    sd, sn, sr = pd.copy(), pn.copy(), pr.copy()
    sdd = ImageDraw.Draw(sd)
    for y in range(0, SZ, 128):
        is_w = ((y // 128) % 2 == 0)
        c = (218, 214, 202) if is_w else (34, 34, 36)
        curb_crop = sd.crop((864, y, SZ, min(SZ, y + 128)))
        paint_blk = Image.new("RGB", curb_crop.size, c)
        sd.paste(Image.blend(curb_crop, paint_blk, 0.84), (864, y))
    sdd.line([(864, 0), (864, SZ)], fill=(54, 50, 46), width=5)
    save_set("ibb_sidewalk_pbr", sd, sn, sr)

    # Median with weathered black/white Yemeni curbs on BOTH edges + stone paver center
    md, mn, mr = pd.copy(), pn.copy(), pr.copy()
    for y in range(0, SZ, 128):
        is_w = ((y // 128) % 2 == 0)
        c = (220, 216, 204) if is_w else (32, 32, 35)
        for x0, x1 in [(0, 148), (SZ - 148, SZ)]:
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
