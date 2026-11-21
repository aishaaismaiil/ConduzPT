import sys
import os

d = os.path.dirname(os.path.abspath(__file__))
html = open(os.path.join(d, "modelo.html")).read()
three = open(os.path.join(d, "three_dl/package/build/three.min.js")).read()
mapa = open(os.path.join(d, "mapa.js")).read()
jogo = open(os.path.join(d, "jogo.js")).read()
html = html.replace("/*THREE*/", three).replace("/*MAPA*/", mapa).replace("/*JOGO*/", jogo)
out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(d, "conduzpt_25d.html")
open(out, "w").write(html)
print(out, len(html) // 1024, "KB")
