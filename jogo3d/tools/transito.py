"""Carros do transito: tira o interior (nao se ve), escurece os vidros e reduz. python3 transito.py saida ficheiro.glb nome comprimento [rodar]"""
import bpy, sys, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
out, src, nome, comp, rot = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), float(sys.argv[5])
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=src); sc = bpy.context.scene
tirar = ('tablier', 'volante', 'quadrante', 'ecra', 'espelho', 'alavanca', 'travao', 'Shadow', 'shadow', 'LOD', 'Moving', 'Interior', 'interior')
ms = []
for o in list(bpy.data.objects):
    if o.type != 'MESH': continue
    if any(t in o.name for t in tirar) or any(t in (o.parent.name if o.parent else '') for t in tirar): bpy.data.objects.remove(o); continue
    mw = o.matrix_world.copy(); o.parent = None; o.data = o.data.copy(); o.data.transform(mw); o.matrix_world = Matrix.Identity(4); ms.append(o)
bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in ms]; bpy.context.view_layer.objects.active = ms[0]; bpy.ops.object.join(); o = ms[0]; me = o.data
if rot: me.transform(Matrix.Rotation(math.radians(rot), 4, 'Z'))
V = [v.co for v in me.vertices]; mn = [min(v[i] for v in V) for i in range(3)]; mx = [max(v[i] for v in V) for i in range(3)]; k = comp / (mx[1] - mn[1])
me.transform(Matrix.Scale(k, 4) @ Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2])))
for m in me.materials:
    b = [n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'] if m else []
    if m and any(w in m.name.lower() for w in ('glass', 'vidro', 'window')) and b: 
        for l in list(b[0].inputs['Base Color'].links) + list(b[0].inputs['Alpha'].links): m.node_tree.links.remove(l)
        b[0].inputs['Base Color'].default_value = (.012, .015, .017, 1); b[0].inputs['Alpha'].default_value = 1; b[0].inputs['Roughness'].default_value = .05; m.name = 'vidro'
t = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons]); D = [Vector((math.cos(a) * c, math.sin(a) * c, s)).normalized() for s, c in ((0.05, 1), (.35, .94), (.8, .6)) for a in [i * math.pi / 5 for i in range(10)]] + [Vector((0, 0, 1))]
import bmesh
bm = bmesh.new(); bm.from_mesh(me); K = []
for f in bm.faces:
    c = f.calc_center_median(); vis = False
    for s in (1, -1):
        p = c + f.normal * .004 * s
        for d in D:
            if d.dot(f.normal) * s > 0.02 and t.ray_cast(p, d, 9)[0] is None: vis = True; break
        if vis: break
    if not vis: K.append(f)
print(nome, 'faces', len(bm.faces), 'escondidas', len(K)); bmesh.ops.delete(bm, geom=K, context='FACES'); bm.to_mesh(me); bm.free()
for p in me.polygons: p.use_smooth = True
def copia(n, alvo):
    q = o.copy(); q.data = me.copy(); q.name = n; sc.collection.objects.link(q); bpy.ops.object.select_all(action='DESELECT'); q.select_set(True); bpy.context.view_layer.objects.active = q
    if len(q.data.polygons) > alvo: d = q.modifiers.new('d', 'DECIMATE'); d.ratio = alvo / len(q.data.polygons); bpy.ops.object.modifier_apply(modifier='d')
    print(n, len(q.data.polygons)); return q
copia('perto', 7500); copia('longe', 1300); bpy.data.objects.remove(o)
for i in bpy.data.images:
    if i.size[0] > 512: i.scale(512, 512)
bpy.ops.export_scene.gltf(filepath=f'{out}/t_{nome}.glb', export_format='GLB', export_image_format='JPEG', export_jpeg_quality=82); import os; print('OK', nome, [round(x, 2) for x in o.dimensions] if False else '', os.path.getsize(f'{out}/t_{nome}.glb') // 1024)
