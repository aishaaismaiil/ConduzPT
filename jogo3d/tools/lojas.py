"""Interiores de lojas em 3D (Blender/Cycles, luz real), vistos da montra; o jogo mostra-os com profundidade ("interior mapping").
    python3 lojas.py pasta [categoria ...]   -> pasta/<categoria>.png ; sem categorias junta tudo em pasta/i_lojas.webp
Sala: 3,6 m de largura, 2,7 m de altura, 3,2 m de fundo; camara a 3,118 m da montra (campo de 60 graus)."""
import sys, os, math, random
out = sys.argv[1]; CATS = ['cafe', 'restaurante', 'farmacia', 'supermercado', 'banco', 'clinica', 'correios', 'joalharia', 'roupa', 'livros', 'eletronica', 'generica']; W, H, D = 3.6, 2.7, 3.2; RX, RY = 512, 384
if len(sys.argv) < 3:
    from PIL import Image, ImageStat
    A = Image.new('RGB', (RX * 4, RY * 3))
    for i, c in enumerate(CATS): im = Image.open(f'{out}/{c}.png').convert('RGB'); k = min(2.1, max(1, 118 / ImageStat.Stat(im.convert('L')).mean[0])); im = im.point(lambda v: int(255 * (1 - (1 - v / 255) ** k))); A.paste(im, (i % 4 * RX, i // 4 * RY))
    A.save(f'{out}/i_lojas.webp', quality=82, method=6); print(os.path.getsize(f'{out}/i_lojas.webp') // 1024, 'KB'); sys.exit()
import bpy, bmesh
def cena():
    bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.samples = 90; s.cycles.use_denoising = False; s.cycles.max_bounces = 6; s.render.resolution_x, s.render.resolution_y = RX, RY; s.view_settings.view_transform = 'AgX'; s.render.threads_mode = 'FIXED'; s.render.threads = 1
    try: s.cycles.use_denoising = True; s.cycles.denoiser = 'OPENIMAGEDENOISE'
    except Exception: s.cycles.use_denoising = False
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.75, .85, 1, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .55
    c = bpy.data.cameras.new('c'); o = bpy.data.objects.new('c', c); s.collection.objects.link(o); c.angle = math.radians(60); o.location = (0, -W / 2 / math.tan(math.radians(30)), H / 2); o.rotation_euler = (math.pi / 2, 0, 0); s.camera = o; return s
_m = {}
def mat(c, r=.6, m=0, em=0, ruido=0):
    k = (c, r, m, em, ruido)
    if k in _m: return _m[k]
    q = bpy.data.materials.new('m'); q.use_nodes = True; b = q.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = r; b.inputs['Metallic'].default_value = m
    if em: b.inputs['Emission Color'].default_value = (*c, 1); b.inputs['Emission Strength'].default_value = em
    if ruido:
        t = q.node_tree; n = t.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = 3; n.inputs['Detail'].default_value = 8; p = t.nodes.new('ShaderNodeMapping'); g = t.nodes.new('ShaderNodeTexCoord'); p.inputs['Scale'].default_value = (1, 9, 9) if ruido == 1 else (1, 1, 1); x = t.nodes.new('ShaderNodeMixRGB'); x.inputs[1].default_value = (*[v * .55 for v in c], 1); x.inputs[2].default_value = (*[min(1, v * 1.35) for v in c], 1); t.links.new(g.outputs['Object'], p.inputs[0]); t.links.new(p.outputs[0], n.inputs[0]); t.links.new(n.outputs[0], x.inputs[0]); t.links.new(x.outputs[0], b.inputs['Base Color'])
    _m[k] = q; return q
def poe(me, m):
    o = bpy.data.objects.new('o', me); me.materials.append(m); bpy.context.scene.collection.objects.link(o); return o
def cx(x0, x1, y0, y1, z0, z1, m, bev=0):  # x lado, y para dentro, z cima
    me = bpy.data.meshes.new('b'); v = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]; me.from_pydata(v, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]); o = poe(me, m)
    if bev: b = o.modifiers.new('b', 'BEVEL'); b.width = bev; b.segments = 2
    return o
def rev(x, y, perfil, m, n=16):  # torneado: [(r, z)...]
    me = bpy.data.meshes.new('r'); v = [(x + r * math.cos(i / n * 6.2832), y + r * math.sin(i / n * 6.2832), z) for r, z in perfil for i in range(n)]; f = [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(len(perfil) - 1) for i in range(n)] + [tuple(range((len(perfil) - 1) * n, len(perfil) * n))]; me.from_pydata(v, [], f)
    for p in me.polygons: p.use_smooth = True
    return poe(me, m)
def garrafa(x, y, z, m, h=.3): rev(x, y, [(.036, z), (.038, z + .02), (.038, z + h * .6), (.014, z + h * .78), (.014, z + h), (0.001, z + h)], m, 10)
def luz(x, y, z, c, e, sx=.8, sy=.12): cx(x - sx / 2, x + sx / 2, y - sy / 2, y + sy / 2, z - .02, z, mat(c, .5, 0, e))
def pendente(x, y, z, c, e, m): rev(x, y, [(.005, H), (.005, z + .16), (.03, z + .15), (.12, z)], m); rev(x, y, [(.001, z + .02), (.045, z + .03), (.05, z + .07), (.02, z + .11)], mat(c, .5, 0, e), 12)
COR = [(.62, .06, .05), (.80, .40, .05), (.06, .20, .50), (.08, .34, .12), (.82, .78, .66), (.30, .08, .36), (.85, .65, .10), (.05, .30, .33), (.9, .9, .88), (.1, .1, .12)]
def estante(x0, x1, y, z0, z1, n, md, tipo, r, f=.34):
    cx(x0, x1, y - .02, y, z0, z1, md); [cx(x - .02, x + .02, y - f, y, z0, z1, md) for x in (x0, x1, *([(x0 + x1) / 2] if x1 - x0 > 1.5 else []))]
    for i in range(n + 1):
        z = z0 + (z1 - z0) * i / n; cx(x0, x1, y - f, y, z, z + .025, md)
        if i == n: continue
        alt = (z1 - z0) / n - .06; x = x0 + .05; c = r.choice(COR)
        while x < x1 - .1:
            if tipo == 'livros':
                w = r.uniform(.018, .045); h = min(alt, r.uniform(.19, .29)); cx(x, x + w, y - f + r.uniform(.03, .08), y - .05, z + .025, z + .025 + h, mat(r.choice(COR), .7)); x += w + .002; x += r.random() < .04 and .09
            elif tipo == 'garrafas': garrafa(x, y - f + .1, z + .025, mat(r.choice([(.02, .10, .03), (.25, .09, .02), (.4, .32, .12), (.5, .5, .45), (.2, .02, .02)]), .08), min(alt, r.uniform(.24, .32))); x += .085
            elif tipo == 'caixas':
                w = r.uniform(.05, .11); h = min(alt, r.uniform(.08, .16)); c = r.choice([(.9, .92, .92), (.55, .75, .85), (.85, .9, .8), (.9, .75, .7), (.2, .45, .6), (.95, .8, .4)]); k = r.randint(1, 4)
                for j in range(k):
                    if x < x1 - .1: cx(x, x + w, y - f + .05, y - .06, z + .025, z + .025 + h, mat(c, .4)); cx(x, x + w, y - f + .046, y - f + .05, z + .03 + h * .3, z + .03 + h * .5, mat(r.choice(COR), .4)); x += w + .006
            elif tipo == 'latas':
                if r.random() < .3: c = r.choice(COR)
                h = min(alt, r.choice([.11, .16, .24])); k = r.randint(3, 6)
                for j in range(k):
                    if x < x1 - .1: (rev(x + .035, y - f + .09, [(.034, z + .025), (.034, z + .025 + h), (.02, z + .03 + h)], mat(c, .3), 10) if h < .2 else cx(x, x + .07, y - f + .06, y - .1, z + .025, z + .025 + h, mat(c, .35))); x += .076
            elif tipo == 'loica':
                q = r.random(); m = mat(r.choice([(.9, .88, .82), (.12, .25, .5), (.7, .35, .15), (.85, .7, .3), (.2, .4, .3)]), .15); R = r.uniform(.05, .09); h = min(alt - .02, r.uniform(.1, .26)); rev(x + R, y - f / 2, [(R * .6, z + .025), (R, z + .025 + h * .4), (R * .55, z + .025 + h * .85), (R * .7, z + .025 + h)], m); x += R * 2 + .04
def cadeira(x, y, a, m):
    c, s = math.cos(a), math.sin(a)
    for dx, dy, w, d, z0, z1 in [(0, 0, .38, .38, .43, .46), (0, .18, .38, .03, .62, .86), (-.17, -.17, .03, .03, 0, .43), (.17, -.17, .03, .03, 0, .43), (-.17, .17, .03, .03, 0, .86), (.17, .17, .03, .03, 0, .86)]:
        o = cx(-w / 2, w / 2, -d / 2, d / 2, z0, z1, m, .008); o.location = (x + dx * c - dy * s, y + dx * s + dy * c, 0); o.rotation_euler = (0, 0, a)
def mesa(x, y, t, m, p=(.05, .05, .05)):
    rev(x, y, [(.2, 0), (.2, .02), (.025, .04), (.025, .72), (.33, .72), (.34, .73), (.34, .75), (.001, .75)], mat(p, .4)); rev(x, y, [(.34, .75), (.34, .765), (.001, .765)], t, 24); cadeira(x - .52, y, math.pi / 2, m); cadeira(x + .52, y, -math.pi / 2, m); rev(x + .1, y - .08, [(.06, .768), (.065, .775), (.03, .775), (.036, .83), (.03, .83)], mat((.9, .9, .88), .2), 12)
def balcao(x0, x1, y0, y1, f, t, h=1.05): cx(x0, x1, y0, y1, .08, h - .04, f, .01); cx(x0 + .03, x1 - .03, y0 + .04, y1, 0, .08, mat((.03, .03, .03))); cx(x0 - .03, x1 + .03, y0 - .04, y1 + .02, h - .04, h, t, .008)
def vitrine(x0, x1, y0, y1, z0, z1, r):
    al = mat((.6, .6, .6), .3, 1); cx(x0, x1, y0, y1, z1, z1 + .02, al); cx(x0, x1, y1 - .02, y1, z0, z1, mat((.8, .78, .72))); luz((x0 + x1) / 2, y0 + .06, z1, (1, .82, .55), 9, x1 - x0 - .1, .03)
    for z in (z0, z0 + (z1 - z0) / 2):
        cx(x0, x1, y0 + .02, y1, z, z + .01, mat((.85, .9, .9), .1)); x = x0 + .07
        while x < x1 - .08: c = r.choice([(.85, .55, .15), (.75, .35, .08), (.45, .2, .07), (.9, .75, .4), (.7, .12, .1)]); [rev(x, y0 + .1 + j * .11, [(.045, z + .01), (.05, z + .03), (.03, z + .055), (.001, z + .06)], mat(c, .5), 12) for j in range(3)]; x += .115
def faz(cat):
    r = random.Random(CATS.index(cat) + 5); s = cena(); _m.clear()
    P = dict(cafe=((.80, .72, .56), (.36, .22, .12), 1), restaurante=((.62, .45, .30), (.42, .20, .12), 2), farmacia=((.86, .90, .88), (.66, .68, .66), 0), supermercado=((.85, .85, .82), (.62, .62, .58), 0), banco=((.80, .82, .84), (.30, .32, .35), 0), clinica=((.80, .88, .88), (.60, .66, .66), 0), correios=((.85, .82, .78), (.45, .42, .38), 0), joalharia=((.10, .055, .05), (.16, .09, .06), 1), roupa=((.86, .83, .78), (.50, .38, .26), 1), livros=((.60, .50, .36), (.30, .17, .09), 1), eletronica=((.16, .18, .22), (.20, .21, .23), 0), generica=((.78, .70, .58), (.38, .26, .16), 1))[cat]
    par, chao, tp = P; mp, mc = mat(par, .85), mat(chao, .28 if not tp else .4, 0, 0, tp)
    cx(-W / 2 - .05, W / 2 + .05, -.02, D + .05, -.05, 0, mc); cx(-W / 2, W / 2, D, D + .05, 0, H, mp); cx(-W / 2 - .05, -W / 2, 0, D, 0, H, mp); cx(W / 2, W / 2 + .05, 0, D, 0, H, mp); cx(-W / 2, W / 2, 0, D, H, H + .05, mat((.85, .84, .80) if cat not in ('joalharia', 'eletronica') else (.06, .06, .07), .9))
    if tp != 1:  # ladrilhos do chao
        for i in range(1, 7): cx(-W / 2 + i * .52, -W / 2 + i * .52 + .008, 0, D, 0, .0015, mat((.25, .25, .24)))
        for i in range(1, 7): cx(-W / 2, W / 2, i * .5, i * .5 + .008, 0, .0015, mat((.25, .25, .24)))
    cx(-W / 2, W / 2, D - .02, D, 0, .1, mat((.75, .73, .7))); quente = (1, .78, .50); fria = (1, .97, .92); mad = mat((.30, .15, .07), .4, 0, 0, 1); esc = mat((.10, .055, .03), .4, 0, 0, 1); inox = mat((.55, .55, .55), .25, 1); marm = mat((.85, .83, .80), .12, 0, 0, 2)
    if cat == 'cafe':
        for i in range(24):
            for j in range(7): cx(-W / 2 + .15 * i, -W / 2 + .15 * i + .145, D - .012, D - .002, .1 + j * .15, .1 + j * .15 + .145, mat((.10, .22, .45) if (i + j) % 2 else (.88, .88, .84), .12))
        balcao(-1.6, .75, 1.75, 2.35, mad, marm); vitrine(-1.5, -.2, 1.78, 2.2, 1.06, 1.5, r); cx(.05, .65, 1.9, 2.3, 1.06, 1.5, inox, .02); [garrafa(-.0 + i * .1, 2.1, 1.5, mat((.8, .78, .7), .2), .12) for i in range(1, 6)]; estante(-1.6, .9, D, 1.45, 2.25, 2, esc, 'garrafas', r, .24); mesa(1.15, 1.0, marm, esc); mesa(-.95, .85, marm, esc); [pendente(x, 1.9, 1.85, quente, 45, mat((.05, .05, .05), .4)) for x in (-1.2, -.4, .4)]; pendente(1.15, 1, 1.75, quente, 45, mat((.05, .05, .05), .4)); cx(1.0, 1.65, D - .03, D, 1.3, 2.2, mat((.02, .025, .02), .9)); [cx(1.08, 1.08 + r.uniform(.25, .48), D - .034, D - .03, 2.05 - i * .09, 2.075 - i * .09, mat((.8, .8, .75))) for i in range(8)]
    elif cat == 'restaurante':
        toalha = mat((.85, .82, .76), .8); cx(-W / 2, W / 2, D - .03, D, 0, 1.05, mad); [cx(-W / 2 + i * .3, -W / 2 + i * .3 + .012, D - .04, D - .03, .1, 1.05, esc) for i in range(13)]
        for x, y in [(-1.0, .8), (1.0, .8), (-1.0, 2.1), (1.0, 2.1)]: mesa(x, y, toalha, esc); garrafa(x - .1, y + .1, .77, mat((.02, .08, .03), .08)); [rev(x + dx, y, [(.03, .77), (.004, .775), (.004, .84), (.035, .87), (.03, .93)], mat((.75, .8, .8), .05), 10) for dx in (-.2, .2)]
        estante(-.55, .55, D, .95, 2.2, 4, esc, 'garrafas', r, .26); [cx(x - .28, x + .28, D - .04, D - .01, 1.4, 1.85, esc) or cx(x - .24, x + .24, D - .045, D - .04, 1.44, 1.81, mat(c, .6, 0, 0, 2)) for x, c in ((-1.2, (.35, .4, .45)), (1.2, (.5, .35, .2)))]; [pendente(x, y, 1.7, quente, 55, mat((.25, .05, .03), .4)) for x in (-1, 1) for y in (.8, 2.1)]
    elif cat in ('farmacia', 'supermercado'):
        b = mat((.9, .9, .9), .4); t = 'caixas' if cat == 'farmacia' else 'latas'; estante(-W / 2 + .05, W / 2 - .05, D, .1, 2.15, 6, b, t, r)
        for sx in (-1, 1):  # estantes laterais
            for i in range(6):
                z = .12 + i * .34; cx(min(sx * 1.8, sx * 1.45), max(sx * 1.8, sx * 1.45), .5, D - .45, z, z + .025, b); y = .55
                while y < D - .55: w = r.uniform(.07, .13); h = r.uniform(.12, .26); cx(min(sx * 1.75, sx * 1.5), max(sx * 1.75, sx * 1.5), y, y + w, z + .025, z + .025 + h, mat(r.choice(COR if cat == 'supermercado' else [(.9, .92, .92), (.55, .75, .85), (.85, .9, .8), (.9, .75, .7), (.2, .45, .6)]), .4)); y += w + .01
        if cat == 'farmacia': balcao(-.95, .95, 1.7, 2.2, b, mat((.05, .38, .16), .3), 1.0); cx(-.15, .2, 1.85, 1.9, 1.05, 1.32, mat((.03, .03, .03), .2)); g = mat((.02, .6, .15), .4, 0, 5); cx(-.07, .07, D - .4, D - .36, 2.2, 2.6, g); cx(-.2, .2, D - .4, D - .36, 2.33, 2.47, g)
        else:
            for x in (-.62, .62):
                cx(x - .42, x + .42, 1.0, 1.7, 0, .75, mat((.10, .30, .12), .5), .02)
                for k in range(46): c = r.choice([(.75, .30, .03), (.65, .05, .03), (.75, .62, .08), (.2, .42, .06)]); rev(x + r.uniform(-.36, .36), r.uniform(1.05, 1.65), [(.001, .73), (.035, .75), (.045, .78), (.03, .82), (.001, .825)], mat(c, .4), 8)
        [luz(x, y, H, fria, 11, 1.2, .16) for x in (-.8, .8) for y in (.9, 2.1)]
    elif cat in ('banco', 'clinica', 'correios'):
        a = dict(banco=(.05, .16, .36), clinica=(.08, .36, .42), correios=(.60, .02, .03))[cat]; am = mat(a, .35); balcao(-1.35, 1.35, 2.0, 2.5, mat((.8, .8, .8), .3), am, 1.08); cx(-W / 2, W / 2, D - .02, D - .005, 1.5, 2.3, am); cx(-.55, .55, D - .04, D - .02, 1.75, 2.05, mat((.9, .9, .9), .5, 0, 1.5)); [cx(x - .22, x + .22, 2.2, 2.23, 1.12, 1.42, mat((.02, .02, .02), .2)) for x in (-.8, .8)]
        for i in range(3): x = -1.45 + i * .02; cx(-1.72, -1.28, .5 + i * .55, .95 + i * .55, .40, .46, am, .02); cx(-1.75, -1.70, .5 + i * .55, .95 + i * .55, .46, .85, am, .01); cx(-1.52, -1.48, .55 + i * .55, .9 + i * .55, 0, .40, inox)
        cx(1.25, 1.7, 1.0, 1.5, 0, 1.6, mat((.75, .76, .78), .3), .02); cx(1.3, 1.65, .99, 1.0, 1.0, 1.35, mat((.1, .3, .6), .2, 0, 2.5)); rev(-1.5, 2.75, [(.14, 0), (.18, .35), (.15, .35)], mat((.7, .7, .68)))
        for k in range(26): t = r.uniform(0, 6.28); o = cx(-.02, .02, 0, .42, 0, .006, mat((.05, .22, .05), .5)); o.location = (-1.5, 2.75, .35); o.rotation_euler = (r.uniform(.5, 1.35), 0, t)
        [luz(x, y, H, fria, 9, .6, .6) for x in (-.9, .9) for y in (.9, 2.1)]
    elif cat == 'joalharia':
        ver = mat((.03, .10, .08), .9); ouro = mat((.95, .62, .20), .18, 1); cx(-W / 2, W / 2, D - .03, D, .9, 2.4, esc)
        for x in (-1.15, 0, 1.15):
            cx(x - .48, x + .48, D - .3, D - .28, 1.1, 2.2, ver); luz(x, D - .33, 2.2, quente, 30, .8, .05)
            for j in range(3): cx(x - .48, x + .48, D - .55, D - .28, 1.12 + j * .36, 1.13 + j * .36, mat((.7, .75, .75), .1)); [rev(x - .36 + i * .18, D - .42, [(.03, 1.13 + j * .36), (.045, 1.2 + j * .36), (.02, 1.27 + j * .36), (.03, 1.3 + j * .36)], ouro if r.random() < .7 else inox, 12) for i in range(5)]
        for x in (-.85, .85): balcao(x - .7, x + .7, 1.2, 1.75, mad, ver, .95); luz(x, 1.25, 1.2, quente, 16, 1.2, .03); [rev(x - .55 + i * .16, 1.4 + (i % 2) * .14, [(.05, .96), (.055, .99), (.02, 1.0), (.02, 1.1), (.05, 1.14)], ouro, 12) for i in range(8)]
        pendente(0, 1.4, 1.95, quente, 90, ouro); [luz(x, 1.4, H, quente, 20, .14, .14) for x in (-1.2, 1.2)]
    elif cat == 'roupa':
        for sx in (-1, 1):
            rev(sx * 1.35, .55, [(.012, 1.45), (.012, 1.46)], inox, 6); cx(sx * 1.45 - .012, sx * 1.45 + .012, .5, D - .3, 1.55, 1.575, inox); y = .55
            while y < D - .4: c = r.choice([(.75, .72, .66), (.10, .12, .18), (.40, .08, .08), (.45, .38, .26), (.15, .25, .2), (.6, .45, .42), (.85, .84, .8), (.05, .05, .05)]); h = r.uniform(.6, 1.0); cx(sx * 1.45 - .21, sx * 1.45 + .21, y, y + .03, 1.5 - h, 1.5, mat(c, .9), .012); y += r.uniform(.045, .07)
        estante(-1.15, 1.15, D, .9, 2.2, 3, mat((.8, .75, .68)), 'loica', r, .3); balcao(-.6, .6, 1.5, 2.1, mat((.75, .70, .62)), mad, .8)
        for i in range(4): [cx(-.52 + i * .27, -.52 + i * .27 + .23, 1.6, 1.95, .8 + j * .035, .83 + j * .035, mat(r.choice([(.75, .72, .66), (.10, .12, .18), (.40, .08, .08), (.45, .38, .26)]), .9), .008) for j in range(r.randint(2, 6))]
        for x, c in ((-.55, (.35, .07, .07)), (.62, (.10, .14, .22))): pele = mat((.72, .66, .58), .4); y = .5; rev(x, y, [(.16, 0), (.16, .02), (.012, .025), (.012, .8)], inox); rev(x, y, [(.23, .62), (.16, .98), (.12, 1.08), (.16, 1.3), (.18, 1.42), (.05, 1.5)], mat(c, .85), 20); rev(x, y, [(.045, 1.48), (.045, 1.56), (.075, 1.62), (.085, 1.70), (.06, 1.8), (.001, 1.82)], pele)
        [luz(x, y, H, fria, 24, .18, .18) for x in (-1.1, 0, 1.1) for y in (.7, 1.6, 2.5)]
    elif cat == 'livros':
        estante(-W / 2 + .05, W / 2 - .05, D, .05, 2.45, 7, esc, 'livros', r, .3)
        for sx in (-1, 1):
            for i in range(7):
                z = .05 + i * .34; cx(min(sx * 1.8, sx * 1.5), max(sx * 1.8, sx * 1.5), .5, D - .4, z, z + .025, esc); y = .55
                while y < D - .5: w = r.uniform(.02, .045); cx(min(sx * 1.77, sx * 1.54), max(sx * 1.77, sx * 1.54), y, y + w, z + .025, z + .025 + r.uniform(.19, .28), mat(r.choice(COR), .7)); y += w + .002
        for x in (-.65, .65):
            cx(x - .48, x + .48, 1.0, 1.7, .68, .73, mad, .008); [cx(a, a + .05, b, b + .05, 0, .68, mad) for a in (x - .45, x + .4) for b in (1.03, 1.62)]
            for i in range(5):
                for j in range(3): k = r.randint(1, 6); [cx(x - .44 + i * .18, x - .44 + i * .18 + .14, 1.04 + j * .22, 1.04 + j * .22 + .19, .73 + q * .026, .754 + q * .026, mat(r.choice(COR), .6)) for q in range(k)]
        [pendente(x, 1.4, 1.9, quente, 70, mat((.04, .10, .07), .4)) for x in (-.8, .8)]; [luz(x, 2.4, H, quente, 16, .9, .1) for x in (-.9, .9)]
    elif cat == 'eletronica':
        for i in range(3):
            for j in range(2): x = -1.15 + i * 1.15; z = 1.05 + j * .72; cx(x - .5, x + .5, D - .06, D, z, z + .6, mat((.01, .01, .01), .2)); c = r.choice([(.08, .25, .6), (.6, .25, .08), (.1, .45, .3), (.45, .12, .4)]); cx(x - .48, x + .48, D - .065, D - .06, z + .02, z + .58, mat(c, .2, 0, 2.2, 2)); cx(x - .48, x + .1, D - .068, D - .065, z + .02, z + .25, mat(tuple(min(1, v * 1.8) for v in c), .2, 0, 2.2))
        b = mat((.75, .75, .75), .3); [balcao(x - .65, x + .65, 1.1, 1.8, b, mat((.88, .88, .88), .15), .9) for x in (-.8, .8)]
        for x in (-1.3, -.95, -.6, -.25, .3, .65, 1.0, 1.35): o = cx(-.13, .13, -.005, .005, 0, .18, mat((.1, .35, .75), .2, 0, 2.5)); o.location = (x, 1.45, .92); o.rotation_euler = (-.3, 0, 0); cx(x - .13, x + .13, 1.25, 1.42, .9, .912, inox)
        [luz(x, y, H, fria, 13, 1.3, .07) for x in (-.85, .85) for y in (.8, 1.7, 2.5)]
    else:
        estante(-W / 2 + .1, W / 2 - .1, D, .1, 2.2, 5, mad, 'loica', r, .32); balcao(.2, 1.5, 1.6, 2.1, mad, marm); cx(.9, 1.2, 1.8, 2.0, 1.05, 1.25, mat((.05, .05, .05), .3), .01); cx(-1.45, -.35, 1.1, 1.7, .62, .67, mad, .01); [cx(a, a + .05, b, b + .05, 0, .62, mad) for a in (-1.42, -.43) for b in (1.13, 1.62)]
        for i in range(7): R = r.uniform(.05, .09); rev(-1.32 + i * .15, 1.4 + r.uniform(-.15, .15), [(R * .6, .67), (R, .75), (R * .5, .87), (R * .7, .92)], mat(r.choice([(.12, .25, .5), (.8, .78, .7), (.7, .35, .15), (.2, .4, .3)]), .15))
        [pendente(x, 1.4, 1.95, quente, 70, esc) for x in (-.9, .9)]; [luz(x, 2.3, H, quente, 14, .8, .1) for x in (-.9, .9)]
    s.render.filepath = f'{out}/{cat}.png'; s.render.image_settings.file_format = 'PNG'; bpy.ops.render.render(write_still=True)
for c in sys.argv[2:]: faz(c); print('feito', c, flush=True)
