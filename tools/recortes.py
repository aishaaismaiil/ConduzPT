"""Recorta pessoas/objetos do fundo claro (imagens do Gemini) e prepara porta e sinal do Metro.

    python3 tools/recortes.py pasta_imagens pasta_saida

- p304zo... (pessoas em fundo cinzento claro) -> pessoa_1.png ... (PNG transparente, 512 de altura)
- dbgwa4 (porta) -> porta_lisboa.jpg
- r2tc8p (sinal do Metro) -> metro_m.png (a face do cubo com o M)
"""
import sys
import os
import glob
import numpy as np
from PIL import Image, ImageFilter


def cutout(img, max_h=900):
	"""Fundo claro e pouco colorido ligado aos bordos -> transparente (crescimento a partir dos bordos)."""
	img = img.convert("RGB")
	k = max_h / img.height
	if k < 1:
		img = img.resize((int(img.width * k), max_h), Image.LANCZOS)
	a = np.asarray(img, np.int16)
	bright = a.mean(2)
	sat = a.max(2) - a.min(2)
	h, w = bright.shape
	# fundo: claro e cinzento; em baixo (sombra no chao) aceita um cinzento mais escuro
	floor_zone = np.linspace(0, 1, h)[:, None] > 0.82
	bg_like = (sat < 22) & ((bright > 196) | (floor_zone & (bright > 150)))
	mask = np.zeros_like(bg_like)
	mask[0, :] = bg_like[0, :]
	mask[-1, :] = bg_like[-1, :]
	mask[:, 0] = bg_like[:, 0]
	mask[:, -1] = bg_like[:, -1]
	while True:
		grown = mask.copy()
		grown[1:, :] |= mask[:-1, :]
		grown[:-1, :] |= mask[1:, :]
		grown[:, 1:] |= mask[:, :-1]
		grown[:, :-1] |= mask[:, 1:]
		grown &= bg_like
		if (grown == mask).all():
			break
		mask = grown
	alpha = Image.fromarray(((~mask) * 255).astype(np.uint8))
	# bordo limpo: encolhe 1 px e suaviza
	alpha = alpha.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.7))
	out = img.convert("RGBA")
	out.putalpha(alpha)
	bbox = alpha.point(lambda v: 255 if v > 40 else 0).getbbox()
	return out.crop(bbox)


def main(src, dst):
	os.makedirs(dst, exist_ok=True)
	people = sorted(glob.glob(os.path.join(src, "*p304zo*")))
	for i, f in enumerate(people):
		c = cutout(Image.open(f))
		k = 512 / c.height
		c = c.resize((max(1, int(c.width * k)), 512), Image.LANCZOS)
		c.save(os.path.join(dst, "pessoa_%d.png" % (i + 1)))
		print("pessoa", i + 1, c.size, os.path.basename(f))
	for f in glob.glob(os.path.join(src, "*dbgwa4*")):
		im = Image.open(f).convert("RGB")
		bbox = Image.fromarray(((np.asarray(im).mean(2) < 235) * 255).astype(np.uint8)).getbbox()
		im.crop(bbox).resize((512, 1024), Image.LANCZOS).save(os.path.join(dst, "porta_lisboa.jpg"), quality=90)
		print("porta", bbox)
	for f in glob.glob(os.path.join(src, "*r2tc8p*")):
		im = Image.open(f).convert("RGB")
		w, h = im.size
		# a face da esquerda do cubo (M vermelho vivo) e a placa "ENTRADA" (medidas da imagem 2400x1792)
		kx, ky = w / 2400.0, h / 1792.0
		face = im.crop((int(950 * kx), int(180 * ky), int(1195 * kx), int(555 * ky))).resize((256, 384), Image.LANCZOS)
		face.save(os.path.join(dst, "metro_m.png"))
		ent = im.crop((int(1095 * kx), int(592 * ky), int(1305 * kx), int(685 * ky))).resize((256, 112), Image.LANCZOS)
		ent.save(os.path.join(dst, "metro_entrada.png"))
		print("metro M + entrada")


if __name__ == "__main__":
	main(sys.argv[1], sys.argv[2])
