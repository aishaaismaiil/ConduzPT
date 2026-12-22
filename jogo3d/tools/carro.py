"""Prepara o carro do jogo (Blender/bpy): espelha para volante a esquerda, tira o tablier "derretido" do
modelo original e modela um tablier novo (quadrante, volante que roda, ecra, saidas de ar, alavanca, espelhos).
    python3 carro.py carro_original.glb saida.glb"""
import bpy, bmesh, math, sys
from mathutils import Vector, Matrix
src, out = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
scn = bpy.context.scene
ms = [o for o in bpy.data.objects if o.type == 'MESH']
mats = {}
def mat(n, c, r=0.6, m=0.0, a=1.0):
    if n in mats: return mats[n]
    x = bpy.data.materials.new(n); x.use_nodes = True
    b = x.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = r; b.inputs['Metallic'].default_value = m
    b.inputs['Alpha'].default_value = a
    if a < 1: x.blend_method = 'BLEND'
    mats[n] = x; return x
k = 3.76 / 40
M = Matrix.Diagonal((-k, k, k, 1))
for o in ms:
    mw = o.matrix_world.copy(); o.parent = None; o.data = o.data.copy()
    o.data.transform(M @ mw); o.matrix_world = Matrix.Identity(4); o.data.flip_normals()
for o in list(bpy.data.objects):
    if o.type != 'MESH': bpy.data.objects.remove(o)
def sel(os):
    bpy.ops.object.select_all(action='DESELECT')
    for o in os: o.select_set(True)
    bpy.context.view_layer.objects.active = os[0]
body = [o for o in ms if 'Mesh2' in o.name and len(o.data.polygons) > 10]
for o in [o for o in ms if len(o.data.polygons) < 10]: bpy.data.objects.remove(o)
ms = [o for o in bpy.data.objects if o.type == 'MESH']
sel(body); bpy.ops.object.join(); b = body[0]; b.name = 'corpo'
ms = [o for o in bpy.data.objects if o.type == 'MESH']
bm = bmesh.new(); bm.from_mesh(b.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
from mathutils.bvhtree import BVHTree
bvh = BVHTree.FromBMesh(bm); kill = []
for f in bm.faces:
    x, y, z = f.calc_center_median(); ax = abs(x)
    dash = (ax < 0.63 and -0.82 < y < -0.16 and 0.29 < z < 1.04) or (ax < 0.56 and -0.82 < y < -0.45 and z < 1.135 and z > 0.9)
    wheel = 0.12 < x < 0.57 and -0.5 < y < -0.12 and 0.55 < z < 1.23 and not (x > 0.545 and z > 1.08)
    tela = ax < 0.2 and ((-0.6 < y < -0.3 and 0.3 < z < 1.2) or (-0.76 < y < -0.3 and 1.088 < z < 1.2))
    cons = ax < 0.135 and -0.6 < y < 0.32 and 0.29 < z < 0.86
    porta = 0.50 < ax < 0.80 and -0.84 < y < 0.45 and 0.3 < z < 0.93
    if porta: # so o forro de dentro: tem de haver chapa do lado de fora
        g = 1 if x > 0 else -1; porta = bvh.ray_cast(Vector((x + g * 0.006, y, z)), Vector((g, 0, 0)), 0.3)[0] is not None
    if dash or wheel or tela or cons or porta: kill.append(f)
bmesh.ops.delete(bm, geom=kill, context='FACES'); bm.to_mesh(b.data); bm.free()
d = b.modifiers.new('d', 'DECIMATE'); d.ratio = 0.42; sel([b]); bpy.ops.object.modifier_apply(modifier='d')
# materiais pela cor da textura: pintura / escuro / farois
img = [n for m in b.data.materials for n in m.node_tree.nodes if n.type == 'TEX_IMAGE'][0].image
W, H = img.size; px = list(img.pixels); uv = b.data.uv_layers.active.data
base = b.data.materials[0]; base.name = 'pintura'
esc = base.copy(); esc.name = 'plastico'; ft = base.copy(); ft.name = 'farol_tras'; ff = base.copy(); ff.name = 'farol_frente'
b.data.materials.clear()
for m in (base, esc, ft, ff): b.data.materials.append(m)
for p in b.data.polygons:
    u = sum(uv[i].uv[0] for i in p.loop_indices) / 3 % 1; v = sum(uv[i].uv[1] for i in p.loop_indices) / 3 % 1
    i = (int(v * (H - 1)) * W + int(u * (W - 1))) * 4; r, g, bl = px[i:i + 3]
    x, y, z = p.center
    p.material_index = 0 if (r > 0.22 and r > bl * 1.9 and g > bl * 1.15 and g > r * 0.22) else 1
    if y > 1.35 and 0.75 < z < 1.06 and abs(x) > 0.38 and r > 0.12 and r > g * 2.6: p.material_index = 2
    if y < -1.2 and 0.62 < z < 0.92 and abs(x) > 0.4 and (r + g + bl) > 0.9 and abs(r - bl) < 0.25: p.material_index = 3
    p.use_smooth = True
b.data.normals_split_custom_set_from_vertices([(0, 0, 0)] * len(b.data.vertices))
# vidros e rodas
for o in [o for o in ms if 'Glass' in o.name]:
    o.name = 'vidros'; o.data.materials.clear(); o.data.materials.append(mat('vidro', (0.35, 0.42, 0.42), 0.02, 0, 0.12))
for o in [o for o in ms if 'Wheel' in o.name]:
    vs = [v.co for v in o.data.vertices]; c = Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])
    o.data.transform(Matrix.Translation(-c)); o.location = c
    o.name = 'roda_' + ('f' if c.y < 0 else 't') + ('e' if c.x > 0 else 'd'); o.data.materials[0].name = 'roda'
    d = o.modifiers.new('d', 'DECIMATE'); d.ratio = 0.4; sel([o]); bpy.ops.object.modifier_apply(modifier='d')
    for p in o.data.polygons: p.use_smooth = True
# ---------------------------------------------------------------- tablier novo
preto = mat('tablier', (0.022, 0.023, 0.025), 0.78); cinza = mat('tablier2', (0.055, 0.057, 0.06), 0.7)
cromo = mat('cromado', (0.62, 0.63, 0.65), 0.28, 1.0); piano = mat('piano', (0.008, 0.008, 0.01), 0.12)
pele = mat('pele', (0.018, 0.018, 0.019), 0.55); borr = mat('borracha', (0.012, 0.012, 0.012), 0.9)
novos = []
def obj(n, bm, m, bev=0.0, seg=3, sub=0, coll=None):
    me = bpy.data.meshes.new(n); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(n, me); scn.collection.objects.link(o); me.materials.append(m)
    if bev: x = o.modifiers.new('b', 'BEVEL'); x.width = bev; x.segments = seg; x.limit_method = 'ANGLE'; x.angle_limit = math.radians(25)
    if sub: x = o.modifiers.new('s', 'SUBSURF'); x.levels = sub
    sel([o])
    for x in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=x.name)
    for p in me.polygons: p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(38))
    (coll if coll is not None else novos).append(o); return o
def perfil(n, pts, x0, x1, m, bev=0.012, curva=0.0, nx=14):
    """perfil (y, z) puxado ao longo de x; curva = as pontas recuam (tablier ligeiramente em arco)"""
    bm = bmesh.new(); rings = []
    for i in range(nx + 1):
        x = x0 + (x1 - x0) * i / nx; rec = curva * (x / 0.7) ** 2
        rings.append([bm.verts.new((x, y + rec * (1 if y > -0.7 else 0), z)) for y, z in pts])
    for a, c in zip(rings, rings[1:]):
        for j in range(len(pts)): bm.faces.new((a[j], a[(j + 1) % len(pts)], c[(j + 1) % len(pts)], c[j]))
    bm.faces.new(rings[0]); bm.faces.new(rings[-1]); return obj(n, bm, m, bev)
def caixa(n, c, s, m, bev=0.006, rot=None, coll=None, seg=3):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); T = Matrix.Translation(c) @ (rot or Matrix.Identity(4)) @ Matrix.Diagonal((*s, 1))
    bmesh.ops.transform(bm, matrix=T, verts=bm.verts); return obj(n, bm, m, bev, seg, coll=coll)
def cil(n, c, r, h, m, eixo=None, bev=0.002, r2=None, coll=None, s=28):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=s, radius1=r, radius2=r if r2 is None else r2, depth=h)
    T = Matrix.Translation(c) @ (eixo or Matrix.Identity(4)); bmesh.ops.transform(bm, matrix=T, verts=bm.verts); return obj(n, bm, m, bev, 2, coll=coll)
RX = lambda g: Matrix.Rotation(math.radians(g), 4, 'X'); RY = lambda g: Matrix.Rotation(math.radians(g), 4, 'Y')
perfil('topo', [(-0.98, 1.05), (-0.80, 1.062), (-0.60, 1.022), (-0.50, 0.995), (-0.445, 0.965), (-0.43, 0.925), (-0.47, 0.905), (-0.98, 0.90)], -0.70, 0.70, preto, 0.014, -0.05)
perfil('friso', [(-0.50, 0.907), (-0.434, 0.905), (-0.430, 0.872), (-0.50, 0.868)], -0.69, 0.69, mat('friso', (0.30, 0.31, 0.32), 0.35, 0.8), 0.006, -0.05)
perfil('baixo', [(-0.60, 0.872), (-0.445, 0.870), (-0.425, 0.80), (-0.43, 0.70), (-0.50, 0.58), (-0.62, 0.50), (-0.70, 0.50)], -0.69, 0.69, cinza, 0.02, -0.05)
caixa('luvas', (-0.42, -0.4335, 0.755), (0.36, 0.02, 0.15), preto, 0.012, RX(4))
perfil('chao', [(-0.86, 0.62), (-0.80, 0.34), (-0.70, 0.285), (0.55, 0.285), (0.55, 0.26), (-0.88, 0.26)], -0.68, 0.68, mat('alcatifa', (0.02, 0.02, 0.021), 0.98), 0.004, 0, 2)
perfil('cowl', [(-1.06, 1.05), (-0.60, 1.03), (-0.60, 0.98), (-1.06, 0.98)], -0.55, 0.55, preto, 0.004, 0, 2)
# pala do quadrante
bm = bmesh.new(); n = 18; sec = []
for y, k2 in ((-0.60, 0.9), (-0.50, 1.0), (-0.375, 1.03), (-0.375, 0.95), (-0.50, 0.88)):
    r = []
    for i in range(n + 1):
        a = math.pi * i / n; cx = math.copysign(abs(math.cos(a)) ** 0.45, math.cos(a)); r.append(bm.verts.new((0.36 + 0.160 * k2 * cx, y, 0.935 + 0.108 * k2 * math.sin(a) ** 0.55)))
    sec.append(r)
for a, c in zip(sec, sec[1:]):
    for i in range(n): bm.faces.new((a[i], a[i + 1], c[i + 1], c[i]))
obj('pala', bm, preto)
def plano(n, c, w, h, m, inc=0.0, z=0.0, yaw=0.0):
    """retangulo virado para tras (para o condutor, +Y), com UV 0-1"""
    bm = bmesh.new(); u = bm.loops.layers.uv.new('UVMap')
    v = [bm.verts.new(p) for p in ((w / 2, 0, -h / 2), (-w / 2, 0, -h / 2), (-w / 2, 0, h / 2), (w / 2, 0, h / 2))]
    f = bm.faces.new(v)
    for l, t in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))): l[u].uv = t
    me = bpy.data.meshes.new(n); bm.normal_update(); 
    if f.normal.y < 0: f.normal_flip()
    bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(n, me); scn.collection.objects.link(o); me.materials.append(m)
    o.location = c; o.rotation_euler = (math.radians(-inc), 0, math.radians(yaw)); return o
plano('quadrante', (0.36, -0.416, 0.976), 0.270, 0.106, mat('m_quadrante', (0, 0, 0), 0.3), -14)
caixa('fundoq', (0.36, -0.430, 0.976), (0.29, 0.015, 0.118), piano, 0.004, RX(14))
# ecra central (GPS)
caixa('ecra_m', (0, -0.452, 1.015), (0.262, 0.018, 0.158), piano, 0.007, RX(10))
plano('ecra', (0, -0.4415, 1.015), 0.240, 0.135, mat('m_ecra', (0, 0, 0), 0.2), -10)
# saidas de ar
for x, w in ((0.615, 0.12), (-0.60, 0.13), (0.085, 0.13), (-0.085, 0.13)):
    dy = -0.05 * (x / 0.7) ** 2
    caixa('ar', (x, -0.432 + dy, 0.838), (w, 0.022, 0.054), cromo, 0.008); caixa('ar', (x, -0.4245 + dy, 0.838), (w - 0.012, 0.012, 0.044), borr, 0.004)
    for j in range(4): caixa('ar', (x, -0.4200 + dy, 0.823 + 0.010 * j), (w - 0.016, 0.012, 0.0028), preto, 0.0008, RX(-22), seg=1)
    caixa('ar', (x, -0.4135 + dy, 0.838), (0.010, 0.012, 0.016), cromo, 0.002, seg=1)
# climatizacao
caixa('clima', (0, -0.4245, 0.755), (0.27, 0.018, 0.075), piano, 0.006)
for x in (-0.09, 0, 0.09):
    cil('botao', (x, -0.408, 0.755), 0.024, 0.024, cromo, RX(90)); cil('botao', (x, -0.397, 0.755), 0.019, 0.012, preto, RX(90)); caixa('botao', (x, -0.390, 0.768), (0.0025, 0.002, 0.010), mat('branco', (0.9, 0.9, 0.9), 0.5), 0)
caixa('warn', (0, -0.424, 0.895), (0.03, 0.02, 0.016), mat('vermelho', (0.5, 0.02, 0.02), 0.4), 0.003)
# consola, fole, alavanca, travao de mao
perfil('consola', [(-0.50, 0.70), (-0.40, 0.62), (-0.30, 0.535), (0.02, 0.515), (0.34, 0.56), (0.36, 0.28), (-0.55, 0.28)], -0.118, 0.118, cinza, 0.018, 0, 2)
caixa('mold', (0, -0.15, 0.528), (0.15, 0.20, 0.012), piano, 0.005, RX(-3))
for i in range(5): cil('fole', (0, -0.16 + 0.002 * i, 0.540 + 0.011 * i), 0.055 - 0.0095 * i, 0.013, pele, r2=0.049 - 0.0095 * i, bev=0.003)
alav = []
cil('a', (0, 0, 0.07), 0.0065, 0.14, cromo, coll=alav)
bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=0.026); bmesh.ops.transform(bm, matrix=Matrix.Translation((0, 0, 0.155)) @ Matrix.Diagonal((0.92, 1.0, 1.25, 1)), verts=bm.verts); obj('a', bm, pele, coll=alav)
cil('a', (0, 0, 0.183), 0.0165, 0.007, piano, coll=alav, bev=0.002); cil('a', (0, 0, 0.128), 0.0145, 0.008, cromo, coll=alav)
sel(alav); bpy.ops.object.join(); alav[0].name = 'alavanca'; alav[0].location = (0, -0.152, 0.565)
tm = []
caixa('t', (0, -0.07, 0.03), (0.028, 0.20, 0.03), pele, 0.011, RX(-6), coll=tm); cil('t', (0, -0.176, 0.041), 0.010, 0.012, cromo, RX(84), coll=tm)
sel(tm); bpy.ops.object.join(); tm[0].name = 'travao_mao'; tm[0].location = (-0.055, 0.20, 0.545)
# comandos atras do volante
caixa('com', (0.50, -0.360, 0.895), (0.12, 0.014, 0.018), preto, 0.006, RY(10)); caixa('com', (0.22, -0.360, 0.895), (0.12, 0.014, 0.018), preto, 0.006, RY(-10))
cil('coluna', (0.36, -0.385, 0.862), 0.048, 0.13, preto, RX(68), 0.01)
# pedais
for x, w in ((0.27, 0.05), (0.36, 0.06), (0.46, 0.055)): caixa('pedal', (x, -0.62, 0.36), (w, 0.012, 0.075), borr, 0.004, RX(-35))
# volante (roda em Z local)
vol = []; Rv = 0.177
bm = bmesh.new(); N, K = 56, 14; g = []
for i in range(N):
    a = 2 * math.pi * i / N; flat = 1 - 0.05 * max(0, -math.sin(a)) ** 6; r = []
    for j in range(K):
        t = 2 * math.pi * j / K; rr = 0.0150 + 0.0012 * (1 + math.cos(4 * a)) / 2; R = Rv * flat + rr * math.cos(t); r.append(bm.verts.new((R * math.cos(a), R * math.sin(a), rr * 1.12 * math.sin(t))))
    g.append(r)
for i in range(N):
    for j in range(K): bm.faces.new((g[i][j], g[(i + 1) % N][j], g[(i + 1) % N][(j + 1) % K], g[i][(j + 1) % K]))
obj('v', bm, pele, coll=vol)
bm = bmesh.new(); prof = [(0.0, 0.030), (0.035, 0.029), (0.058, 0.022), (0.068, 0.008), (0.066, -0.02)]; g = []
for r0, z in prof:
    g.append([bm.verts.new((r0 * 1.12 * math.cos(2 * math.pi * i / 32), r0 * 0.92 * math.sin(2 * math.pi * i / 32) - 0.004, z)) for i in range(32)] if r0 else None)
c0 = bm.verts.new((0, -0.004, 0.030))
for i in range(32):
    bm.faces.new((c0, g[1][i], g[1][(i + 1) % 32]))
    for a, c in zip(g[1:], g[2:]): bm.faces.new((a[i], c[i], c[(i + 1) % 32], a[(i + 1) % 32]))
obj('v', bm, preto, coll=vol)
bm = bmesh.new(); bmesh.ops.create_circle(bm, cap_ends=True, segments=24, radius=0.015); bmesh.ops.transform(bm, matrix=Matrix.Translation((0, 0.0, 0.0305)), verts=bm.verts); obj('v', bm, cromo, coll=vol)
for sx in (1, -1):
    caixa('v', (sx * 0.118, 0.004, 0.004), (0.12, 0.044, 0.014), preto, 0.006, coll=vol); caixa('v', (sx * 0.112, 0.004, 0.0125), (0.060, 0.030, 0.006), piano, 0.003, coll=vol)
    caixa('v', (sx * 0.145, 0.004, 0.0105), (0.006, 0.046, 0.010), cromo, 0.002, coll=vol)
    for j in (-1, 0, 1): caixa('v', (sx * (0.112 + 0.017 * j), 0.004, 0.0165), (0.012, 0.012, 0.003), cinza, 0.001, coll=vol, seg=1)
    caixa('v', (sx * 0.022, -0.115, 0.002), (0.016, 0.12, 0.012), cromo, 0.004, coll=vol)
sel(vol); bpy.ops.object.join(); v = vol[0]; v.name = 'volante'
ev = bpy.data.objects.new('eixo_volante', None); scn.collection.objects.link(ev); ev.location = (0.36, -0.300, 0.880); ev.rotation_euler = (math.radians(-90 + 24 + 0), 0, math.radians(0))
# eixo local Z do volante aponta para o condutor (+Y e para cima); X local = direita do condutor (-X)
zc = Vector((0, math.cos(math.radians(24)), math.sin(math.radians(24)))); xc = Vector((-1, 0, 0)); yc = zc.cross(xc)
ev.rotation_euler = Matrix((xc, yc, zc)).transposed().to_euler(); v.parent = ev
# espelhos
esp = mat('m_espelho', (0.5, 0.5, 0.5), 0.05, 1)
caixa('retro', (0, -0.225, 1.325), (0.25, 0.022, 0.070), preto, 0.010, Matrix.Rotation(math.radians(-14), 4, 'Z') @ RX(-6)); caixa('retro', (0, -0.262, 1.365), (0.03, 0.05, 0.05), preto, 0.01)
e = plano('espelho_c', (0.0033, -0.2128, 1.3262), 0.236, 0.058, esp, 6, 0, -14)
plano('espelho_e', (0.836, -0.462, 1.108), 0.138, 0.112, esp, 0, 0, 8); plano('espelho_d', (-0.836, -0.462, 1.108), 0.138, 0.112, esp, 0, 0, -8)
# forros das portas
for sx in (1, -1):
    bm = bmesh.new(); pf = [(0.742, 0.33), (0.672, 0.35), (0.664, 0.62), (0.612, 0.650), (0.606, 0.690), (0.655, 0.712), (0.668, 0.80), (0.690, 0.905), (0.742, 0.925)]; an = []
    for y in (-0.72, -0.60, -0.42, 0.10, 0.36, 0.44):
        k = 0.0 if y in (-0.72, 0.44) else 1.0; an.append([bm.verts.new((sx * (x if not 0.6 < z < 0.75 else 0.655 + (x - 0.655) * k), y, z)) for x, z in pf])
    for a, c in zip(an, an[1:]):
        for j in range(len(pf) - 1): bm.faces.new((a[j], a[j + 1], c[j + 1], c[j]))
    obj('forro', bm, cinza)
    caixa('puxador', (sx * 0.655, -0.33, 0.775), (0.018, 0.11, 0.026), cromo, 0.006); caixa('vidrosb', (sx * 0.632, -0.33, 0.696), (0.034, 0.13, 0.008), piano, 0.003)
    for j in range(3): caixa('vidrosb', (sx * 0.632, -0.37 + 0.04 * j, 0.702), (0.018, 0.024, 0.006), preto, 0.002, seg=1)
    cil('coluna', (sx * 0.668, -0.50, 0.46), 0.075, 0.012, borr, RY(90)); caixa("peit", (sx * 0.705, -0.16, 0.925), (0.07, 1.16, 0.018), preto, 0.005)
sel(novos); bpy.ops.object.join(); novos[0].name = 'tablier'
tot = 0
for o in bpy.data.objects:
    if o.type == 'MESH': tot += len(o.data.polygons); print(o.name, len(o.data.polygons), [round(x, 2) for x in o.location])
print('total', tot)
for i in bpy.data.images: print(i.name, i.size[:])
bpy.ops.wm.save_as_mainfile(filepath='/tmp/carro_novo.blend')
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=85, export_yup=True, export_apply=True)
