"""Prepara as imagens do Gemini para o jogo (recorta o verde, tira as costuras, faz relevo).

    python3 tools/imagens_gemini.py pasta_com_imagens texturas

Na pasta tem de haver (nomes livres; mapeados em MAPA abaixo pelo pedaco do nome do Gemini).
"""
import sys
import os
import numpy as np
from PIL import Image, ImageFilter

# pedaco do nome do ficheiro do Gemini -> o que e
MAPA = {
	"ydwb9g": "interior",
	"oz9kdo": "volante",
	"j9kf7p": "calcada",
	"ui41ki": "calcada_ondas",
	"erajs0": "telhado",
	"8h89zg8h89zg8h89 (1)": "fachada_a",
	"8h89zg8h89zg8h89.": "fachada_b",
	"x8e9sy": "fachada_azulejo",
	"hjw3sh": "obj_floreira",
	"qily1z": "obj_quiosque",
}


def key_green(img):
	"""Verde puro -> transparente, com bordos suaves e sem halo verde."""
	a = np.asarray(img.convert("RGB"), np.float32)
	r, g, b = a[..., 0], a[..., 1], a[..., 2]
	greenness = g - np.maximum(r, b)
	alpha = 1.0 - np.clip((greenness - 40.0) / 60.0, 0.0, 1.0)
	# tira o verde que "escorre" para os bordos (despill)
	g2 = np.minimum(g, np.maximum(r, b) + 10.0)
	out = np.dstack([r, g2, b, alpha * 255.0])
	im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")
	# alfa um pouco suavizado
	al = im.getchannel("A").filter(ImageFilter.GaussianBlur(0.8))
	im.putalpha(al)
	return im


def seamless(img, border=0.18):
	"""Junta a imagem com ela propria deslocada a meio: os bordos passam a encaixar."""
	a = np.asarray(img.convert("RGB"), np.float32)
	h, w = a.shape[:2]
	sh = np.roll(np.roll(a, h // 2, 0), w // 2, 1)
	y = np.linspace(0, 1, h)[:, None]
	x = np.linspace(0, 1, w)[None, :]
	d = np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y))
	wgt = np.clip(d / border, 0, 1)[..., None]
	return Image.fromarray(np.clip(a * wgt + sh * (1 - wgt), 0, 255).astype(np.uint8))


def normal_from_lum(img, strength=3.0, blur=1.5):
	a = np.asarray(img.convert("L").filter(ImageFilter.GaussianBlur(blur)), np.float32) / 255.0
	gx = (np.roll(a, -1, 1) - np.roll(a, 1, 1)) * strength
	gy = (np.roll(a, -1, 0) - np.roll(a, 1, 0)) * strength
	n = np.dstack([-gx, gy, np.ones_like(a)])
	n /= np.linalg.norm(n, axis=2, keepdims=True)
	return Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8))


def main(src, dst):
	os.makedirs(dst, exist_ok=True)
	found = {}
	for f in sorted(os.listdir(src)):
		for k, v in MAPA.items():
			if k in f and v not in found:
				found[v] = os.path.join(src, f)
	print("encontradas:", sorted(found))
	if "interior" in found:
		im = key_green(Image.open(found["interior"]))
		im = im.resize((1600, int(1600 * im.height / im.width)), Image.LANCZOS)
		im.save(os.path.join(dst, "interior_carro.png"))
	if "volante" in found:
		im = key_green(Image.open(found["volante"]))
		bbox = im.getchannel("A").point(lambda v: 255 if v > 30 else 0).getbbox()
		im = im.crop(bbox)
		s = max(im.size)
		sq = Image.new("RGBA", (s, s), (0, 0, 0, 0))
		sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
		sq.resize((512, 512), Image.LANCZOS).save(os.path.join(dst, "volante.png"))
	if "calcada" in found:
		im = seamless(Image.open(found["calcada"]).resize((1024, 1024), Image.LANCZOS))
		im.save(os.path.join(dst, "calcada_cor.jpg"), quality=90)
		normal_from_lum(im, 4.0).save(os.path.join(dst, "calcada_relevo.jpg"), quality=92)
	if "calcada_ondas" in found:
		im = seamless(Image.open(found["calcada_ondas"]).resize((1024, 1024), Image.LANCZOS), 0.1)
		im.save(os.path.join(dst, "calcada_ondas.jpg"), quality=90)
	if "telhado" in found:
		im = seamless(Image.open(found["telhado"]).resize((1024, 1024), Image.LANCZOS))
		im.save(os.path.join(dst, "telhas_cor.jpg"), quality=90)
		normal_from_lum(im, 3.0, 2.0).save(os.path.join(dst, "telhas_normal.jpg"), quality=92)
	if "fachada_azulejo" in found:
		# fica so a faixa com as janelas (um andar), e as emendas de cima/baixo e dos lados encaixam
		im = Image.open(found["fachada_azulejo"]).convert("RGB")
		w, h = im.size
		band = im.crop((0, int(h * 0.17), w, int(h * 0.81))).resize((1024, 650), Image.LANCZOS)
		a = np.asarray(band, np.float32)
		hh, ww = a.shape[:2]
		# mistura nos bordos com a propria imagem deslocada (so azulejos nos bordos)
		shx = np.roll(a, ww // 2, 1)
		x = np.linspace(0, 1, ww)[None, :, None]
		wx = np.clip(np.minimum(x, 1 - x) / 0.06, 0, 1)
		a = a * wx + shx * (1 - wx)
		# em altura: corta uma tira de cima e mistura-a com o fundo (so azulejos), sem fantasmas de janelas
		k = int(hh * 0.08)
		top = a[:k].copy()
		a = a[k:]
		t = np.linspace(0, 1, k)[:, None, None]
		a[-k:] = a[-k:] * (1 - t) + top * t
		Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(os.path.join(dst, "fachada_azulejo.jpg"), quality=90)
	for k in ("fachada_a", "fachada_b"):
		if k in found:
			im = Image.open(found[k]).convert("RGB")
			# qual e qual: a pombalina e amarela (mais saturada)
			a = np.asarray(im, np.float32)
			sat = float((a.max(2) - a.min(2)).mean())
			name = "fachada_pombalina.jpg" if sat > 45 else "fachada_anos70.jpg"
			im.resize((1024, 1024), Image.LANCZOS).save(os.path.join(dst, name), quality=90)
			print(k, "->", name, "saturacao", round(sat))


if __name__ == "__main__":
	main(sys.argv[1], sys.argv[2])
