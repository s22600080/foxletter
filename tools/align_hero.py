from PIL import Image

ROOT = '/home/ubuntu/foxletter/assets/fox/hero'
targets = {
    'idle_0': 200, 'idle_1': 200, 'run_00': 194, 'run_01': 194, 'run_02': 194, 'run_03': 194,
    'run_04': 194, 'run_05': 194, 'jump_0': 206, 'fall_0': 190, 'dash_0': None,
    'hurt_0': 196, 'attack_0': 196, 'attack_1': 196, 'wall_0': 200,
}
for name, th in targets.items():
    im = Image.open(f'{ROOT}/{name}.png').convert('RGBA')
    bb = im.split()[-1].getbbox()
    if not bb:
        print('EMPTY', name)
        continue
    if th:
        h = bb[3] - bb[1]
        s = th / h
        im = im.crop(bb).resize((max(1, int((bb[2] - bb[0]) * s)), max(1, int(h * s))), Image.LANCZOS)
        bb = im.split()[-1].getbbox()
    else:
        im = im.crop(bb)
    out = Image.new('RGBA', (256, 256), (0, 0, 0, 0))
    x = 128 - im.size[0] // 2
    y = 246 - im.size[1]
    out.alpha_composite(im, (x, y))
    out.save(f'{ROOT}/{name}.png')
    b = out.split()[-1].getbbox()
    print(name, b, out.size[0] // 2, (b[0] + b[2]) // 2)
