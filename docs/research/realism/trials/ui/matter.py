import bpy, math, sys, os
OUT=sys.argv[-1]; os.makedirs(OUT,exist_ok=True)
def N(t,ty,**k):
    n=t.nodes.new(ty)
    for a,b in k.items():
        if a.startswith('i_'): n.inputs[a[2:].replace('_',' ')].default_value=b
        else: setattr(n,a,b)
    return n
def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.samples=96; s.cycles.use_denoising=False
    try: s.cycles.use_denoising=True
    except: pass
    s.render.threads_mode='FIXED'; s.render.threads=2
    s.render.resolution_x=s.render.resolution_y=320; s.render.film_transparent=True
    s.view_settings.view_transform='AgX'; s.view_settings.look='AgX - Medium High Contrast'
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True
    w.node_tree.nodes['Background'].inputs[0].default_value=(0.35,0.42,0.55,1); w.node_tree.nodes['Background'].inputs[1].default_value=0.5
    c=bpy.data.cameras.new('c'); c.type='ORTHO'; c.ortho_scale=2.0; o=bpy.data.objects.new('c',c); s.collection.objects.link(o); o.location=(0,0,6); s.camera=o
    for loc,e,sz,col in [((-3,3,4),420,1.2,(1,.88,.7)),((3.5,-2,2.5),90,2,(.6,.75,1))]:
        l=bpy.data.lights.new('l','AREA'); l.energy=e; l.size=sz; l.color=col; lo=bpy.data.objects.new('l',l); s.collection.objects.link(lo); lo.location=loc
        lo.rotation_euler=(-__import__('mathutils').Vector(loc)).to_track_quat('-Z','Y').to_euler()
    return s
def dome(h=0.45,sub=7,flat=False):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=256,ring_count=192,radius=0.97); o=bpy.context.object; o.scale=(1,1,h); bpy.ops.object.shade_smooth(); return o
def mat(o):
    m=bpy.data.materials.new('m'); m.use_nodes=True; o.data.materials.append(m); t=m.node_tree; t.nodes.clear(); out=N(t,'ShaderNodeOutputMaterial'); m.displacement_method='BOTH'; return t,out
for el in ['earth','water','fire','air']:
    s=setup(); L=None
    if el=='earth':
        o=dome(0.5); t,out=mat(o); l=t.links.new
        co=N(t,'ShaderNodeTexCoord'); v=N(t,'ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); v.inputs['Scale'].default_value=1.7
        nz=N(t,'ShaderNodeTexNoise'); nz.inputs['Scale'].default_value=3; nz.inputs['Detail'].default_value=10; nz.inputs['Roughness'].default_value=0.65
        mx=N(t,'ShaderNodeMixRGB'); mx.inputs[0].default_value=0.12; l(co.outputs['Object'],mx.inputs[1]); l(nz.outputs['Color'],mx.inputs[2]); l(mx.outputs[0],v.inputs['Vector']); l(co.outputs['Object'],nz.inputs['Vector'])
        r=N(t,'ShaderNodeMapRange'); r.inputs[2].default_value=0.09; l(v.outputs['Distance'],r.inputs[0])
        a=N(t,'ShaderNodeMath',operation='MULTIPLY_ADD'); l(nz.outputs['Fac'],a.inputs[0]); a.inputs[1].default_value=0.9; l(r.outputs[0],a.inputs[2])
        d=N(t,'ShaderNodeDisplacement'); d.inputs['Scale'].default_value=0.13; d.inputs['Midlevel'].default_value=1.4; l(a.outputs[0],d.inputs['Height']); l(d.outputs[0],out.inputs['Displacement'])
        cr=N(t,'ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].position=.35; e[0].color=(.10,.055,.025,1); e[1].position=.7; e[1].color=(.62,.38,.16,1); l(nz.outputs['Fac'],cr.inputs[0])
        m2=N(t,'ShaderNodeMixRGB',blend_type='MULTIPLY'); m2.inputs[0].default_value=0.9; l(cr.outputs[0],m2.inputs[1]); l(r.outputs[0],m2.inputs[2])
        b=N(t,'ShaderNodeBsdfPrincipled'); b.inputs['Roughness'].default_value=0.85; l(m2.outputs[0],b.inputs['Base Color']); l(b.outputs[0],out.inputs['Surface'])
        md=o.modifiers.new('s','SUBSURF'); md.levels=md.render_levels=1
    elif el=='water':
        o=dome(0.5); t,out=mat(o); l=t.links.new
        g=N(t,'ShaderNodeBsdfGlass'); g.inputs['IOR'].default_value=1.33; g.inputs['Roughness'].default_value=0.0; g.inputs['Color'].default_value=(.55,.88,1,1)
        co=N(t,'ShaderNodeTexCoord'); wv=N(t,'ShaderNodeTexWave',wave_type='RINGS'); wv.inputs['Scale'].default_value=1.1; wv.inputs['Distortion'].default_value=5; wv.inputs['Detail'].default_value=1.5
        l(co.outputs['Object'],wv.inputs['Vector']); bp=N(t,'ShaderNodeBump'); bp.inputs['Strength'].default_value=.55; bp.inputs['Distance'].default_value=.12; l(wv.outputs['Fac'],bp.inputs['Height']); l(bp.outputs[0],g.inputs['Normal']); l(g.outputs[0],out.inputs['Surface'])
        bpy.ops.mesh.primitive_circle_add(vertices=128,radius=.96,fill_type='NGON',location=(0,0,-.5)); f=bpy.context.object; t,out=mat(f); l=t.links.new
        co=N(t,'ShaderNodeTexCoord'); v=N(t,'ShaderNodeTexVoronoi',feature='SMOOTH_F1'); v.inputs['Scale'].default_value=3.2; l(co.outputs['Object'],v.inputs['Vector'])
        cr=N(t,'ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].position=.25; e[0].color=(.01,.09,.16,1); e[1].position=.75; e[1].color=(.10,.62,.80,1); l(v.outputs['Distance'],cr.inputs[0])
        em=N(t,'ShaderNodeEmission'); em.inputs['Strength'].default_value=1.0; l(cr.outputs[0],em.inputs[0]); l(em.outputs[0],out.inputs['Surface'])
    elif el=='fire':
        o=dome(0.5); t,out=mat(o); l=t.links.new
        co=N(t,'ShaderNodeTexCoord'); nz=N(t,'ShaderNodeTexNoise'); nz.inputs['Scale'].default_value=2.4; nz.inputs['Detail'].default_value=9; l(co.outputs['Object'],nz.inputs['Vector'])
        mx=N(t,'ShaderNodeMixRGB'); mx.inputs[0].default_value=0.3; l(co.outputs['Object'],mx.inputs[1]); l(nz.outputs['Color'],mx.inputs[2])
        v=N(t,'ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); v.inputs['Scale'].default_value=2.1; l(mx.outputs[0],v.inputs['Vector'])
        r=N(t,'ShaderNodeMapRange'); r.inputs[2].default_value=.16; l(v.outputs['Distance'],r.inputs[0])
        d=N(t,'ShaderNodeDisplacement'); d.inputs['Scale'].default_value=.11; d.inputs['Midlevel'].default_value=1.0; l(r.outputs[0],d.inputs['Height']); l(d.outputs[0],out.inputs['Displacement'])
        cr=N(t,'ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].position=0; e[0].color=(1,.42,.06,1); e[1].position=.62; e[1].color=(0,0,0,1); q=cr.color_ramp.elements.new(.3); q.color=(.75,.07,.004,1); l(r.outputs[0],cr.inputs[0])
        b=N(t,'ShaderNodeBsdfPrincipled'); b.inputs['Roughness'].default_value=.8; b.inputs['Base Color'].default_value=(.035,.025,.022,1); l(cr.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=9; l(b.outputs[0],out.inputs['Surface'])
        md=o.modifiers.new('s','SUBSURF'); md.levels=md.render_levels=1
    else:
        o=dome(0.5); t,out=mat(o); l=t.links.new
        co=N(t,'ShaderNodeTexCoord')
        # a slow spiral of mist inside smoked glass
        sx=N(t,'ShaderNodeSeparateXYZ'); l(co.outputs['Object'],sx.inputs[0])
        ln=N(t,'ShaderNodeVectorMath',operation='LENGTH'); l(co.outputs['Object'],ln.inputs[0])
        rot=N(t,'ShaderNodeVectorRotate',rotation_type='Z_AXIS'); l(co.outputs['Object'],rot.inputs['Vector']); mu=N(t,'ShaderNodeMath',operation='MULTIPLY'); l(ln.outputs['Value'],mu.inputs[0]); mu.inputs[1].default_value=3.6; l(mu.outputs[0],rot.inputs['Angle'])
        mp=N(t,'ShaderNodeMapping'); mp.inputs['Scale'].default_value=(.8,3.2,.8); l(rot.outputs[0],mp.inputs[0])
        nz=N(t,'ShaderNodeTexNoise'); nz.inputs['Scale'].default_value=1.7; nz.inputs['Detail'].default_value=8; nz.inputs['Roughness'].default_value=.55; l(mp.outputs[0],nz.inputs['Vector'])
        cr=N(t,'ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].position=.40; e[0].color=(.035,.06,.058,1); e[1].position=.68; e[1].color=(.80,.95,.88,1); l(nz.outputs['Fac'],cr.inputs[0])
        b=N(t,'ShaderNodeBsdfPrincipled'); b.inputs['Roughness'].default_value=.6; b.inputs['Coat Weight'].default_value=1; b.inputs['Coat Roughness'].default_value=.04; l(cr.outputs[0],b.inputs['Base Color']); l(cr.outputs[0],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=.12; l(b.outputs[0],out.inputs['Surface'])
    s.render.filepath=f'{OUT}/{el}.png'; bpy.ops.render.render(write_still=True)
