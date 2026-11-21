import sys, os, glob, base64, json
d = os.path.dirname(os.path.abspath(__file__))
html = open(os.path.join(d, "modelo_real.html")).read()
three = open(os.path.join(d, "three_dl/package/build/three.min.js")).read()
gltf = open(os.path.join(d, "three_dl/package/examples/js/loaders/GLTFLoader.js")).read()
tex = {}
for f in sorted(glob.glob(os.path.join(d, "assets", "*.jpg"))):
	tex[os.path.basename(f)] = "data:image/jpeg;base64," + base64.b64encode(open(f, "rb").read()).decode()
for f in sorted(glob.glob(os.path.join(d, "assets", "pessoa_*.png"))):
	tex[os.path.basename(f)] = "data:image/png;base64," + base64.b64encode(open(f, "rb").read()).decode()
glb = {os.path.basename(f): base64.b64encode(open(f, "rb").read()).decode() for f in sorted(glob.glob(os.path.join(d, "assets", "*.glb")))}
html = html.replace("/*THREE*/", three).replace("/*GLTF*/", gltf)
html = html.replace("/*TEX*/", "const TEX = " + json.dumps(tex) + ";\nwindow.GLB = " + json.dumps(glb) + ";")
html = html.replace("/*MAPA*/", open(os.path.join(d, "mapa.js")).read()).replace("/*JOGO*/", open(os.path.join(d, "jogo_real.js")).read())
out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(d, "conduzpt_realista.html")
open(out, "w").write(html)
print(out, len(html) // 1024, "KB")
