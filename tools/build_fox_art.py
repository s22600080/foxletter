#!/usr/bin/env python3
"""Build polished storybook-textured sprites, seamless zone tiles, items, sister NPC,
and title background derived from the approved generated art assets.
"""
from PIL import Image, ImageDraw, ImageFilter, ImageOps, ImageChops, ImageEnhance
import numpy as np
import math
import os

ROOT = '/home/ubuntu/foxletter/assets/fox'
ART = '/home/ubuntu/art_src'
for sub in ['hero', 'enemies', 'bosses', 'projectiles', 'items', 'story', 'ui', 'tiles']:
    os.makedirs(f'{ROOT}/{sub}', exist_ok=True)


# --- Helpers ---
def fit_canvas(cw, ch, img, base_y, max_h, max_w, cx=None):
    img = img.convert('RGBA')
    bb = img.split()[-1].getbbox()
    if bb:
        img = img.crop(bb)
    s = min(max_h / max(1, img.size[1]), max_w / max(1, img.size[0]))
    nw, nh = max(1, int(img.size[0] * s)), max(1, int(img.size[1] * s))
    img = img.resize((nw, nh), Image.LANCZOS)
    cx = cw // 2 if cx is None else cx
    out = Image.new('RGBA', (cw, ch), (0, 0, 0, 0))
    out.alpha_composite(img, (cx - nw // 2, base_y - nh))
    return out


def paper_grain(w, h, seed=7, strength=0.14):
    """Painterly storybook paper/watercolor grain derived deterministically."""
    rng = np.random.default_rng(seed)
    low = rng.normal(0.5, 0.16, (max(4, h // 8), max(4, w // 8))).astype(np.float32)
    low_im = Image.fromarray(np.clip(low * 255, 0, 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    fine = rng.normal(0.5, 0.12, (h, w)).astype(np.float32)
    arr = 0.65 * (np.asarray(low_im).astype(np.float32) / 255.0) + 0.35 * fine
    arr = 1.0 + (arr - 0.5) * 2.0 * strength
    return np.clip(arr, 0.72, 1.25)


def apply_painterly(img, seed=7, outline_col=(24, 15, 28), outline_px=3, grain=0.16):
    """Add dark hand-inked outline, inner shading, and watercolor paper grain."""
    img = img.convert('RGBA')
    w, h = img.size
    arr = np.asarray(img).astype(np.float32)
    g = paper_grain(w, h, seed=seed, strength=grain)
    arr[..., 0] = np.clip(arr[..., 0] * g, 0, 255)
    arr[..., 1] = np.clip(arr[..., 1] * g, 0, 255)
    arr[..., 2] = np.clip(arr[..., 2] * g, 0, 255)
    # Soft vertical vignette shading (top moonlit, bottom darker ink)
    yy = np.linspace(1.06, 0.84, h, dtype=np.float32)[:, None]
    arr[..., :3] = np.clip(arr[..., :3] * yy[..., None], 0, 255)
    body = Image.fromarray(arr.astype(np.uint8), 'RGBA')

    if outline_px > 0:
        alpha = body.split()[-1]
        dil = alpha.filter(ImageFilter.MaxFilter(outline_px * 2 + 1))
        dil = dil.filter(ImageFilter.GaussianBlur(0.8))
        out_arr = np.zeros((h, w, 4), dtype=np.uint8)
        out_arr[..., 0] = outline_col[0]
        out_arr[..., 1] = outline_col[1]
        out_arr[..., 2] = outline_col[2]
        out_arr[..., 3] = np.asarray(dil)
        base = Image.fromarray(out_arr, 'RGBA')
        base.alpha_composite(body)
        return base
    return body


def recolor_rgba(img, target_rgb, amount=0.75, brightness=1.0, contrast=1.08):
    a = img.split()[-1]
    gray = ImageOps.grayscale(img.convert('RGB'))
    gray = ImageEnhance.Contrast(gray).enhance(contrast)
    g = np.asarray(gray).astype(np.float32) / 255.0
    t = np.array(target_rgb, dtype=np.float32)
    # Two-tone shadow -> highlight curve so darks stay rich indigo-ink, mids hit target_rgb
    shadow = np.array([26, 18, 34], dtype=np.float32)
    hi = np.clip(t * 1.28 + 24, 0, 255)
    tinted = np.where(
        g[..., None] < 0.5,
        shadow + (t - shadow) * (g[..., None] * 2.0),
        t + (hi - t) * ((g[..., None] - 0.5) * 2.0),
    )
    orig = np.asarray(img.convert('RGB')).astype(np.float32)
    blended = np.clip((orig * (1.0 - amount) + tinted * amount) * brightness, 0, 255)
    out = Image.fromarray(blended.astype(np.uint8), 'RGB').convert('RGBA')
    out.putalpha(a)
    return out


# Load generated sources
title_src = Image.open(f'{ART}/title_key.png').convert('RGB')
hero_src = Image.open(f'{ART}/hero_idle.png').convert('RGBA')
hero0 = Image.open(f'{ROOT}/hero/idle_0.png').convert('RGBA')
run = [Image.open(f'{ROOT}/hero/run_{i:02d}.png').convert('RGBA') for i in range(6)]
zone_bgs = {z: Image.open(f'{ROOT}/zones/{z}_bg.png').convert('RGB') for z in ['woods', 'house', 'cellar', 'tower']}


# 1. Title background (1600x900)
title_src.resize((1600, 900), Image.LANCZOS).save(f'{ROOT}/ui/title_bg.png', optimize=True)


# 2. Seamless 512x512 zone tiles derived from each zone's actual painted texture
def make_seamless_tile(bg_img, crop_box, accent_rgb, seam_rgb, pattern='stone', seed=1):
    patch = bg_img.crop(crop_box).resize((512, 512), Image.LANCZOS)
    arr = np.asarray(patch).astype(np.float32)
    # Remove low-frequency gradient so tiling has no dark/bright bands
    blur = np.asarray(patch.filter(ImageFilter.GaussianBlur(48))).astype(np.float32)
    mean_col = arr.mean(axis=(0, 1), keepdims=True)
    flat = np.clip(arr - blur + mean_col, 14, 215)
    # Blend toward desired dark storybook ground palette so foreground actors pop
    pal = np.array(accent_rgb, dtype=np.float32)[None, None, :]
    flat = flat * 0.55 + pal * 0.45

    # Toroidal offset cross-fade (no mirroring!) to guarantee zero seams
    S = 512
    shifted = np.roll(np.roll(flat, S // 2, axis=0), S // 2, axis=1)
    u = np.linspace(0, 1, S, dtype=np.float32)
    wx = np.sin(np.pi * u) ** 2
    wy = np.sin(np.pi * u) ** 2
    w = (wy[:, None] * wx[None, :])[..., None]
    seamless = flat * w + shifted * (1.0 - w)

    # Add subtle hand-inked architectural/natural tile detail that wraps modulo 512
    im = Image.fromarray(np.clip(seamless, 0, 255).astype(np.uint8), 'RGB').convert('RGBA')
    ov = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    ink = (seam_rgb[0], seam_rgb[1], seam_rgb[2], 140)
    hi = (min(255, accent_rgb[0] + 32), min(255, accent_rgb[1] + 28), min(255, accent_rgb[2] + 32), 70)

    if pattern == 'woods':
        # Packed earth strata, pebbles and root strokes (repeating modulo 512)
        rng = np.random.default_rng(seed)
        for row in range(0, S, 64):
            pts = []
            for x in range(0, S + 32, 32):
                y = (row + int(6 * math.sin(2 * math.pi * x / S * 2 + row))) % S
                pts.append((x, row + int(5 * math.sin(2 * math.pi * x / S * 3 + row))))
            d.line(pts, fill=ink, width=3)
            d.line([(p[0], p[1] + 3) for p in pts], fill=hi, width=2)
        for _ in range(42):
            rx = int(rng.integers(0, S))
            ry = int(rng.integers(0, S))
            rw = int(rng.integers(14, 38))
            rh = int(rng.integers(8, 20))
            for ox in (-S, 0, S):
                for oy in (-S, 0, S):
                    d.ellipse((rx + ox, ry + oy, rx + ox + rw, ry + oy + rh), outline=ink, width=2)
    elif pattern == 'house':
        # Aged floorboards with staggered joints and wood grain
        plank_h = 64
        for idx, y in enumerate(range(0, S, plank_h)):
            d.line([(0, y), (S, y)], fill=ink, width=3)
            d.line([(0, y + 3), (S, y + 3)], fill=hi, width=2)
            jx = (idx * 176 + 96) % S
            d.line([(jx, y), (jx, y + plank_h)], fill=ink, width=3)
            # subtle nail dots
            for ny in (y + 16, y + plank_h - 16):
                d.ellipse((jx + 8, ny - 2, jx + 12, ny + 2), fill=ink)
                d.ellipse(((jx - 12) % S, ny - 2, (jx - 8) % S, ny + 2), fill=ink)
    elif pattern == 'cellar':
        # Damp gothic brick courses
        bh = 64
        bw = 128
        for r, y in enumerate(range(0, S, bh)):
            d.line([(0, y), (S, y)], fill=ink, width=4)
            d.line([(0, y + 4), (S, y + 4)], fill=hi, width=2)
            off = (bw // 2) if (r % 2 == 1) else 0
            for x in range(off, S, bw):
                d.line([(x, y), (x, y + bh)], fill=ink, width=4)
                d.line([(x + 4, y + 4), (x + 4, y + bh - 4)], fill=hi, width=2)
    elif pattern == 'tower':
        # Cut stone & brass-riveted clockwork masonry
        bh = 128
        bw = 128
        for r, y in enumerate(range(0, S, bh)):
            d.line([(0, y), (S, y)], fill=ink, width=4)
            d.line([(0, y + 3), (S, y + 3)], fill=hi, width=2)
            off = 64 if (r % 2 == 1) else 0
            for x in range(off, S, bw):
                d.line([(x, y), (x, y + bh)], fill=ink, width=4)
                # small brass rivet near corner
                d.ellipse((x + 10, y + 10, x + 18, y + 18), fill=(166, 134, 78, 130), outline=ink, width=1)
                d.ellipse(((x + bw - 18) % S, y + 10, (x + bw - 10) % S, y + 18), fill=(166, 134, 78, 130), outline=ink, width=1)

    ov = ov.filter(ImageFilter.GaussianBlur(0.5))
    im.alpha_composite(ov)
    return im.convert('RGB')


tile_specs = {
    'woods': ((250, 720, 1250, 990), (54, 46, 60), (22, 16, 26), 'woods', 11),
    'house': ((180, 120, 1180, 520), (66, 44, 52), (24, 14, 18), 'house', 22),
    'cellar': ((180, 260, 1180, 760), (42, 58, 62), (16, 24, 28), 'cellar', 33),
    'tower': ((180, 260, 1180, 760), (54, 48, 72), (20, 16, 30), 'tower', 44),
}
for z, (box, acc, seam, pat, sd) in tile_specs.items():
    t = make_seamless_tile(zone_bgs[z], box, acc, seam, pat, sd)
    t.save(f'{ROOT}/tiles/{z}_tile.png', optimize=True)


# 3. Fix hero dash_0 (forward lunge with wind streak, NOT lying down!) & improve attack/wall poses
def make_hero_pose(base_img, deg, scale=(1.0, 1.0), afterimage_col=None, slash=False):
    w, h = 256, 256
    bb = base_img.split()[-1].getbbox()
    cropped = base_img.crop(bb)
    nw = max(1, int(cropped.size[0] * scale[0]))
    nh = max(1, int(cropped.size[1] * scale[1]))
    sc = cropped.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    canvas.alpha_composite(sc, (w // 2 - nw // 2, 246 - nh))
    rot = canvas.rotate(deg, resample=Image.BICUBIC, center=(w // 2, 246), expand=False)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    if afterimage_col is not None:
        ghost = recolor_rgba(rot, afterimage_col, 0.9, brightness=1.15)
        a = ghost.split()[-1].point(lambda v: int(v * 0.42))
        ghost.putalpha(a)
        out.alpha_composite(ghost, (-24, 0))
        a2 = ghost.split()[-1].point(lambda v: int(v * 0.45))
        ghost.putalpha(a2)
        out.alpha_composite(ghost, (-46, 2))
    out.alpha_composite(rot)
    if slash:
        ov = Image.new('RGBA', (w, h), (0, 0, 0, 0))
        ds = ImageDraw.Draw(ov)
        ds.arc((110, 62, 246, 224), -65, 55, fill=(255, 226, 168, 230), width=12)
        ds.arc((122, 74, 238, 214), -55, 45, fill=(255, 250, 235, 255), width=5)
        ov = ov.filter(ImageFilter.GaussianBlur(1.2))
        out.alpha_composite(ov)
    return fit_canvas(256, 256, out, 246, 206, 244)


make_hero_pose(run[3], -14, (1.10, 0.92), afterimage_col=(140, 200, 235)).save(f'{ROOT}/hero/dash_0.png')
make_hero_pose(hero0, 4, (0.93, 1.07)).save(f'{ROOT}/hero/jump_0.png')
make_hero_pose(hero0, -5, (1.06, 0.94)).save(f'{ROOT}/hero/fall_0.png')
make_hero_pose(hero0, 12, (1.02, 0.96), afterimage_col=(220, 90, 90)).save(f'{ROOT}/hero/hurt_0.png')
make_hero_pose(run[1], -8, (1.03, 1.00)).save(f'{ROOT}/hero/attack_0.png')
make_hero_pose(run[4], -14, (1.06, 0.98), slash=True).save(f'{ROOT}/hero/attack_1.png')
make_hero_pose(hero0, 8, (0.95, 1.02)).save(f'{ROOT}/hero/wall_0.png')


# 4. Ghost enemy + Ghost NPC (storybook painterly apparition, clearly visible!)
def draw_ghost(size=192, base_y=184, wobble=0.0, tint_col=(212, 224, 246), npc=False):
    S = size * 2
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = S // 2
    top = int(S * 0.14)
    bot = int(S * 0.92)
    # Layered billowing sheet silhouette
    pts = []
    # Head arc
    hr = int(S * 0.21)
    hy = top + hr
    for a in range(180, 361, 10):
        rad = math.radians(a)
        pts.append((cx + math.cos(rad) * hr, hy + math.sin(rad) * hr))
    # Right draped cloak edge
    pts.append((cx + int(S * (0.28 + 0.03 * wobble)), int(S * 0.56)))
    pts.append((cx + int(S * (0.34 - 0.03 * wobble)), bot - 18))
    # Tattered hem scallops
    for i in range(6, -1, -1):
        t = i / 6.0
        hx = cx - int(S * 0.34) + int(S * 0.68 * t)
        hy2 = bot - (26 if i % 2 == 1 else 4) + int(8 * math.sin(i * 1.6 + wobble * 3.0))
        pts.append((hx, hy2))
    # Left draped edge
    pts.append((cx - int(S * (0.28 - 0.03 * wobble)), int(S * 0.56)))
    d.polygon(pts, fill=(tint_col[0], tint_col[1], tint_col[2], 230))

    # Inner cloth folds
    fold_col = (int(tint_col[0] * 0.72), int(tint_col[1] * 0.76), int(tint_col[2] * 0.88), 160)
    for ox in (-int(S * 0.14), int(S * 0.04), int(S * 0.16)):
        d.line([(cx + ox, hy + 28), (cx + int(ox * 1.45), bot - 28)], fill=fold_col, width=max(5, S // 45))

    # Eerie pointed hood wrinkle
    d.polygon([(cx + hr - 10, hy - hr + 20), (cx + hr + 42, hy - 14), (cx + hr - 4, hy + 18)],
              fill=(tint_col[0] - 18, tint_col[1] - 14, tint_col[2] - 6, 220))

    # Hollow storybook eyes and tiny O mouth
    eye_col = (24, 18, 34, 245)
    ey = hy + int(hr * 0.06)
    ex_off = int(hr * 0.38)
    d.ellipse((cx - ex_off - 16, ey - 22, cx - ex_off + 14, ey + 24), fill=eye_col)
    d.ellipse((cx + ex_off - 14, ey - 20, cx + ex_off + 14, ey + 22), fill=eye_col)
    if npc:
        # Gentle pale glint inside eyes + holding folded paper
        d.ellipse((cx - ex_off - 5, ey - 8, cx - ex_off + 3, ey + 2), fill=(210, 236, 255, 210))
        d.ellipse((cx + ex_off - 4, ey - 8, cx + ex_off + 4, ey + 2), fill=(210, 236, 255, 210))
        d.arc((cx - 18, ey + 34, cx + 18, ey + 56), 15, 165, fill=eye_col, width=6)
    else:
        d.ellipse((cx - 12, ey + 36, cx + 12, ey + 66), fill=eye_col)

    im = apply_painterly(im, seed=101 + int(wobble * 10), outline_col=(46, 52, 82), outline_px=3, grain=0.18)
    # Soft spectral outer glow
    glow = im.filter(ImageFilter.GaussianBlur(8))
    ga = glow.split()[-1].point(lambda v: int(v * 0.45))
    glow.putalpha(ga)
    final = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    final.alpha_composite(glow)
    final.alpha_composite(im)
    return fit_canvas(size, size, final, base_y, int(size * 0.84), int(size * 0.82))


draw_ghost(192, 184, 0.0).save(f'{ROOT}/enemies/ghost_0.png')
draw_ghost(192, 184, 1.0).save(f'{ROOT}/enemies/ghost_1.png')
draw_ghost(256, 246, 0.3, tint_col=(196, 226, 244), npc=True).save(f'{ROOT}/story/ghost_npc.png')


# 5. Crow enemy (dark fairytale raven with ink feathers & glowing eye)
def draw_crow(wing_up=True):
    S = 384
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    plum = (36, 28, 48, 255)
    wing_col = (52, 40, 72, 255)
    hi = (98, 82, 128, 210)
    # Back wing
    if wing_up:
        d.polygon([(170, 185), (120, 62), (210, 112), (255, 165)], fill=(28, 22, 40, 255))
    else:
        d.polygon([(170, 195), (110, 295), (205, 258), (245, 200)], fill=(28, 22, 40, 255))
    # Tail feathers
    d.polygon([(228, 202), (336, 178), (344, 212), (318, 242), (222, 222)], fill=plum)
    # Plump storybook body
    d.ellipse((116, 152, 256, 246), fill=plum)
    # Head
    d.ellipse((78, 124, 162, 202), fill=plum)
    # Sharp hooked beak (facing left)
    d.polygon([(88, 152), (30, 172), (88, 182)], fill=(190, 164, 128, 255))
    d.line([(86, 166), (42, 172)], fill=(45, 34, 38, 255), width=3)
    # Glowing amber eye
    d.ellipse((100, 146, 124, 170), fill=(255, 206, 98, 255))
    d.ellipse((107, 153, 115, 163), fill=(28, 14, 22, 255))
    # Front wing with feathered tips
    if wing_up:
        d.polygon([(156, 182), (186, 54), (248, 92), (294, 140), (236, 198)], fill=wing_col)
        for k in range(4):
            d.line([(186 + k * 20, 74 + k * 14), (204 + k * 14, 172)], fill=hi, width=3)
    else:
        d.polygon([(156, 186), (174, 316), (248, 290), (288, 232), (232, 192)], fill=wing_col)
        for k in range(4):
            d.line([(182 + k * 18, 298 - k * 14), (202 + k * 12, 202)], fill=hi, width=3)
    # Claws tucked under
    d.line([(166, 240), (154, 266)], fill=(140, 118, 98, 255), width=5)
    d.line([(194, 240), (186, 266)], fill=(140, 118, 98, 255), width=5)
    im = apply_painterly(im, seed=201 + int(wing_up), outline_col=(18, 12, 24), outline_px=3, grain=0.14)
    return fit_canvas(192, 192, im, 176, 138, 166)


draw_crow(True).save(f'{ROOT}/enemies/crow_0.png')
draw_crow(False).save(f'{ROOT}/enemies/crow_1.png')


# 6. Doll enemy: eerie patched button-eye fox doll
def draw_doll(frame=0):
    d = recolor_rgba(hero0, (194, 152, 164), amount=0.82, brightness=0.92, contrast=1.18)
    # Add dark stitched button eyes & X stitch on cheek
    dd = ImageDraw.Draw(d)
    # On hero_idle 256x256, eye sits around (148, 102)
    dd.ellipse((136, 92, 158, 114), fill=(26, 16, 28, 255), outline=(232, 212, 198, 255), width=2)
    dd.line([(142, 98), (152, 108)], fill=(232, 212, 198, 255), width=2)
    dd.line([(152, 98), (142, 108)], fill=(232, 212, 198, 255), width=2)
    if frame == 1:
        d = d.rotate(-7, resample=Image.BICUBIC, center=(128, 246))
    return fit_canvas(192, 192, d, 184, 152, 152)


draw_doll(0).save(f'{ROOT}/enemies/doll_0.png')
draw_doll(1).save(f'{ROOT}/enemies/doll_1.png')


# 7. Boss 1: Teacup Lady (porcelain fairytale horror with cracked mask, lace collar, red ribbon, dark tea)
def draw_teacup_lady(attack=False):
    S = 768
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    porc = (232, 220, 206, 255)
    porc_sh = (168, 152, 162, 255)
    gold = (196, 158, 92, 255)
    ribbon = (152, 42, 54, 255)
    tea = (88, 32, 28, 255)
    ink = (30, 18, 32, 255)

    # Floating tattered tea-cloth cloak behind saucer
    d.polygon([(140, 560), (628, 560), (664, 728), (540, 690), (440, 738), (330, 696), (220, 736), (104, 718)],
              fill=(72, 44, 64, 240))
    # Ornate saucer
    d.ellipse((74, 594, 694, 690), fill=porc_sh, outline=ink, width=8)
    d.ellipse((104, 602, 664, 668), fill=porc, outline=gold, width=6)
    # Teacup body (gothic curved silhouette)
    d.polygon([(156, 376), (612, 376), (534, 624), (234, 624)], fill=porc)
    d.ellipse((234, 566, 534, 658), fill=porc)
    # Shading on right side of cup
    d.polygon([(460, 384), (608, 384), (532, 620), (432, 620)], fill=(188, 174, 178, 180))
    # Gold ornamental filigree band on cup
    d.arc((184, 412, 584, 504), 10, 170, fill=gold, width=9)
    d.arc((216, 480, 552, 558), 12, 168, fill=gold, width=6)
    # Handle
    d.arc((534, 404, 714, 588), -82, 82, fill=ink, width=32)
    d.arc((542, 412, 706, 580), -80, 80, fill=porc, width=18)
    d.arc((548, 418, 700, 574), -78, 78, fill=gold, width=5)
    # Cup rim & dark sloshing tea
    d.ellipse((150, 344, 618, 434), fill=porc_sh, outline=ink, width=8)
    d.ellipse((166, 354, 602, 422), fill=tea)
    if attack:
        # Tea splash waves rising out of cup
        for sx, sh in [(210, 92), (310, 118), (470, 112), (552, 86)]:
            d.polygon([(sx - 28, 376), (sx, 376 - sh), (sx + 28, 376)], fill=(108, 34, 34, 240))
    # Lace collar around doll torso emerging from tea
    for i in range(11):
        lx = 248 + i * 27
        d.ellipse((lx - 18, 324, lx + 18, 372), fill=(242, 232, 218, 255), outline=(140, 118, 128, 255), width=3)
    # Crimson velvet bow
    d.polygon([(384, 336), (308, 294), (300, 364)], fill=ribbon, outline=ink, width=5)
    d.polygon([(384, 336), (460, 294), (468, 364)], fill=ribbon, outline=ink, width=5)
    d.ellipse((362, 314, 406, 358), fill=(184, 58, 68, 255), outline=ink, width=5)

    # Victorian dark bonnet & curls behind porcelain head
    d.ellipse((234, 72, 534, 324), fill=(52, 30, 50, 255), outline=ink, width=8)
    for (bx, by) in [(254, 152), (514, 152), (242, 236), (526, 236)]:
        d.ellipse((bx - 42, by - 46, bx + 42, by + 46), fill=(64, 38, 58, 255), outline=ink, width=6)
    # Porcelain doll head
    d.ellipse((268, 98, 500, 324), fill=porc, outline=ink, width=7)
    # Subtle cheek shadow
    d.ellipse((288, 224, 342, 254), fill=(214, 128, 138, 150))
    d.ellipse((426, 224, 480, 254), fill=(214, 128, 138, 150))
    # Cracked hollow porcelain eyes
    for ex in (338, 430):
        d.ellipse((ex - 28, 174, ex + 28, 226), fill=(22, 12, 26, 255))
        if attack:
            d.ellipse((ex - 10, 190, ex + 10, 210), fill=(255, 190, 110, 255))
        else:
            d.ellipse((ex - 7, 192, ex + 7, 206), fill=(238, 230, 216, 220))
    # Uncanny stitched smile
    d.arc((336, 232, 432, 294), 15, 165, fill=ink, width=7)
    for sx in range(350, 424, 18):
        d.line([(sx, 266), (sx, 286)], fill=ink, width=4)
    # Deep porcelain cracks on face & cup
    for cr in [
        [(286, 134), (324, 168), (308, 218), (332, 252)],
        [(472, 120), (446, 164), (464, 196)],
        [(244, 424), (288, 488), (264, 544)],
        [(520, 456), (484, 510), (504, 566)],
    ]:
        d.line(cr, fill=(84, 58, 74, 240), width=5)

    # Porcelain arms reaching out in attack
    if attack:
        d.polygon([(224, 356), (78, 284), (96, 252), (242, 318)], fill=porc, outline=ink, width=6)
        d.polygon([(544, 356), (690, 284), (672, 252), (526, 318)], fill=porc, outline=ink, width=6)

    im = apply_painterly(im, seed=301 + int(attack), outline_col=(24, 14, 28), outline_px=4, grain=0.18)
    if attack:
        im = im.rotate(-4, resample=Image.BICUBIC, center=(S // 2, int(S * 0.94)))
    return fit_canvas(384, 384, im, 372, 344, 344)


draw_teacup_lady(False).save(f'{ROOT}/bosses/teacup_lady_0.png')
draw_teacup_lady(True).save(f'{ROOT}/bosses/teacup_lady_1.png')


# Teacup projectile (cracked flying cup)
def draw_teacup_proj():
    S = 192
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((18, 128, 174, 166), fill=(176, 162, 168, 255), outline=(26, 16, 28, 255), width=5)
    d.polygon([(40, 62), (152, 62), (134, 144), (58, 144)], fill=(234, 224, 210, 255), outline=(26, 16, 28, 255), width=5)
    d.ellipse((46, 52, 146, 82), fill=(96, 34, 30, 255), outline=(26, 16, 28, 255), width=5)
    d.arc((126, 74, 180, 126), -80, 80, fill=(26, 16, 28, 255), width=12)
    d.arc((130, 78, 176, 122), -76, 76, fill=(234, 224, 210, 255), width=6)
    d.line([(68, 86), (86, 114), (74, 134)], fill=(86, 56, 70, 255), width=4)
    im = apply_painterly(im, seed=315, outline_col=(24, 14, 28), outline_px=2, grain=0.15)
    return fit_canvas(96, 96, im, 86, 78, 84)


draw_teacup_proj().save(f'{ROOT}/projectiles/teacup_0.png')


# 8. Boss 2: Pendulum Knight (clockwork brass armor + tattered cloak + swinging pendulum blade)
def draw_pendulum_knight(attack=False):
    S = 768
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    brass = (188, 152, 86, 255)
    brass_dk = (118, 88, 48, 255)
    steel = (82, 84, 108, 255)
    cloak = (44, 36, 58, 255)
    ink = (22, 14, 26, 255)

    # Gear halo behind shoulders
    cx, cy = S // 2, 276
    R_out, R_in = 178, 140
    for i in range(12):
        a0 = math.radians(i * 30 - 7 + (15 if attack else 0))
        a1 = math.radians(i * 30 + 7 + (15 if attack else 0))
        pts = [
            (cx + math.cos(a0) * R_in, cy + math.sin(a0) * R_in),
            (cx + math.cos(a0) * R_out, cy + math.sin(a0) * R_out),
            (cx + math.cos(a1) * R_out, cy + math.sin(a1) * R_out),
            (cx + math.cos(a1) * R_in, cy + math.sin(a1) * R_in),
        ]
        d.polygon(pts, fill=brass_dk, outline=ink, width=5)
    d.ellipse((cx - R_in, cy - R_in, cx + R_in, cy + R_in), fill=brass, outline=ink, width=8)
    d.ellipse((cx - 98, cy - 98, cx + 98, cy + 98), fill=(32, 26, 42, 255), outline=ink, width=6)

    # Tattered knight cloak
    d.polygon([(204, 320), (564, 320), (636, 718), (522, 678), (444, 738), (384, 686), (312, 740), (226, 684), (132, 720)],
              fill=cloak, outline=ink, width=8)
    # Armored chestplate (clockface torso)
    d.polygon([(256, 300), (512, 300), (476, 560), (292, 560)], fill=steel, outline=ink, width=8)
    d.ellipse((308, 344, 460, 496), fill=(224, 212, 186, 255), outline=brass, width=12)
    # Clock hands on chest
    d.line([(384, 420), (384, 366)], fill=ink, width=8)
    d.line([(384, 420), (434, 434 if not attack else 388)], fill=ink, width=6)
    d.ellipse((372, 408, 396, 432), fill=brass_dk)
    # Pauldrons
    d.ellipse((196, 276, 316, 386), fill=brass, outline=ink, width=7)
    d.ellipse((452, 276, 572, 386), fill=brass, outline=ink, width=7)
    # Gothic pointed helmet
    d.polygon([(384, 78), (482, 206), (464, 312), (304, 312), (286, 206)], fill=steel, outline=ink, width=8)
    # Visor slit + glowing golden clockwork eyes
    d.rectangle((316, 214, 452, 248), fill=(18, 12, 24, 255))
    for ex in (354, 414):
        d.ellipse((ex - 16, 218, ex + 16, 244), fill=(255, 206, 102, 255))
        d.ellipse((ex - 5, 224, ex + 5, 238), fill=(255, 250, 220, 255))

    # Huge brass pendulum halberd swinging
    ang = math.radians(-52 if attack else 22)
    px0, py0 = 492, 380
    px1, py1 = px0 + int(math.cos(ang) * 260), py0 + int(math.sin(ang) * 260)
    d.line([(px0 - int(math.cos(ang) * 140), py0 - int(math.sin(ang) * 140)), (px1, py1)], fill=brass, width=16)
    d.ellipse((px1 - 58, py1 - 58, px1 + 58, py1 + 58), fill=brass, outline=ink, width=8)
    d.ellipse((px1 - 30, py1 - 30, px1 + 30, py1 + 30), fill=brass_dk, outline=ink, width=5)

    im = apply_painterly(im, seed=401 + int(attack), outline_col=(20, 12, 24), outline_px=4, grain=0.17)
    return fit_canvas(384, 384, im, 372, 344, 344)


draw_pendulum_knight(False).save(f'{ROOT}/bosses/pendulum_knight_0.png')
draw_pendulum_knight(True).save(f'{ROOT}/bosses/pendulum_knight_1.png')


# 9. Story figure: Sister (older fox girl derived from approved hero art so style matches 100%)
def make_sister():
    # Recolor cloak toward moonlit indigo-plum and scarf toward soft silver-rose, slightly taller
    s = hero_src.copy()
    arr = np.asarray(s).astype(np.float32)
    r, g, b, a = arr[..., 0], arr[..., 1], arr[..., 2], arr[..., 3]
    # Shift green cloak pixels (g > r and g > b) to moonlit plum-indigo
    is_green = (g > r * 1.05) & (g > b * 1.02) & (a > 30)
    arr[is_green, 0] = np.clip(g[is_green] * 0.76 + 18, 0, 255)
    arr[is_green, 1] = np.clip(b[is_green] * 0.74 + 12, 0, 255)
    arr[is_green, 2] = np.clip(g[is_green] * 1.08 + 26, 0, 255)
    # Shift bright red scarf to pale dusty lavender-rose
    is_red = (r > g * 1.45) & (r > b * 1.45) & (g < 110) & (a > 30)
    arr[is_red, 0] = np.clip(r[is_red] * 1.05 + 22, 0, 255)
    arr[is_red, 1] = np.clip(r[is_red] * 0.78 + 30, 0, 255)
    arr[is_red, 2] = np.clip(r[is_red] * 0.96 + 38, 0, 255)
    im = Image.fromarray(arr.astype(np.uint8), 'RGBA')
    # Flip horizontally so she faces the approaching heroine on the left, slightly taller
    im = ImageOps.mirror(im)
    bb = im.split()[-1].getbbox()
    im = im.crop(bb)
    im = im.resize((int(im.size[0] * 0.96), int(im.size[1] * 1.08)), Image.LANCZOS)
    # Add gentle warm moonlit aura behind her
    out = fit_canvas(256, 256, im, 246, 218, 210)
    glow = Image.new('RGBA', (256, 256), (0, 0, 0, 0))
    dg = ImageDraw.Draw(glow)
    dg.ellipse((42, 26, 214, 244), fill=(224, 206, 255, 62))
    glow = glow.filter(ImageFilter.GaussianBlur(18))
    glow.alpha_composite(out)
    return glow


make_sister().save(f'{ROOT}/story/sister.png')


# 10. Four ability relics (128x128 storybook painterly icons)
def make_relic(kind):
    S = 256
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    ink = (26, 16, 30, 255)
    if kind == 'ab_dash':
        # Wind feather (silver-cyan)
        glow_col = (130, 214, 240, 95)
        d.polygon([(46, 212), (96, 118), (186, 40), (212, 62), (166, 152), (76, 196)], fill=(182, 232, 246, 255), outline=ink, width=6)
        d.line([(42, 216), (200, 52)], fill=(246, 252, 255, 255), width=7)
        for t in (0.35, 0.55, 0.72):
            x = int(46 + 150 * t); y = int(212 - 156 * t)
            d.line([(x, y), (x - 24, y - 16)], fill=(96, 154, 184, 220), width=4)
            d.line([(x, y), (x + 22, y + 18)], fill=(96, 154, 184, 220), width=4)
    elif kind == 'ab_double':
        # Dandelion seed-feather (warm moonlight gold & pearl)
        glow_col = (248, 222, 148, 95)
        d.line([(128, 220), (128, 108)], fill=(224, 206, 168, 255), width=7)
        d.ellipse((116, 198, 140, 226), fill=(198, 156, 94, 255), outline=ink, width=4)
        for ang in range(-75, 76, 15):
            r = math.radians(ang - 90)
            x1 = 128 + int(math.cos(r) * 86)
            y1 = 114 + int(math.sin(r) * 86)
            d.line([(128, 114), (x1, y1)], fill=(252, 244, 220, 245), width=4)
            d.ellipse((x1 - 7, y1 - 7, x1 + 7, y1 + 7), fill=(255, 242, 196, 255))
    elif kind == 'ab_climb':
        # Briar vine clasp (thorny rose-emerald vine)
        glow_col = (196, 96, 128, 95)
        d.arc((44, 44, 212, 212), 0, 360, fill=(72, 118, 88, 255), width=22)
        d.arc((54, 54, 202, 202), 0, 360, fill=(104, 158, 116, 255), width=8)
        for a in range(0, 360, 45):
            r = math.radians(a)
            bx, by = 128 + int(math.cos(r) * 80), 128 + int(math.sin(r) * 80)
            tx, ty = 128 + int(math.cos(r + 0.16) * 108), 128 + int(math.sin(r + 0.16) * 108)
            d.polygon([(bx - 8, by - 8), (tx, ty), (bx + 8, by + 8)], fill=(176, 56, 78, 255), outline=ink, width=4)
        d.ellipse((104, 104, 152, 152), fill=(186, 58, 84, 255), outline=ink, width=5)
    else:  # ab_candle
        # Black candle with pale spectral blue flame
        glow_col = (138, 182, 255, 105)
        d.ellipse((68, 206, 188, 234), fill=(144, 118, 76, 255), outline=ink, width=5)
        d.rectangle((100, 106, 156, 216), fill=(40, 32, 48, 255), outline=ink, width=6)
        d.ellipse((100, 98, 156, 118), fill=(62, 50, 74, 255), outline=ink, width=5)
        # Dripping wax
        d.rounded_rectangle((136, 110, 150, 162), radius=6, fill=(56, 46, 68, 255))
        # Blue ghost flame
        d.polygon([(128, 28), (156, 74), (128, 104), (100, 74)], fill=(134, 206, 255, 255), outline=ink, width=4)
        d.polygon([(128, 48), (142, 76), (128, 96), (114, 76)], fill=(236, 248, 255, 255))

    im = apply_painterly(im, seed=500 + hash(kind) % 97, outline_col=(24, 14, 28), outline_px=3, grain=0.14)
    glow = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    dg = ImageDraw.Draw(glow)
    dg.ellipse((34, 34, S - 34, S - 34), fill=glow_col)
    glow = glow.filter(ImageFilter.GaussianBlur(20))
    glow.alpha_composite(im)
    return glow.resize((128, 128), Image.LANCZOS)


for rk in ['ab_dash', 'ab_double', 'ab_climb', 'ab_candle']:
    make_relic(rk).save(f'{ROOT}/items/{rk}.png')

print('All polished derived assets and seamless tiles generated.')
