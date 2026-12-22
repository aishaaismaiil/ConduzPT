"""Eletrico (Remodelado, tipo 28) e autocarro amarelos, modelados por codigo. python3 veiculos.py saida"""
import bpy, bmesh, math, sys
from mathutils import Matrix, Vector
out = sys.argv[1]
def novo(): bpy.ops.wm.read_factory_settings(use_empty=True); bpy.app.driver_namespace['L'] = []; M.clear()
M = {}
def mat(n, c, r=.5, m=0):
    if n not in M: x = bpy.data.materials.new(n); x.use_nodes = True; b = x.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = r; b.inputs['Metallic'].default_value = m; M[n] = x
    return M[n]
def fim(o, bev, seg):
    if bev: d = o.modifiers.new('b', 'BEVEL'); d.width = bev; d.segments = seg; d.limit_method = 'ANGLE'
    bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    if bev: bpy.ops.object.modifier_apply(modifier='b')
    for p in o.data.polygons: p.use_smooth = True
    o.data.set_sharp_from_angle(angle=.6)
def cx(c, s, m, bev=0, seg=2, rx=0):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ Matrix.Rotation(rx, 4, 'X') @ Matrix.Diagonal((*s, 1)), verts=bm.verts); me = bpy.data.meshes.new('m'); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new('m', me); bpy.context.scene.collection.objects.link(o); me.materials.append(m); fim(o, bev, seg); return o
def roda(x, y, r, l, m, m2):
    for rr, ll, mm in ((r, l, m), (r * .62, l * 1.06, m2)):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=22, radius1=rr, radius2=rr, depth=ll); bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, r)) @ Matrix.Rotation(math.pi / 2, 4, 'Y'), verts=bm.verts); me = bpy.data.meshes.new('m'); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new('m', me); bpy.context.scene.collection.objects.link(o); me.materials.append(mm); fim(o, .02, 2)
def sai(n):
    os = [o for o in bpy.data.objects]; bpy.ops.object.select_all(action='SELECT'); bpy.context.view_layer.objects.active = os[0]; bpy.ops.object.join(); os[0].name = n; print(n, len(os[0].data.polygons)); bpy.ops.export_scene.gltf(filepath=f'{out}/v_{n}.glb', export_format='GLB')
novo(); am = mat('amarelo', (.86, .53, .02), .3); br = mat('branco', (.85, .83, .76), .35); vd = mat('vidro', (.015, .02, .022), .04); pr = mat('preto', (.02, .02, .02), .7); md = mat('madeira', (.16, .07, .03), .5); cr = mat('cromado', (.6, .6, .6), .3, 1); lz = mat('luz', (.95, .93, .8), .2); vm = mat('vermelho', (.5, .02, .02), .3)
L = 8.4; B = 2.38
cx((0, 0, 1.12), (B, L - .5, .95), am, .10, 4); cx((0, 0, 2.02), (B - .02, L - .56, 1.0), br, .08, 3); cx((0, 0, 1.585), (B + .03, L - .48, .05), md, .01, 1); cx((0, 0, 2.62), (B + .06, L - .3, .20), br, .09, 4); cx((0, 0, 2.80), (B - .5, L - 1.4, .26), br, .10, 4); cx((0, 0, .55), (B - .3, L - 1.6, .4), pr, .04)
for s in (-1, 1):
    for i in range(8): cx((s * (B / 2 - .002), -2.95 + i * .84, 2.10), (.03, .70, .68), vd, .03, 2); cx((s * (B / 2 + .006), -2.95 + i * .84, 2.32), (.03, .70, .02), md)
    for i in range(3): cx((i * .72 - .72, s * (L / 2 - .27), 2.08), (.62, .05, .78), vd, .04, 2)
    cx((0, s * (L / 2 - .24), 1.18), (.30, .10, .30), lz, .12, 4); cx((0, s * (L / 2 - .05), .72), (1.7, .16, .16), pr, .05); cx((0, s * (L / 2 - .30), 2.60), (.95, .12, .24), pr, .03); cx((0, s * (L / 2 - .36), .42), (1.9, .06, .3), pr)
    for i in (-1, 1): cx((i * .85, s * (L / 2 - .235), .98), (.13, .05, .13), vm if s > 0 else lz, .05, 3)
    for w in (-.95, .95): roda(s * .62, w, .36, .12, pr, cr)
cx((0, .9, 3.45), (.05, .05, 1.0), pr); cx((0, .55, 4.1), (.05, 1.0, .05), pr, 0, 1, .55); cx((0, .1, 4.42), (1.3, .05, .05), pr)
sai('eletrico')
novo(); am = mat('amarelo', (.88, .58, .02), .25); br = mat('branco', (.8, .8, .8), .3); vd = mat('vidro', (.012, .016, .018), .04); pr = mat('preto', (.018, .018, .02), .5); cr = mat('cromado', (.55, .55, .56), .35, 1); lz = mat('luz', (.95, .95, .9), .15); vm = mat('vermelho', (.55, .02, .02), .3); lt = mat('letreiro', (.9, .42, .03), .5)
L = 11.9; B = 2.55
cx((0, 0, 1.05), (B, L, 1.45), am, .16, 5); cx((0, 0, 2.25), (B - .02, L - .02, 1.35), pr, .18, 5); cx((0, 0, 3.0), (B - .02, L - .1, .22), am, .10, 4); cx((0, .8, 3.16), (1.7, 4.5, .24), br, .09, 3)
for s in (-1, 1):
    for i in range(7): cx((s * (B / 2 - .012), -4.75 + i * 1.58, 2.18), (.03, 1.48, 1.05), vd, .04, 2)
for y in (-4.7, .2, 3.6): cx((-B / 2 + .005, y, 1.62), (.04, 1.25, 2.3), pr, .03); [cx((-B / 2 - .008, y + d, 1.68), (.03, .54, 2.05), vd, .04) for d in (-.3, .3)]
cx((0, -L / 2 + .012, 1.95), (B - .28, .05, 1.55), vd, .12, 4); cx((0, -L / 2 + .005, 2.92), (1.7, .05, .26), lt, .02); cx((0, L / 2 - .012, 2.3), (B - .5, .05, .9), vd, .1, 3); cx((0, 0, .32), (B - .06, L - .2, .3), pr, .05)
for s in (-1, 1): cx((s * .92, -L / 2 + .01, .85), (.42, .06, .2), lz, .06, 3); cx((s * 1.02, L / 2 - .01, 1.25), (.2, .05, .55), vm, .04); cx((s * 1.42, -L / 2 - .12, 2.35), (.2, .12, .42), pr, .05, 3); cx((s * 1.32, -L / 2 - .04, 2.62), (.28, .05, .05), pr)
for y in (-3.15, 2.9): roda(1.08, y, .49, .32, pr, cr); roda(-1.08, y, .49, .32, pr, cr); [cx((s * (B / 2 - .05), y, .62), (.14, 1.25, .86), pr, .06) for s in (-1, 1)]
sai('autocarro')
