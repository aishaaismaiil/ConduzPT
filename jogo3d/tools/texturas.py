"""Prepara as camadas de textura (cor + relevo, 512 px, webp) e o ceu. python3 texturas.py pasta_polyhaven texturas_projeto saida"""
import sys, numpy as np
from PIL import Image
P, Q, O = sys.argv[1:4]
L = [('asphalt_04', .62, 0), ('cobblestone_floor_02', 1.0, 0), ('calcada', .93, 0), ('leafy_grass', 1, 1), ('grass_path_2', .95, 0), ('concrete_pavement', 1.15, 0), ('betao', 1.1, 0), ('white_plaster_02', None, 0), ('telhas', .95, 0), ('stone_tile_wall', None, 0), ('azulejo_azul', 1, 0), ('azulejo_verde', 1, 0), ('corrugated_iron', None, 0), ('large_grey_tiles', 1.15, 0), ('brown_mud_dry', 1, 0), ('beige_wall_001', None, 0)]
for i, (n, k, g) in enumerate(L):
    pr = n in ('calcada', 'betao', 'telhas', 'azulejo_azul', 'azulejo_verde'); az = 'azulejo' in n
    c = Image.open(f'{Q}/{n}.jpg' if az else f'{Q}/{n}_cor.jpg' if pr else f'{P}/{n}_c.jpg').convert('RGB').resize((512, 512), 3); a = np.asarray(c).astype('f4')
    if k is None:  # neutro: a cor vem do edificio
        l = a.mean(2, keepdims=True); l = 205 + (l - l.mean()) * (1.0 if n != 'white_plaster_02' else .9); a = np.repeat(l, 3, 2)
    else: a = a * k
    if g: a = a * [.62, .92, .42]
    if n == 'cobblestone_floor_02': a = a.mean(2, keepdims=True) * .35 + a * .65
    Image.fromarray(np.clip(a, 0, 255).astype('u1')).save(f'{O}/c{i}.webp', quality=82)
    if az: h = a.mean(2); gy, gx = np.gradient(h / 255 * 1.5); m = np.dstack([-gx * 127 + 128, gy * 127 + 128, np.full_like(gx, 255)])
    else: m = np.asarray(Image.open(f'{Q}/{n}_normal.jpg' if pr else f'{P}/{n}_n.jpg').convert('RGB').resize((512, 512), 3)).astype('f4')
    Image.fromarray(np.clip(m, 0, 255).astype('u1')).save(f'{O}/n{i}.webp', quality=86)
def hdr(f):
    d = open(f, 'rb').read(); i = d.index(b'\n\n') + 2; j = d.index(b'\n', i); w = d[i:j].split(); h, W = int(w[1]), int(w[3]); p = j + 1; o = np.empty((h, W, 4), 'u1')
    for y in range(h):
        p += 4
        for c in range(4):
            x = 0
            while x < W:
                n = d[p]; p += 1
                if n > 128: o[y, x:x + n - 128, c] = d[p]; x += n - 128; p += 1
                else: o[y, x:x + n, c] = np.frombuffer(d[p:p + n], 'u1'); x += n; p += n
    return o[..., :3] * np.exp2(o[..., 3:].astype('f4') - 136)
a = hdr(f'{Q}/ceu.hdr'); l = a.mean(2); y, x = np.unravel_index(l.argmax(), l.shape); H, W = l.shape
print('ceu', a.shape, 'sol az/el', round(x / W * 360, 1), round(90 - y / H * 180, 1), 'max', l.max(), 'mediana topo', np.median(a[:H // 2], axis=(0, 1)))
e = a / np.percentile(l[:H // 2], 60) * .42; t = np.clip(e / (1 + e * .28), 0, 1) ** (1 / 2.2); im = Image.fromarray((t * 255).astype('u1')); im.resize((2048, 1024), 3).save(f'{O}/ceu.webp', quality=88)
