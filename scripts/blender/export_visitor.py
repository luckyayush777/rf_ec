"""Export the saved visitor kit without changing its editable Blender source.
blender --background models/visitor.blend --python scripts/blender/export_visitor.py
Then run `python godot/tools/sync_assets.py` to copy the GLB into Godot.

Every mesh of the kit (head, bodies, hairdos, beard, lashes, faces) is exported skinned to the
one rig; Godot shows the pieces that make up each person. Every action is exported as its own
animation. Sampling bakes the IK and copy-rotation constraints into plain bone keys, and only
deform bones (the body and the `carry` bone parcels ride on) are exported, so the IK helpers
stay in Blender.
"""
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[2]
ACTIONS = ['walk_carry', 'walk_empty', 'idle_carry', 'idle', 'hand_over', 'walk_upright', 'walk_carry_upright',
           'idle_upright', 'idle_carry_upright', 'take_back', 'child_walk', 'wave']
rig = bpy.data.objects.get('VisitorRig')
if rig is None or 'Head' not in bpy.data.objects:
    raise RuntimeError('Open models/visitor.blend before exporting.')
for name in ACTIONS:
    if name not in bpy.data.actions:
        raise RuntimeError('The visitor is missing its %s action.' % name)
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
for obj in rig.children:
    if obj.type == 'MESH':
        obj.hide_set(False)
        obj.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=str(ROOT / 'models/visitor.glb'), export_format='GLB',
    use_selection=True, export_yup=True, export_normals=True, export_vertex_color='NONE',
    export_cameras=False, export_lights=False, export_extras=False, export_skins=True,
    export_def_bones=True, export_animations=True, export_animation_mode='ACTIONS',
    export_force_sampling=True, export_frame_step=1, export_optimize_animation_size=False,
    export_reset_pose_bones=True, export_anim_slide_to_zero=True)
print('VISITOR_EXPORTED: models/visitor.glb')
