#!/usr/bin/env python3
"""
Descarrega as alturas reais do terreno (dados SRTM/NASA, via "terrain tiles" publicos da
Amazon: elevation-tiles-prod) para a zona de um mapa do ConduzPT e grava:
  - <mapa>_alturas.bin : grelha de alturas (float32, metros acima do mar), linha a linha
  - acrescenta ao <mapa>.json a chave "terrain" com a posicao e o tamanho da grelha

Uso:
    python3 alturas.py chelas.json [passo_em_metros=5]

Precisa de: pip install pillow
"""
import io
import json
import math
import os
import struct
import sys
import urllib.request

from PIL import Image

ZOOM = 14
URL = "https://elevation-tiles-prod.s3.amazonaws.com/terrarium/{z}/{x}/{y}.png"


def tile_xy(lat, lon, z):
    n = 2 ** z
    x = (lon + 180.0) / 360.0 * n
    y = (1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n
    return x, y


def main():
    path = sys.argv[1]
    step = float(sys.argv[2]) if len(sys.argv) > 2 else 5.0
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    lat0 = data["origin"]["lat"]
    lon0 = data["origin"]["lon"]
    b = data["bounds"]
    margin = 60.0
    x_min, x_max = b["min_x"] - margin, b["max_x"] + margin
    z_min, z_max = b["min_z"] - margin, b["max_z"] + margin
    mlat = 110574.0
    mlon = 111320.0 * math.cos(math.radians(lat0))

    def to_latlon(x, z):
        return lat0 - z / mlat, lon0 + x / mlon

    # Mosaicos necessarios
    corners = [to_latlon(x_min, z_min), to_latlon(x_max, z_max)]
    xs = [tile_xy(la, lo, ZOOM)[0] for la, lo in corners]
    ys = [tile_xy(la, lo, ZOOM)[1] for la, lo in corners]
    tiles = {}
    for tx in range(int(min(xs)), int(max(xs)) + 1):
        for ty in range(int(min(ys)), int(max(ys)) + 1):
            url = URL.format(z=ZOOM, x=tx, y=ty)
            req = urllib.request.Request(url, headers={"User-Agent": "ConduzPT-prototipo/0.1"})
            with urllib.request.urlopen(req, timeout=60) as r:
                tiles[(tx, ty)] = Image.open(io.BytesIO(r.read())).convert("RGB")
            print("mosaico", tx, ty)

    def elev_at(lat, lon):
        fx, fy = tile_xy(lat, lon, ZOOM)
        tx, ty = int(fx), int(fy)
        px = (fx - tx) * 256.0 - 0.5
        py = (fy - ty) * 256.0 - 0.5

        def raw(ix, iy):
            # pixel (pode cair no mosaico vizinho)
            ttx, tty = tx, ty
            while ix < 0:
                ix += 256
                ttx -= 1
            while ix > 255:
                ix -= 256
                ttx += 1
            while iy < 0:
                iy += 256
                tty -= 1
            while iy > 255:
                iy -= 256
                tty += 1
            img = tiles.get((ttx, tty))
            if img is None:
                return 0.0
            r, g, bb = img.getpixel((ix, iy))
            return (r * 256.0 + g + bb / 256.0) - 32768.0

        x0, y0 = math.floor(px), math.floor(py)
        ax, ay = px - x0, py - y0
        h00 = raw(x0, y0)
        h10 = raw(x0 + 1, y0)
        h01 = raw(x0, y0 + 1)
        h11 = raw(x0 + 1, y0 + 1)
        return (h00 * (1 - ax) + h10 * ax) * (1 - ay) + (h01 * (1 - ax) + h11 * ax) * ay

    nx = int((x_max - x_min) / step) + 1
    nz = int((z_max - z_min) / step) + 1
    heights = []
    for j in range(nz):
        z = z_min + j * step
        for i in range(nx):
            x = x_min + i * step
            la, lo = to_latlon(x, z)
            heights.append(max(elev_at(la, lo), 0.0))   # o mar/rio fica a 0
    out_bin = os.path.splitext(path)[0] + "_alturas.bin"
    with open(out_bin, "wb") as f:
        f.write(struct.pack("<%df" % len(heights), *heights))
    data["terrain"] = {"file": "res://" + os.path.basename(out_bin), "x0": round(x_min, 2), "z0": round(z_min, 2),
                       "step": step, "nx": nx, "nz": nz, "min": round(min(heights), 2), "max": round(max(heights), 2)}
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(f"Grelha {nx} x {nz} (passo {step} m), alturas {min(heights):.1f} a {max(heights):.1f} m -> {out_bin}")


if __name__ == "__main__":
    main()
