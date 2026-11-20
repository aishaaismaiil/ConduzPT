"""Desenha texturas de Lisboa por codigo (sem fotografias), todas sem costuras (seamless).

    python3 tools/texturas_codigo.py pasta_saida

Faz: calcada_cor.jpg + calcada_relevo.jpg (normal map a condizer), calcada_ondas.jpg,
azulejo_azul.jpg, azulejo_verde.jpg, telhado_lisboa.jpg.
"""
import sys
import os
import numpy as np
from PIL import Image, ImageFilter

N = 1024
rng = np.random.default_rng(7)


def voronoi(n_cells, size=N, jitter=0.85):
    """Pedras irregulares: Voronoi numa grelha com volta (sem costuras).
    Devolve (id da pedra, distancia ao bordo) por pixel."""
    g = int(np.sqrt(n_cells))
    cs = size / g
    pts = []
    for j in range(g):
        for i in range(g):
            pts.append(((i + 0.5 + (rng.random() - 0.5) * jitter) * cs, (j + 0.5 + (rng.random() - 0.5) * jitter) * cs))
    pts = np.array(pts)
    # copias a volta para nao haver costuras
    allp = []
    for oy in (-size, 0, size):
        for ox in (-size, 0, size):
            allp.append(pts + [ox, oy])
    allp = np.concatenate(allp)
    ids = np.tile(np.arange(len(pts)), 9)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    best1 = np.full((size, size), 1e9, np.float32)
    best2 = np.full((size, size), 1e9, np.float32)
    bid = np.zeros((size, size), np.int32)
    for k, (px, py) in enumerate(allp):
        if px < -cs * 2 or px > size + cs * 2 or py < -cs * 2 or py > size + cs * 2:
            continue
        d = (xx - px) ** 2 + (yy - py) ** 2
        closer = d < best1
        best2 = np.where(closer, best1, np.minimum(best2, d))
        best1 = np.where(closer, d, best1)
        bid = np.where(closer, ids[k], bid)
    edge = (np.sqrt(best2) - np.sqrt(best1)) / 2.0
    return bid, edge, len(pts)


def noise(size=N, scale=8, octaves=4):
    out = np.zeros((size, size), np.float32)
    amp = 1.0
    for o in range(octaves):
        s = scale * (2 ** o)
        small = rng.random((s, s)).astype(np.float32)
        img = Image.fromarray((small * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC)
        # bicubico com volta: repetir e cortar para nao haver costura
        tile = np.tile(small, (3, 3))
        big = Image.fromarray((tile * 255).astype(np.uint8)).resize((size * 3, size * 3), Image.BICUBIC)
        out += np.asarray(big, np.float32)[size:2 * size, size:2 * size] / 255.0 * amp
        amp *= 0.5
    return out / out.max()


def normal_from_height(h, strength=4.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.dstack([-gx, gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(arr, path):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(path, quality=90)
    print("feito:", path)


def calcada(out, ondas=False):
    bid, edge, n = voronoi(22 * 22)
    tint = rng.random(n).astype(np.float32)
    nz = noise(scale=16)
    base = np.array([214, 208, 192], np.float32)
    stone = base[None, None, :] * (0.86 + 0.14 * tint[bid])[..., None] * (0.92 + 0.10 * nz)[..., None]
    # pedras pretas (basalto) em ondas, como no Rossio
    if ondas:
        yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
        w = np.sin(xx / N * 2 * np.pi * 2 + np.sin(yy / N * 2 * np.pi) * 2.2)
        # a cor e decidida por pedra (centro da pedra), para as pedras nao ficarem meio pretas
        dark_cell = np.zeros(n, bool)
        for k in range(n):
            m = bid == k
            if m.any():
                dark_cell[k] = w[m].mean() > 0.55
        black = np.array([48, 48, 52], np.float32)
        stone = np.where(dark_cell[bid][..., None], black[None, None, :] * (0.85 + 0.3 * tint[bid])[..., None], stone)
    mortar = np.clip(edge / 3.0, 0, 1)
    gap = np.array([95, 90, 82], np.float32)
    col = gap * (1 - mortar[..., None]) + stone * mortar[..., None]
    save(col, out)
    if not ondas:
        h = np.clip(edge / 9.0, 0, 1) ** 0.5 * (0.8 + 0.2 * tint[bid])
        h = np.asarray(Image.fromarray((h * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255.0
        save(normal_from_height(h, 6.0), out.replace("calcada_cor", "calcada_relevo"))


def azulejo(out, kind):
    tiles = 4
    ts = N // tiles
    yy, xx = np.mgrid[0:ts, 0:ts].astype(np.float32) / ts
    u, v = xx - 0.5, yy - 0.5
    r = np.sqrt(u * u + v * v)
    if kind == "azul":
        white = np.array([236, 236, 228], np.float32)
        blue = np.array([28, 62, 140], np.float32)
        # padrao geometrico: estrela de 4 pontas + quartos de circulo nos cantos (forma rosetas entre azulejos)
        star = (np.abs(u) + np.abs(v) < 0.22) | ((np.abs(u) < 0.045) & (np.abs(v) < 0.42)) | ((np.abs(v) < 0.045) & (np.abs(u) < 0.42))
        corner = np.minimum.reduce([np.hypot(xx - a, yy - b) for a in (0, 1) for b in (0, 1)])
        ring = (np.abs(corner - 0.3) < 0.035) | (corner < 0.12)
        dot = np.abs(r - 0.32) < 0.02
        m = star | ring | dot
        tile = np.where(m[..., None], blue, white)
    else:
        green = np.array([34, 112, 74], np.float32)
        # relevo: losango central em alto relevo (mais claro em cima, mais escuro em baixo)
        # azulejo vidrado com bordos boleados (almofada), luz de cima-esquerda e reflexo
        ed = np.minimum(np.minimum(xx, 1 - xx), np.minimum(yy, 1 - yy))
        hgt = np.clip(ed / 0.09, 0, 1) ** 0.7 + 0.15 * np.clip((0.2 - r) / 0.2, 0, 1)
        gx = np.roll(hgt, -2, 1) - np.roll(hgt, 2, 1)
        gy = np.roll(hgt, -2, 0) - np.roll(hgt, 2, 0)
        light = np.clip(1.0 - (gx * 0.8 + gy * 1.0) * 4.0, 0.55, 1.5)
        glaze = 0.9 + 0.18 * noise(size=ts, scale=4)
        tile = green[None, None, :] * (light * glaze)[..., None]
        glint = np.clip(1 - np.hypot((u + 0.2) * 0.6, v + 0.25) / 0.12, 0, 1) ** 2 * 80
        tile += glint[..., None]
    # junta entre azulejos
    edge = np.minimum(np.minimum(xx, 1 - xx), np.minimum(yy, 1 - yy))
    grout = np.clip(edge / 0.012, 0, 1)
    tile = tile * grout[..., None] + np.array([200, 196, 186], np.float32) * (1 - grout[..., None])
    img = np.tile(tile, (tiles, tiles, 1))
    # pequenas variacoes de cor de azulejo para azulejo (feitos a mao)
    var = rng.random((tiles, tiles)).astype(np.float32)
    var = np.kron(var, np.ones((ts, ts), np.float32))
    img = img * (0.93 + 0.1 * var)[..., None] * (0.96 + 0.06 * noise(scale=32))[..., None]
    save(img, out)


def telhado(out):
    rows, cols = 10, 8
    rh, cw = N // rows, N // cols
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    col_i = (xx // cw).astype(int)
    off = (col_i % 2) * (rh / 2)
    yrow = (yy + off) % rh / rh
    xc = (xx % cw) / cw
    # telha de canudo: cilindro (claro no meio, escuro nas bordas) + sombra na sobreposicao
    cyl = np.sin(xc * np.pi) ** 0.6
    overlap = np.clip(yrow / 0.18, 0, 1)
    tint = rng.random((rows + 1, cols)).astype(np.float32)
    rid = ((yy + off) // rh).astype(int) % rows
    t = tint[rid, col_i]
    base = np.array([176, 88, 52], np.float32)
    c = base[None, None, :] * (0.55 + 0.5 * cyl)[..., None] * (0.55 + 0.45 * overlap)[..., None] * (0.85 + 0.25 * t)[..., None]
    moss = np.clip((noise(scale=6) - 0.62) * 4, 0, 1) * (1 - cyl) * 0.8
    c = c * (1 - moss[..., None]) + np.array([78, 92, 48], np.float32) * moss[..., None]
    c *= (0.92 + 0.12 * noise(scale=24))[..., None]
    save(c, out)


if __name__ == "__main__":
    o = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(o, exist_ok=True)
    calcada(os.path.join(o, "calcada_cor.jpg"))
    calcada(os.path.join(o, "calcada_ondas.jpg"), ondas=True)
    azulejo(os.path.join(o, "azulejo_azul.jpg"), "azul")
    azulejo(os.path.join(o, "azulejo_verde.jpg"), "verde")
    telhado(os.path.join(o, "telhado_lisboa.jpg"))
