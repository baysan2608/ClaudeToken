# Mantaflow: a burst of burning gas thrown along +X from a small hand-sized inflow, no other fuel. OpenVDB/uni cache.
import bpy, manta_fix, sys, os, time, math, glob
out=sys.argv[sys.argv.index('--')+1]; res=int(sys.argv[sys.argv.index('--')+2]); frames=int(sys.argv[sys.argv.index('--')+3]); kind=sys.argv[sys.argv.index('--')+4]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene; sc.frame_start=1; sc.frame_end=frames; sc.render.fps=30
if kind=='jet': size=(4.0,1.7,1.9); c=(1.85,0,0.35)
elif kind=='stand': size=(1.0,1.0,2.0); c=(0,0,0.9)
else: size=(1.6,1.6,2.4); c=(0,0,1.0)
bpy.ops.mesh.primitive_cube_add(size=1,location=c); d=bpy.context.object; d.scale=size
bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
m=d.modifiers.new('F','FLUID'); m.fluid_type='DOMAIN'; s=m.domain_settings
s.domain_type='GAS'; s.resolution_max=res; s.cache_type='ALL'; s.cache_directory=out
s.cache_frame_start=1; s.cache_frame_end=frames
s.use_adaptive_timesteps=True; s.cfl_condition=4; s.timesteps_max=6; s.timesteps_min=2
s.vorticity=0.25 if kind!='steam' else 0.1
s.burning_rate=1.1 if kind=='jet' else 0.9; s.flame_smoke=1.2; s.flame_vorticity=0.6; s.flame_ignition=1.2; s.flame_max_temp=2.2
s.alpha=0.4; s.beta=1.6
s.use_noise=False
s.cache_data_format='UNI'
for a in ('left','right','front','back','top','bottom'): setattr(s,'use_collision_border_'+a, False)
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.13 if kind=='jet' else 0.2,location=(0,0,0) if kind!='steam' else (0,0,0.05)); f=bpy.context.object
fm=f.modifiers.new('F','FLUID'); fm.fluid_type='FLOW'; fs=fm.flow_settings
fs.flow_type='FIRE' if kind!='steam' else 'SMOKE'; fs.flow_behavior='INFLOW'; fs.fuel_amount=1.6 if kind=='jet' else 1.0; fs.temperature=1.5
fs.surface_distance=1.0
if kind=='jet':
    fs.use_initial_velocity=True; fs.velocity_coord=(13.0,0,0.4); fs.velocity_random=2.5
    tex=bpy.data.textures.new('n','CLOUDS'); tex.noise_scale=0.10
    fs.use_texture=True; fs.noise_texture=tex; fs.texture_map_type='AUTO'; fs.texture_size=1.0
    fs.texture_offset=0; fs.keyframe_insert('texture_offset',frame=1); fs.texture_offset=6; fs.keyframe_insert('texture_offset',frame=frames)
    # the hand sweeps a little
    for fr,on in ((1,True),(8,True),(9,False)):
        fs.use_inflow=on; fs.keyframe_insert('use_inflow',frame=fr)
elif kind=='steam':
    fs.density=1.0; fs.temperature=2.0; fs.use_initial_velocity=True; fs.velocity_coord=(0,0,1.4); fs.velocity_random=1.5
    for fr,on in ((1,True),(8,True),(9,False)):
        fs.use_inflow=on; fs.keyframe_insert('use_inflow',frame=fr)
bpy.context.view_layer.objects.active=d
for o in bpy.context.selected_objects: o.select_set(False)
d.select_set(True)
t=time.time()
r=bpy.ops.fluid.bake_all()
print('BAKE',r,round(time.time()-t,1),'s')
print(sorted(os.listdir(out)), len(glob.glob(out+'/data/*')))
