"""Arvores para o jogo a partir de modelos CC0 do Poly Haven. As folhas reais (milhoes) sao fotografadas em "ramos"
(atlas 1024 com transparencia) e a copa e refeita com poucas centenas de cartoes no sitio das folhas verdadeiras.
    python3 arvores.py pasta_modelos nome altura_m saida      -> saida/a_nome.glb + saida/a_nome_atlas.png/_fora.png"""
import bpy, bmesh, sys, numpy as np, math, os
from mathutils import Vector, Matrix
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
D, n, H, out = sys.argv[1], sys.argv[2], float(sys.argv[3]), sys.argv[4]
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=f'{D}/{n}/{n}.gltf')
o = [x for x in bpy.data.objects if x.type == 'MESH'][0]; me = o.data
k = H / o.dimensions.z; me.transform(Matrix.Scale(k, 4) @ o.matrix_world); o.matrix_world = Matrix.Identity(4)
nv = len(me.vertices); V = np.empty(nv * 3, 'f4'); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3); V[:, 2] -= V[:, 2].min()
me.vertices.foreach_set('co', V.ravel()); nf = len(me.polygons)
mi = np.empty(nf, 'i4'); me.polygons.foreach_get('material_index', mi); L = np.empty(len(me.loops), 'i4'); me.loops.foreach_get('vertex_index', L); F = L.reshape(-1, 3)
li = [i for i, m in enumerate(me.materials) if 'leaves' in m.name][0]; C = V[F].mean(1)
sc.render.engine = 'CYCLES'; sc.cycles.samples = 20; sc.render.film_transparent = True; sc.view_settings.view_transform = 'Standard'
w = bpy.data.worlds.new('w'); sc.world = w; w.node_tree.nodes['Background'].inputs[0].default_value = (1, 1, 1, 1); w.node_tree.nodes['Background'].inputs[1].default_value = 1.35
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co; cam.clip_end = 100
def foto(f, p, d, tam, rx, ry):
    co.location = Vector(p) - Vector(d) * 30; co.rotation_euler = Vector(d).to_track_quat('-Z', 'Y').to_euler(); cam.ortho_scale = tam; sc.render.resolution_x, sc.render.resolution_y = rx, ry
    sc.render.filepath = f; bpy.ops.render.render(write_still=True)
R = max(abs(V[:, 0]).max(), abs(V[:, 1]).max()) * 2; W = max(R, H) * 1.02
foto(f'{out}/_{n}_f.png', (0, 0, W / 2 - 0.01 * H), (0, 1, 0), W, 512, 512)
# cartoes: centros das folhas por voxel
lc = C[mi == li]; g = (len(np.unique(np.floor(lc / 0.5), axis=0)) / 300) ** (1 / 2.6) * 0.5
vx, inv, cn = np.unique(np.floor(lc / g), axis=0, return_inverse=True, return_counts=True); inv = inv.ravel()
ce = np.c_[[np.bincount(inv, lc[:, i]) / cn for i in range(3)]].T; ok = cn > np.percentile(cn, 12); ce, cn = ce[ok], cn[ok]; print(n, 'voxel', round(g, 2), 'cartoes', len(ce), 'copa', lc.min(0), lc.max(0))
tam = g * 2.5
# 4 ramos fotografados (so as faces perto do centro escolhido)
alvo = np.argsort(-cn)[[2, len(cn) // 9, len(cn) // 5, len(cn) // 3]]; mid = lc.mean(0)
for i, a in enumerate(alvo):
    p = ce[a]; near = np.nonzero((np.linalg.norm(C - p, axis=1) < tam * 0.46) & (mi != [j for j, m in enumerate(me.materials) if 'trunk' in m.name or m.name == n][0]))[0]
    if len(near) > 60000: near = np.random.default_rng(1).permutation(near)[:60000]
    u, iv = np.unique(F[near], return_inverse=True); m2 = bpy.data.meshes.new('r'); iv = iv.reshape(-1, 3)
    m2.from_pydata(V[u].tolist(), [], iv.tolist()); uv = np.empty(len(me.loops) * 2, 'f4'); me.uv_layers.active.data.foreach_get('uv', uv); uv = uv.reshape(-1, 3, 2)[near]
    m2.uv_layers.new(name='UVMap').data.foreach_set('uv', uv.ravel())
    for m in me.materials: m2.materials.append(m)
    m2.polygons.foreach_set('material_index', mi[near])
    for ca in me.color_attributes: q = m2.color_attributes.new(ca.name, 'FLOAT_COLOR', 'POINT'); q.data.foreach_set('color', np.ones(len(u) * 4, 'f4'))
    o2 = bpy.data.objects.new('r', m2); sc.collection.objects.link(o2); o.hide_render = True
    d = Vector((mid - p) * [1, 1, 0.4]); d = d.normalized() if d.length > 0.1 else Vector((0, 1, 0)); foto(f'{out}/_{n}_{i}.png', p, d, tam * 0.94, 512, 512); bpy.data.objects.remove(o2)
from PIL import Image
at = Image.new('RGBA', (1024, 1024))
for i in range(4): at.paste(Image.open(f'{out}/_{n}_{i}.png').convert('RGBA'), ((i % 2) * 512, (i // 2) * 512))
def sangra(im):
    a = np.asarray(im).astype('f4'); al = a[..., 3:] / 255; rgb = a[..., :3]; m = (al > .4).astype('f4'); acc = rgb * m; ww = m.copy()
    media = (rgb * m).sum((0, 1)) / m.sum()
    for s in (1, 2, 4, 8, 16):
        for ax in (0, 1):
            for dd in (s, -s): r = np.roll(acc, dd, ax); q = np.roll(ww, dd, ax); vazio = ww == 0; acc = np.where(vazio, r, acc); ww = np.where(vazio, q, ww)
    c = np.where(ww > 0, acc, media); return Image.fromarray(np.dstack([c, np.clip(al[..., 0] * 1.25, 0, 1) * 255]).astype('u1'), 'RGBA')
sangra(at).save(f'{out}/a_{n}_atlas.png'); sangra(Image.open(f'{out}/_{n}_f.png').convert('RGBA').resize((256, 256), 3)).save(f'{out}/a_{n}_fora.png')
for i in '0123f': os.remove(f'{out}/_{n}_{i}.png')
# tronco: so as pecas grandes
bi = np.nonzero(mi != li)[0]; FF = F[bi]; q = np.unique(np.round(V[FF.ravel()], 3), axis=0, return_inverse=True)[1].reshape(-1, 3); N = q.max() + 1
nc, lab = connected_components(coo_matrix((np.ones(len(q) * 2), (np.r_[q[:, 0], q[:, 1]], np.r_[q[:, 1], q[:, 2]])), shape=(N, N)), directed=False); fl = lab[q[:, 0]]
mn = np.full((nc, 3), 1e9); mx = -mn; [np.minimum.at(mn, fl, V[FF[:, j]]) or np.maximum.at(mx, fl, V[FF[:, j]]) for j in range(3)]
rk = np.argsort(-np.linalg.norm(mx - mn, axis=1))[:9]; keep = np.isin(fl, rk); FF = FF[keep]; u, iv = np.unique(FF, return_inverse=True)
tm = bpy.data.meshes.new('t'); tm.from_pydata(V[u].tolist(), [], iv.reshape(-1, 3).tolist()); uv = np.empty(len(me.loops) * 2, 'f4'); me.uv_layers.active.data.foreach_get('uv', uv)
tm.uv_layers.new(name='UVMap').data.foreach_set('uv', uv.reshape(-1, 3, 2)[bi][keep].ravel()); bm = bmesh.new(); bm.from_mesh(tm); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.03 if len(tm.polygons) > 80000 else 0.003); bm.to_mesh(tm); bm.free()
to = bpy.data.objects.new('tronco', tm); sc.collection.objects.link(to); bpy.ops.object.select_all(action='DESELECT'); to.select_set(True); bpy.context.view_layer.objects.active = to
for _ in range(3):
    if len(tm.polygons) > 750: d = to.modifiers.new('d', 'DECIMATE'); d.ratio = 700 / len(tm.polygons); bpy.ops.object.modifier_apply(modifier='d'); tm = to.data
for p in tm.polygons: p.use_smooth = True
print('pecas', nc, 'tronco', len(tm.polygons))
tr = bpy.data.materials.new('tronco'); tr.diffuse_color = (.2, .15, .1, 1); tm.materials.append(tr)
rng = np.random.default_rng(7); P = []; T = []; Nn = []
def cart(c, s, i):
    fora = c - mid; fora[2] *= 0.7; nn = fora / max(.01, np.linalg.norm(fora)) + rng.normal(0, .55, 3); nn /= np.linalg.norm(nn); up = np.array([0, 0, 1.]) + rng.normal(0, .35, 3)
    x = np.cross(up, nn); x /= np.linalg.norm(x); y = np.cross(nn, x); s = s / 2 * rng.uniform(.85, 1.2); fl = 1 if rng.random() < .5 else -1; a, b = (i % 2) * .5, .5 - (i // 2) * .5
    for sx, sy, uu, vv in ((-1, -1, 0, 0), (1, -1, 1, 0), (1, 1, 1, 1), (-1, 1, 0, 1)): 
        q = c + x * s * sx + y * s * sy; P.append(q); T.append(((a + (uu if fl > 0 else 1 - uu) * .5), b + vv * .5)); e = (q - mid) * [1, 1, .8] + [0, 0, .25 * H * .2]; Nn.append(e / np.linalg.norm(e))
for j, c in enumerate(ce): cart(c.copy(), tam, j % 4)
lm = bpy.data.meshes.new('f'); lm.from_pydata(np.array(P).tolist(), [], [(4 * i, 4 * i + 1, 4 * i + 2, 4 * i + 3) for i in range(len(P) // 4)]); lm.uv_layers.new(name='UVMap').data.foreach_set('uv', np.array(T, 'f4').ravel())
lm.polygons.foreach_set('use_smooth', [True] * len(lm.polygons)); lm.normals_split_custom_set_from_vertices(np.array(Nn).tolist()); fm = bpy.data.materials.new('folhas'); lm.materials.append(fm); lo = bpy.data.objects.new('folhas', lm); sc.collection.objects.link(lo)
bpy.data.objects.remove(o); bpy.data.objects.remove(co); bpy.ops.export_scene.gltf(filepath=f'{out}/a_{n}.glb', export_format='GLB', export_materials='PLACEHOLDER'); print('OK', n, W, os.path.getsize(f'{out}/a_{n}.glb') // 1024)
