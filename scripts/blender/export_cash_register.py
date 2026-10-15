"""Export the saved cash register without changing its editable Blender source.
blender --background models/cash-register.blend --python scripts/blender/export_cash_register.py
Then run `python godot/tools/sync_assets.py` to copy the GLB into Godot.

Exports the `CashRegister` empty and everything under it with modifiers applied; the preview
floor, lights and camera stay in Blender.
"""
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[2]
root = bpy.data.objects.get('CashRegister')
if root is None:
    raise RuntimeError('Open models/cash-register.blend before exporting.')
bpy.ops.object.select_all(action='DESELECT')
root.select_set(True)
for child in root.children_recursive:
    child.hide_set(False)
    child.select_set(True)
bpy.context.view_layer.objects.active = root
bpy.ops.export_scene.gltf(filepath=str(ROOT / 'models/cash-register.glb'), export_format='GLB', use_selection=True,
    export_apply=True, export_yup=True, export_cameras=False, export_lights=False, export_extras=False)
print('CASH_REGISTER_EXPORTED: models/cash-register.glb')
