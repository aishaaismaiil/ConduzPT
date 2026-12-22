"""Pessoas realistas (Microsoft Rocketbox, licenca MIT) -> .glb leves com animacao de andar e de esperar.
    python3 pessoas.py pasta_rocketbox pasta_saida Nome1 Nome2 ..."""
import bpy, sys, glob, os, re
R, out, names = sys.argv[1], sys.argv[2], sys.argv[3:]
KEEP = re.compile(r'Bip01( (Pelvis|Spine\d?|Neck|Head|[LR] (Clavicle|UpperArm|Forearm|Hand|Thigh|Calf|Foot|Toe0)))?$')
def tex(f, s):
    i = bpy.data.images.load(f); i.scale(s, s)
    return i
for n in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    D = f'{R}/Assets/Avatars/Adults/{n}'
    bpy.ops.import_scene.fbx(filepath=f'{D}/Export/{n}.fbx')
    arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]; me = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    g = 'f' if n.startswith('F') else 'm'; acts = {}
    for k, f in (('andar', f'all_animations_max_motextr_xy/{g}_walk_neutral_01'), ('parado', f'all_animations_max_motextr_static/{g}_idle_neutral_01')):
        old = set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=f'{R}/Assets/Animations/{f}.max.fbx')
        new = [o for o in set(bpy.data.objects) - old]; a2 = [o for o in new if o.type == 'ARMATURE'][0]; acts[k] = a2.animation_data.action; acts[k].name = k
        for o in new: bpy.data.objects.remove(o)
    # juntar os pesos dos dedos e da cara aos ossos principais
    vg = me.vertex_groups; par = {b.name: b for b in arm.data.bones}
    def alvo(nm):
        b = par.get(nm)
        while b and not KEEP.match(b.name): b = b.parent
        return b.name if b else None
    idx = {v.index: v.name for v in vg}; W = []
    for v in me.data.vertices:
        w = {}
        for e in v.groups:
            t = alvo(idx[e.group]); 
            if t: w[t] = w.get(t, 0) + e.weight
        W.append(w)
    vg.clear(); G = {b: vg.new(name=b) for b in par if KEEP.match(b)}
    for i, w in enumerate(W):
        for t, x in w.items(): G[t].add([i], x, 'REPLACE')
    bpy.ops.object.select_all(action='DESELECT'); me.select_set(True); bpy.context.view_layer.objects.active = me
    d = me.modifiers.new('d', 'DECIMATE'); d.ratio = min(1, 3400 / len(me.data.polygons)); bpy.ops.object.modifier_move_to_index(modifier='d', index=0); bpy.ops.object.modifier_apply(modifier='d')
    bpy.ops.object.select_all(action='DESELECT'); arm.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for b in list(arm.data.edit_bones):
        if not KEEP.match(b.name): arm.data.edit_bones.remove(b)
    bpy.ops.object.mode_set(mode='OBJECT')
    for m in me.data.materials:
        kind = m.name.split('_')[-1]; f = glob.glob(f'{D}/Textures/*_{kind}_color.tga')
        m.node_tree.nodes.clear() if m.use_nodes else setattr(m, 'use_nodes', True)
        nt = m.node_tree; b = nt.nodes.new('ShaderNodeBsdfPrincipled'); o = nt.nodes.new('ShaderNodeOutputMaterial'); nt.links.new(b.outputs[0], o.inputs[0]); b.inputs['Roughness'].default_value = 0.85
        if f:
            t = nt.nodes.new('ShaderNodeTexImage'); t.image = tex(f[0], 512 if kind == 'body' else 256); nt.links.new(t.outputs[0], b.inputs['Base Color'])
            if kind == 'opacity': nt.links.new(t.outputs[1], b.inputs['Alpha']); m.surface_render_method = 'DITHERED'
        m.name = kind
    arm.animation_data_create(); arm.animation_data.action = None
    for k, a in acts.items():
        t = arm.animation_data.nla_tracks.new(); t.name = k; s = t.strips.new(k, int(a.frame_range[0]), a)
        if a.slots: s.action_slot = a.slots[0]
        if k == 'parado': s.action_frame_end = min(s.action_frame_end, 150)
    for a in list(bpy.data.actions):
        if a.name not in acts: bpy.data.actions.remove(a)
    for o in list(bpy.data.objects):
        if o not in (arm, me): bpy.data.objects.remove(o)
    bpy.context.scene.render.fps = 30
    f = f'{out}/p_{n}.glb'
    bpy.ops.export_scene.gltf(filepath=f, export_format='GLB', export_image_format='AUTO', export_jpeg_quality=80, export_animation_mode='NLA_TRACKS', export_frame_step=3, export_force_sampling=True, export_optimize_animation_size=True, export_influence_nb=4)
    print('OK', n, len(me.data.polygons), len(arm.data.bones), os.path.getsize(f) // 1024, 'KB')
