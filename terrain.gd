extends RefCounted
## Alturas reais do terreno (colinas de Lisboa). Le o ficheiro <mapa>_alturas.bin criado pelo
## tools/alturas.py (dados SRTM/NASA) e diz a altura (em metros) de qualquer ponto (x, z).
## Sem ficheiro, tudo e plano (altura 0) e o jogo funciona como antes.

var ok: bool = false
var x0: float = 0.0
var z0: float = 0.0
var step: float = 5.0
var nx: int = 0
var nz: int = 0
var hs: PackedFloat32Array = PackedFloat32Array()


func load_from(info: Dictionary) -> bool:
	var path := str(info.get("file", ""))
	if path == "" or not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var bytes := f.get_buffer(f.get_length())
	hs = bytes.to_float32_array()
	x0 = float(info.get("x0", 0.0))
	z0 = float(info.get("z0", 0.0))
	step = float(info.get("step", 5.0))
	nx = int(info.get("nx", 0))
	nz = int(info.get("nz", 0))
	ok = nx > 1 and nz > 1 and hs.size() >= nx * nz
	return ok


## Altura do terreno no ponto (x, z), com interpolacao suave.
func h(x: float, z: float) -> float:
	if not ok:
		return 0.0
	var fx := clampf((x - x0) / step, 0.0, float(nx) - 1.001)
	var fz := clampf((z - z0) / step, 0.0, float(nz) - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var ax := fx - float(ix)
	var az := fz - float(iz)
	var i := iz * nx + ix
	var top := lerpf(hs[i], hs[i + 1], ax)
	var bottom := lerpf(hs[i + nx], hs[i + nx + 1], ax)
	return lerpf(top, bottom, az)


func h2(p: Vector2) -> float:
	return h(p.x, p.y)
