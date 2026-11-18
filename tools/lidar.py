#!/usr/bin/env python3
"""
Usa o LiDAR da DGT (Direcao-Geral do Territorio, 2024, CC BY 4.0) para dar ao mapa:
  - a ALTURA REAL de cada predio (telhado - chao, medida a laser);
  - o TERRENO com a precisao do laser (substitui o <mapa>_alturas.bin do SRTM);
  - a altura real de cada arvore.

Uso:
    python3 lidar.py mapa.json pasta_com_os_tif

Os .tif sao blocos de 1 km "MDS-2m-..." (superficie: telhados, arvores) e "MDT-2m-..."
(terreno), em ETRS89 / PT-TM06 (EPSG:3763). Precisa de: pip install rasterio pyproj numpy
"""
import glob
import json
import math
import os
import struct
import sys

import numpy as np
import rasterio
from matplotlib.path import Path
from pyproj import Transformer
from rasterio.merge import merge


def mosaic(files):
    srcs = [rasterio.open(f) for f in files]
    arr, transform = merge(srcs, nodata=-999.0)
    for s in srcs:
        s.close()
    return arr[0], transform


def main():
    path = sys.argv[1]
    folder = sys.argv[2]
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    lat0, lon0 = data["origin"]["lat"], data["origin"]["lon"]
    mlat = 110574.0
    mlon = 111320.0 * math.cos(math.radians(lat0))
    to_pt = Transformer.from_crs("EPSG:4326", "EPSG:3763", always_xy=True)

    mds_files = sorted(glob.glob(os.path.join(folder, "MDS-2m-*.tif")))
    mdt_files = sorted(glob.glob(os.path.join(folder, "MDT-2m-*.tif")))
    mds, t_mds = mosaic(mds_files)
    mdt, t_mdt = mosaic(mdt_files)
    print(f"MDS: {len(mds_files)} blocos {mds.shape}  MDT: {len(mdt_files)} blocos {mdt.shape}")

    def sample(arr, tr, xs, zs):
        """Valor do raster nos pontos locais (x, z) do jogo; NaN fora ou sem dados."""
        lon = lon0 + np.asarray(xs) / mlon
        lat = lat0 - np.asarray(zs) / mlat
        ex, ny = to_pt.transform(lon, lat)
        col = ((ex - tr.c) / tr.a).astype(int)
        row = ((ny - tr.f) / tr.e).astype(int)
        ok = (row >= 0) & (row < arr.shape[0]) & (col >= 0) & (col < arr.shape[1])
        out = np.full(len(lon), np.nan, dtype=np.float32)
        v = arr[row[ok], col[ok]]
        v = np.where(v <= -900.0, np.nan, v)
        out[ok] = v
        return out

    # ---- 1. Terreno: substitui as alturas do SRTM pelas do laser (onde houver)
    t = data.get("terrain")
    if t:
        bin_path = os.path.join(os.path.dirname(os.path.abspath(path)), os.path.basename(t["file"].replace("res://", "")))
        nx, nz = t["nx"], t["nz"]
        old = np.frombuffer(open(bin_path, "rb").read(), dtype="<f4").reshape(nz, nx).copy()
        gx, gz = np.meshgrid(t["x0"] + np.arange(nx) * t["step"], t["z0"] + np.arange(nz) * t["step"])
        # media 3x3 (6 m) para suavizar pequenos defeitos do laser
        acc = np.zeros(nx * nz)
        cnt = np.zeros(nx * nz)
        for dx in (-2.0, 0.0, 2.0):
            for dz in (-2.0, 0.0, 2.0):
                v = sample(mdt, t_mdt, gx.ravel() + dx, gz.ravel() + dz)
                good = ~np.isnan(v)
                acc[good] += v[good]
                cnt[good] += 1
        new = old.ravel().copy()
        have = cnt > 0
        new[have] = np.maximum(acc[have] / cnt[have], 0.0)
        new = new.reshape(nz, nx).astype("<f4")
        open(bin_path, "wb").write(new.tobytes())
        t["min"] = round(float(new.min()), 2)
        t["max"] = round(float(new.max()), 2)
        t["source"] = "LiDAR DGT 2024 (MDT-2m)"
        print(f"Terreno: {100.0 * have.mean():.0f}% da grelha com laser, {t['min']} a {t['max']} m")

    # ---- 2. Predios: altura = telhado (MDS) - chao (MDT), percentil 85 dentro da planta
    n_ok = 0
    for bd in data["buildings"]:
        poly = np.asarray(bd["points"], dtype=float)
        if len(poly) < 3:
            continue
        x0, z0 = poly.min(axis=0)
        x1, z1 = poly.max(axis=0)
        step = 2.0 if (x1 - x0) * (z1 - z0) < 40000 else 4.0
        xs = np.arange(x0 + 1.0, x1, step)
        zs = np.arange(z0 + 1.0, z1, step)
        if len(xs) == 0 or len(zs) == 0:
            xs = np.array([(x0 + x1) / 2])
            zs = np.array([(z0 + z1) / 2])
        px, pz = np.meshgrid(xs, zs)
        pts = np.column_stack([px.ravel(), pz.ravel()])
        inside = Path(poly).contains_points(pts)
        pts = pts[inside]
        if len(pts) < 2:
            pts = np.array([[(x0 + x1) / 2, (z0 + z1) / 2]])
        top = sample(mds, t_mds, pts[:, 0], pts[:, 1])
        ground = sample(mdt, t_mdt, pts[:, 0], pts[:, 1])
        d = top - ground
        d = d[~np.isnan(d)]
        if len(d) < 1:
            continue
        h = float(np.percentile(d, 85))
        if h < 2.5:
            continue
        bd["height"] = round(min(h, 160.0), 1)
        bd["h_src"] = "lidar"
        n_ok += 1
    print(f"Predios com altura do laser: {n_ok} de {len(data['buildings'])}")

    # ---- 3. Arvores: altura = maximo (MDS - MDT) num raio de 3 m
    trees = data.get("trees", [])
    n_tr = 0
    new_trees = []
    for tr in trees:
        x, z = float(tr[0]), float(tr[1])
        ox, oz = np.meshgrid(np.arange(-3, 3.1, 2.0), np.arange(-3, 3.1, 2.0))
        d = sample(mds, t_mds, x + ox.ravel(), z + oz.ravel()) - sample(mdt, t_mdt, x + ox.ravel(), z + oz.ravel())
        d = d[~np.isnan(d)]
        h = float(d.max()) if len(d) else 0.0
        if 2.0 < h < 40.0:
            new_trees.append([x, z, round(h, 1)])
            n_tr += 1
        else:
            new_trees.append([x, z])
    data["trees"] = new_trees
    print(f"Arvores com altura do laser: {n_tr} de {len(trees)}")

    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))


if __name__ == "__main__":
    main()
