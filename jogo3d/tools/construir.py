"""Junta tudo num so ficheiro HTML: python3 construir.py pasta_assets pasta_three saida.html [fundo.webp]"""
import sys, os, glob, base64, json
A, T, OUT = sys.argv[1:4]; F = sys.argv[4] if len(sys.argv) > 4 else None; D = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src')
b = lambda p: base64.b64encode(open(p, 'rb').read()).decode(); r = lambda p: open(p, encoding='utf8').read().replace('</script', '<\\/script')
tex = {os.path.basename(p): 'data:image/webp;base64,' + b(p) for p in glob.glob(A + '/tx/*.webp') + glob.glob(A + '/a_*.webp') + glob.glob(A + '/luz_*.webp') + glob.glob(A + '/i_*.webp')}
glb = {os.path.basename(p): b(p) for p in glob.glob(A + '/*.glb')}; mp = {n: b(f'{A}/{n}.bin') for n in ['exame', 'baixa']}; lg = {n: json.load(open(f'{A}/longe_{n}.json')) for n in mp}
libs = [r(f'{T}/{p}') for p in ['build/three.min.js', 'examples/js/loaders/GLTFLoader.js', 'examples/js/utils/SkeletonUtils.js', 'examples/js/libs/fflate.min.js']]
dados = 'const TEX=' + json.dumps(tex) + ',GLB=' + json.dumps(glb) + ',MAPAS=' + json.dumps(mp) + ',LONGE=' + json.dumps(lg) + ';'
cod = '\n'.join(r(p) for p in sorted(glob.glob(D + '/[0-9]_*.js')))
S = ''.join('<script>' + s + '</script>\n' for s in libs + [dados, cod])
h = open(D + '/pagina.html', encoding='utf8').read().replace('@@FUNDO@@', 'data:image/webp;base64,' + b(F) if F and os.path.exists(F) else '').replace('@@SCRIPTS@@', S)
open(OUT, 'w', encoding='utf8').write(h); print(len(h) / 1e6, 'MB')
