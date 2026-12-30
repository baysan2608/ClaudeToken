"""Wakes the solver up by one tiny bake through Blender; afterwards its plugins accept grids made from Python."""
import bpy, manta_fix, tempfile, os
def warm():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.frame_end=1
    bpy.ops.mesh.primitive_cube_add(size=2); d=bpy.context.object
    m=d.modifiers.new('F','FLUID'); m.fluid_type='DOMAIN'; s=m.domain_settings; s.resolution_max=16; s.cache_type='ALL'; s.cache_directory=tempfile.mkdtemp(); s.cache_frame_end=1
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.3); f=bpy.context.object; f.modifiers.new('F','FLUID').fluid_type='FLOW'
    bpy.context.view_layer.objects.active=d
    print(bpy.ops.fluid.bake_all())
warm()
