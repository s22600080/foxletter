#!/usr/bin/env python3
"""Derive placeholder/derived art from the approved generated art (quota-safe).

Outputs are deterministic PIL transforms/crops/composites of generated sources
(hero_idle / title_key / zone backgrounds). They are temporary stand-ins for the
frames the daily image quota could not produce and can be replaced later by
regenerating the same paths.
"""
from PIL import Image, ImageDraw, ImageFilter, ImageOps, ImageChops, ImageEnhance
import numpy as np, os, math

ROOT = '/home/ubuntu/foxletter/assets/fox'
ART = '/home/ubuntu/art_src'
os.makedirs(f'{ROOT}/enemies', exist_ok=True)
os.makedirs(f'{ROOT}/projectiles', exist_ok=True)
os.makedirs(f'{ROOT}/items', exist_ok=True)
os.makedirs(f'{ROOT}/story', exist_ok=True)
os.makedirs(f'{ROOT}/ui', exist_ok=True)
os.makedirs(f'{ROOT}/hero', exist_ok=True)


def fit(canvas_w, canvas_h, img, base_y, max_h, max_w, center_x=None):
    """Scale img to fit max_h/max_w, paste so bottom sits at base_y, bbox centered."""
    a = img.split()[-1]
    bb = a.getbbox()
    if bb:
        img = img.crop(bb)
    s = min(max_h / img.size[1], max_w / img.size[0])
    img = img.resize((max(1, int(img.size[0] * s)), max(1, int(img.size[1] * s))), Image.LANCZOS)
    cx = center_x if center_x is not None else canvas_w // 2
    out = Image.new('RGBA', (canvas_w, canvas_h), (0, 0, 0, 0))
    out.alpha_composite(img, (cx - img.size[0] // 2, base_y - img.size[1]))
    return out


def lum_key(img, lo, hi, smooth=1.6):
    rgb = np.asarray(img.convert('RGB')).astype(np.float32) / 255.0
    lum = 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]
    a = np.clip((lum - lo) / (hi - lo), 0, 1) ** smooth
    out = np.dstack([rgb, a])
    return Image.fromarray((out * 255).astype(np.uint8), 'RGBA')


def tint(img, color, amount=1.0, keep_lum=True):
    """Recolor toward color preserving luminance detail."""
    g = ImageOps.grayscale(img)
    col = Image.new('RGB', img.size, color)
    if keep_lum:
        lum = ImageEnhance.Contrast(g).enhance(1.15)
        tinted = Image.composite(col, Image.new('RGB', img.size, (0, 0, 0)), lum)
        tinted = ImageChops.add(tinted, Image.merge('RGB', (lum.point(lambda v: v * 0.55),) * 3))
    else:
        tinted = col
    tinted = ImageEnhance.Color(tinted).enhance(0.9)
    rgb = Image.blend(img.convert('RGB'), tinted, amount)
    out = rgb.convert('RGBA')
    out.putalpha(img.split()[-1])
    return out


def rot_anchor(img, deg, scale=(1, 1), base_y=246):
    """Rotate/scale about the feet anchor (center-x, base_y) inside the same canvas."""
    w, h = img.size
    sx, sy = scale
    sc = img.resize((max(1, int(w * sx)), max(1, int(h * sy))), Image.LANCZOS)
    r = sc.rotate(deg, resample=Image.BICUBIC, center=(w // 2, base_y), expand=False)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    out.alpha_composite(r, (0, 0))
    return out


title = Image.open(f'{ART}/title_key.png').convert('RGB')
K = 2816 / 900
hero0 = Image.open(f'{ROOT}/hero/idle_0.png').convert('RGBA')
run = [Image.open(f'{ROOT}/hero/run_{i:02d}.png').convert('RGBA') for i in range(6)]


def norm_height(img, target_h, base_y=246):
    a = img.split()[-1]
    bb = a.getbbox()
    if not bb:
        return img
    h = bb[3] - bb[1]
    s = target_h / h
    if abs(s - 1.0) < 0.03:
        return img
    w = img.size[0]
    out = Image.new('RGBA', img.size, (0, 0, 0, 0))
    nw, nh = int(w * s), int(img.size[1] * s)
    sc = img.resize((nw, nh), Image.LANCZOS)
    # keep feet at base_y and bbox center x at canvas center
    cx = (bb[0] + bb[2]) / 2
    px = int(w // 2 - cx * s)
    py = int(base_y - bb[3] * s)
    out.alpha_composite(sc, (px, py))
    return out


_h0 = hero0.split()[-1].getbbox()
_h0 = _h0[3] - _h0[1]
for _i in range(6):
    run[_i].save(f'{ROOT}/hero/run_{_i:02d}.png')
    run[_i] = norm_height(run[_i], _h0 * 0.97)
    run[_i].save(f'{ROOT}/hero/run_{_i:02d}.png')
woods = Image.open(f'{ROOT}/zones/woods_bg.png').convert('RGB')
tower = Image.open(f'{ROOT}/zones/tower_bg.png').convert('RGB')


def tcrop(x0, y0, x1, y1):
    return title.crop((int(x0 * K), int(y0 * K), int(x1 * K), int(y1 * K)))


# ---------- hero missing states (derived poses) ----------
hero0.save(f'{ROOT}/hero/jump_0.png')
rot_anchor(hero0, 0, (0.9, 1.08)).save(f'{ROOT}/hero/jump_0.png')
rot_anchor(hero0, 0, (1.06, 0.93)).save(f'{ROOT}/hero/fall_0.png')
rot_anchor(run[3], 62, (1.0, 0.95)).save(f'{ROOT}/hero/dash_0.png')
rot_anchor(hero0, 9, (1.03, 0.97)).save(f'{ROOT}/hero/hurt_0.png')
rot_anchor(run[1], -6, (1.04, 1.0)).save(f'{ROOT}/hero/attack_0.png')
rot_anchor(run[4], 10, (1.08, 0.98)).save(f'{ROOT}/hero/attack_1.png')
rot_anchor(hero0, -8, (1.0, 1.0)).save(f'{ROOT}/hero/wall_0.png')

# ---------- ghost (title key ghost, luminosity keyed) ----------
gh = tcrop(45, 18, 160, 142)
g = lum_key(gh, 0.24, 0.62, 1.2)
g = tint(g, (205, 212, 235), 0.55)
glow = g.filter(ImageFilter.GaussianBlur(8))
big = Image.new('RGBA', g.size, (0, 0, 0, 0))
big.alpha_composite(glow); big.alpha_composite(g)
ghost = fit(192, 192, big, 184, 150, 150)
ghost.save(f'{ROOT}/enemies/ghost_0.png')
# frame 1: slightly stretched + eyes (no new eyes) -> just vertical squash
a = ghost.split()[-1]; bb = a.getbbox(); body = ghost.crop(bb)
wob = Image.new('RGBA', ghost.size, (0, 0, 0, 0))
sw = body.resize((int(body.size[0] * 1.05), int(body.size[1] * 0.96)), Image.LANCZOS)
wob.alpha_composite(sw, (96 - sw.size[0] // 2, 184 - sw.size[1]))
wob.save(f'{ROOT}/enemies/ghost_1.png')
# ghost NPC: larger, softer, blue
np_ = fit(256, 256, big, 246, 210, 200)
np_.save(f'{ROOT}/story/ghost_npc.png')

# ---------- imp: fire wisp from title key ----------
fl = tcrop(152, 48, 203, 102)
f = lum_key(fl, 0.35, 0.85, 1.0)
f = tint(f, (255, 150, 60), 0.25)
imp = fit(192, 192, f, 184, 120, 120)
imp.save(f'{ROOT}/enemies/imp_0.png')
imp2 = rot_anchor(imp, 0, (1.05, 0.95), base_y=184)
imp2.save(f'{ROOT}/enemies/imp_1.png')

# ---------- doll: faded toy copy of the fox ----------
doll = tint(hero0, (214, 170, 170), 0.78)
doll = ImageEnhance.Brightness(doll).enhance(0.92)
# stitched button eye: darken a small patch near head (approx 40% height)
doll_s = fit(192, 192, doll, 184, 150, 150)
d = ImageDraw.Draw(doll_s)
doll_s.save(f'{ROOT}/enemies/doll_0.png')
doll_t = rot_anchor(doll_s, 4, (1.02, 0.98), base_y=184)
doll_t.save(f'{ROOT}/enemies/doll_1.png')

# ---------- crow: birds from the tower background ----------
crows = []
for (x0, y0, x1, y1) in [(805, 525, 870, 572), (1060, 548, 1125, 598)]:
    c = tower.crop((x0, y0, x1, y1))
    rgb = np.asarray(c).astype(np.float32)
    dark = np.clip((40 - rgb.mean(axis=2)) / 30.0, 0, 1)
    # alpha from darkness (crow is near-black on purple mist)
    out = np.dstack([np.full(rgb.shape[:2], 24.0), np.full(rgb.shape[:2], 18.0), np.full(rgb.shape[:2], 30.0), dark])
    crows.append(Image.fromarray(out.astype(np.uint8), 'RGBA'))
cr = max(crows, key=lambda i: sum(i.split()[-1].getdata()))
cr = cr.resize((cr.size[0] * 3, cr.size[1] * 3), Image.LANCZOS).filter(ImageFilter.UnsharpMask(2, 120, 2))
crow0 = fit(192, 192, cr, 184, 70, 120)
crow0.save(f'{ROOT}/enemies/crow_0.png')
crow1 = rot_anchor(crow0, 0, (1.0, 0.82), base_y=184)
flap = Image.new('RGBA', crow0.size, (0, 0, 0, 0))
aa = crow1.split()[-1]; bb = aa.getbbox()
if bb:
    fl = crow1.crop(bb)
    fl = fl.resize((int(fl.size[0] * 0.92), int(fl.size[1] * 0.75)), Image.LANCZOS)
    flap.alpha_composite(fl, (96 - fl.size[0] // 2, 184 - fl.size[1]))
flap.save(f'{ROOT}/enemies/crow_1.png')

# ---------- pendulum knight: brass gear from tower bg ----------
gear = tower.crop((500, 170, 860, 530))
g = gear.convert('RGB')
rgb = np.asarray(g).astype(np.float32)
lum = rgb.mean(axis=2)
a = np.clip((lum - 70) / 70.0, 0, 1)
mask = Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1))
gearrgba = g.convert('RGBA'); gearrgba.putalpha(mask)
# eyes on the gear hub
gearrgba = gearrgba.resize((gearrgba.size[0] * 2, gearrgba.size[1] * 2), Image.LANCZOS)
gd = ImageDraw.Draw(gearrgba)
cx, cy = gearrgba.size[0] // 2, gearrgba.size[1] // 2
for ex in (-34, 34):
    gd.ellipse((cx + ex - 22, cy - 16, cx + ex + 22, cy + 16), fill=(30, 10, 20, 255))
    gd.ellipse((cx + ex - 8, cy - 6, cx + ex + 8, cy + 6), fill=(255, 210, 120, 255))
knight = fit(384, 384, gearrgba, 372, 330, 330)
knight.save(f'{ROOT}/bosses/pendulum_knight_0.png')
knight_r = knight.rotate(18, resample=Image.BICUBIC, center=(192, 192))
knight_r.save(f'{ROOT}/bosses/pendulum_knight_1.png')

# ---------- teacup lady: paper-cut composite ----------
W = H = 384
tl = Image.new('RGBA', (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(tl)
porc = (236, 226, 214, 255); shade = (176, 160, 166, 255); rim = (120, 90, 110, 255)
tea = (120, 60, 40, 255); lace = (245, 236, 220, 255)
# saucer
d.ellipse((40, 318, 344, 368), fill=shade); d.ellipse((60, 322, 324, 356), fill=porc)
# cup body (trapezoid)
d.polygon([(84, 190), (300, 190), (262, 330), (122, 330)], fill=porc)
d.ellipse((122, 300, 262, 360), fill=porc)
# tea surface
d.ellipse((96, 182, 288, 230), fill=tea); d.ellipse((104, 186, 280, 222), fill=(96, 44, 30, 255))
# rim
d.ellipse((88, 176, 296, 226), outline=rim, width=6)
# handle
d.arc((250, 210, 356, 300), -80, 80, fill=rim, width=18); d.arc((258, 218, 346, 292), -80, 80, fill=porc, width=8)
# lace trim
for i in range(9):
    x = 110 + i * 22
    d.arc((x - 12, 316, x + 12, 340), 0, 180, fill=lace, width=5)
# neck + doll head
d.rectangle((176, 150, 208, 196), fill=shade)
d.ellipse((128, 40, 256, 168), fill=porc)
d.ellipse((116, 34, 156, 74), fill=porc); d.ellipse((228, 34, 268, 74), fill=porc)  # hair buns
# hair curls
for (hx, hy) in [(142, 52), (242, 52), (192, 30)]:
    d.ellipse((hx - 18, hy - 18, hx + 18, hy + 18), fill=(70, 40, 60, 255))
# eyes
d.ellipse((152, 84, 184, 116), fill=(250, 248, 240, 255)); d.ellipse((208, 84, 240, 116), fill=(250, 248, 240, 255))
d.ellipse((163, 94, 173, 106), fill=(20, 10, 20, 255)); d.ellipse((219, 94, 229, 106), fill=(20, 10, 20, 255))
# rosy cheeks + cracked smile
d.ellipse((142, 118, 170, 132), fill=(220, 140, 150, 200)); d.ellipse((214, 118, 242, 132), fill=(220, 140, 150, 200))
d.arc((170, 118, 214, 146), 20, 160, fill=(60, 20, 30, 255), width=4)
# crack lines
for pts in [[(132, 60), (150, 92), (138, 120)], [(250, 70), (236, 104), (252, 140)], [(190, 150), (200, 168)]]:
    d.line(pts, fill=(110, 80, 95, 255), width=3)
tl = tl.filter(ImageFilter.SMOOTH)
tl.save(f'{ROOT}/bosses/teacup_lady_0.png')
tl2 = tl.copy(); d2 = ImageDraw.Draw(tl2)
# frame 1: tea sloshing + angry brows
d2.ellipse((104, 170, 280, 214), fill=tea)
d2.rectangle((148, 96, 188, 106), fill=(70, 40, 60, 255))
d2.rectangle((204, 96, 244, 106), fill=(70, 40, 60, 255))
tl2.rotate(3, resample=Image.BICUBIC, center=(192, 372)).save(f'{ROOT}/bosses/teacup_lady_1.png')

# ---------- teacup projectile ----------
p = Image.new('RGBA', (96, 96), (0, 0, 0, 0)); dp = ImageDraw.Draw(p)
dp.ellipse((8, 64, 88, 86), fill=shade)
dp.polygon([(24, 34), (72, 34), (66, 76), (30, 76)], fill=porc)
dp.ellipse((28, 30, 68, 46), fill=tea)
dp.arc((64, 40, 92, 66), -70, 70, fill=rim, width=5)
dp.ellipse((34, 40, 44, 50), fill=(20, 10, 20, 255)); dp.ellipse((54, 40, 64, 50), fill=(20, 10, 20, 255))
p.save(f'{ROOT}/projectiles/teacup_0.png')

# ---------- letters (torn page + ink glyph) ----------
pp = tcrop(327, 142, 369, 194)
pg = lum_key(pp, 0.45, 0.78, 1.0)
rgb = np.asarray(pg).astype(np.float32)
rgb[..., :3] = rgb[..., :3] * 0.3 + np.array([232, 218, 188]) * 0.7
pg = Image.fromarray(rgb.astype(np.uint8), 'RGBA')
pg = fit(128, 128, pg, 118, 104, 104)
pg.save(f'{ROOT}/items/letter.png')

# ---------- candle checkpoint (lit / unlit) ----------
def candle(lit):
    im = Image.new('RGBA', (128, 256), (0, 0, 0, 0)); dc = ImageDraw.Draw(im)
    dc.ellipse((22, 236, 106, 252), fill=(40, 28, 44, 255))
    dc.rectangle((30, 232, 98, 246), fill=(92, 70, 84, 255))
    dc.polygon([(48, 232), (80, 232), (74, 212), (54, 212)], fill=(70, 54, 64, 255))
    dc.rectangle((56, 208, 72, 230), fill=(80, 62, 72, 255))
    dc.rectangle((56, 120, 72, 208), fill=(238, 226, 206, 255))  # wax
    dc.rectangle((56, 120, 72, 208), outline=(180, 160, 150, 255), width=2)
    dc.ellipse((56, 116, 72, 128), fill=(246, 236, 220, 255))
    dc.line([(64, 118), (64, 108)], fill=(30, 24, 30, 255), width=3)
    if lit:
        fl = Image.new('RGBA', (128, 256), (0, 0, 0, 0)); df = ImageDraw.Draw(fl)
        df.ellipse((46, 76, 82, 112), fill=(255, 170, 80, 90))
        df.ellipse((54, 82, 74, 108), fill=(255, 190, 110, 160))
        df.polygon([(64, 74), (72, 96), (64, 110), (56, 96)], fill=(255, 214, 150, 255))
        df.ellipse((60, 96, 68, 106), fill=(255, 250, 220, 255))
        fl = fl.filter(ImageFilter.GaussianBlur(1.2))
        im.alpha_composite(fl)
        glow = Image.new('RGBA', im.size, (0, 0, 0, 0)); dg = ImageDraw.Draw(glow)
        dg.ellipse((34, 64, 94, 124), fill=(255, 160, 70, 70))
        glow = glow.filter(ImageFilter.GaussianBlur(12))
        base = Image.new('RGBA', im.size, (0, 0, 0, 0)); base.alpha_composite(glow); base.alpha_composite(im)
        im = base
    return im

candle(True).save(f'{ROOT}/ui/candle_checkpoint_1.png')
candle(False).save(f'{ROOT}/ui/candle_checkpoint_0.png')

# ---------- ability / ui glyphs drawn in code; favicon already done ----------
print('derived assets written')
