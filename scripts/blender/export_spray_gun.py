"""Export the saved spray gun without changing its editable Blender source.
blender --background models/spray-gun.blend --python scripts/blender/export_spray_gun.py

Exports the `SprayGun` empty and everything under it, with modifiers applied, straight to
godot/assets/spray-gun.glb (instanced by godot/scenes/spray_gun.tscn); the preview floor,
lights and camera stay in Blender. Keep the part names Godot looks for: `Cup`, `CupLid`,
`CupStrap`, `PaintBand`, `FinishKnob`, `Trigger`, `AirCap`.
"""
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[2]
root = bpy.data.objects.get('SprayGun')
if root is None:
    raise RuntimeError('Open models/spray-gun.blend before exporting.')
bpy.ops.object.select_all(action='DESELECT')
root.select_set(True)
for child in root.children_recursive:
    child.hide_set(False)
    child.select_set(True)
bpy.context.view_layer.objects.active = root
bpy.ops.export_scene.gltf(filepath=str(ROOT / 'godot/assets/spray-gun.glb'), export_format='GLB', use_selection=True,
    export_apply=True, export_yup=True, export_cameras=False, export_lights=False, export_extras=False)
print('SPRAY_GUN_EXPORTED: godot/assets/spray-gun.glb')
