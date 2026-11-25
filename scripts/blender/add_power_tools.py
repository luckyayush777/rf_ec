"""Add the electric screwdriver and the magnetic screw plate to the saved tool kit.

Run once on models/tool-kit.blend; it refuses a source that already has them. Later edits use
the saved source and export_tool_kit.py like the other tools.

  blender --background models/tool-kit.blend --python scripts/blender/add_power_tools.py

Godot axes map to Blender as (x, y, z) -> (x, -z, y). The electric screwdriver lies along +X
with its bit at +X, like the screwdriver (after references/electric_screwdriver_ref.webp: a
red-and-charcoal two-tone grip, a knurled chrome collar and a long chrome shaft), plus a power
button and charge light. The plate is square, its four bits pointing down (Godot -Y) on the
fan's screw pattern (1.86 apart in card units), each in a magnet collar, under a D handle.
"""
from pathlib import Path
import math
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
NAMES = ['ElectricScrewdriver', 'ScrewPlate']
for name in NAMES:
    if name in bpy.data.objects:
        raise RuntimeError(name + ' already exists. Edit/export the saved source instead.')

def material(name, color, roughness=.5, metallic=0):
    existing = bpy.data.materials.get(name)
    if existing: return existing
    result = bpy.data.materials.new(name)
    channels = [int(color[i:i+2], 16) / 255 for i in (0, 2, 4)]
    linear = tuple(c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in channels)
    result.diffuse_color = (*linear, 1)
    result.use_nodes = True
    node = next(n for n in result.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    node.inputs['Base Color'].default_value = (*linear, 1)
    node.inputs['Roughness'].default_value = roughness
    node.inputs['Metallic'].default_value = metallic
    return result

mats = {
    'rubber': material('Kit rubber', '293b42', .73),
    'ivory': material('Kit ivory', 'eddec3', .48),
    'steel': material('Kit steel', 'aabcc4', .28, .8),
    'chrome': material('Kit chrome', 'd7dee2', .14, .95),
    'red': material('Kit power red', 'c9382e', .45),
    'grey': material('Kit soft grey', '8d9497', .7),
    'led': material('Kit charge green', '5fd17a', .3),
    'plate': material('Kit plate yellow', 'e0ae3a', .42),
    'magnet': material('Kit magnet red', 'b8322b', .38, .1),
}

def g(x, y, z):
    """A Godot-space point in Blender space."""
    return Vector((x, -z, y))

def soften(obj, width, smooth=True):
    if width > 0:
        bevel = obj.modifiers.new('Rounded edge highlights', 'BEVEL')
        bevel.width = width
        bevel.segments = 3
        bevel.limit_method = 'ANGLE'
        bevel.angle_limit = math.radians(28)
    for polygon in obj.data.polygons: polygon.use_smooth = smooth
    normals = obj.modifiers.new('Weighted highlight normals', 'WEIGHTED_NORMAL')
    normals.keep_sharp = True

def finish(obj, tool, name, mat, bevel, parent):
    obj.name = tool + '__' + name
    obj.data.name = obj.name
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    obj.parent = parent
    soften(obj, bevel)
    return obj

def root(name, at):
    node = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(node)
    node['art_style'] = 'rounded tool kit'
    node.location = at
    return node

def cylinder_x(tool, name, x0, x1, radius, mat, parent, bevel=.01, vertices=32, radius_end=None):
    """A round section along Godot +X from x0 to x1 (a cone when radius_end differs)."""
    length = x1 - x0
    if radius_end is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=length, location=g((x0 + x1) / 2, 0, 0), rotation=(0, math.pi / 2, 0))
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=radius_end, depth=length, location=g((x0 + x1) / 2, 0, 0), rotation=(0, math.pi / 2, 0))
    return finish(bpy.context.object, tool, name, mat, bevel, parent)

def box(tool, name, center, size, mat, parent, bevel=.02):
    bpy.ops.mesh.primitive_cube_add(size=1, location=g(*center))
    obj = bpy.context.object
    obj.scale = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, tool, name, mat, bevel, parent)

def cylinder_y(tool, name, center, radius, height, mat, parent, bevel=.01, vertices=32, radius_end=None):
    """A round section standing along Godot Y (a cone narrowing downward when radius_end is set)."""
    if radius_end is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=height, location=g(*center))
    else:
        # radius at the top, radius_end at the bottom.
        bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius_end, radius2=radius, depth=height, location=g(*center))
    return finish(bpy.context.object, tool, name, mat, bevel, parent)

# --- Electric screwdriver -------------------------------------------------------------------
T = 'ElectricScrewdriver'
driver = root(T, Vector((0, -9, 0)))
# The grip: a charcoal core with red overmould panels each side and a soft grey butt, like the
# reference's two-tone handle, a touch fatter than the screwdriver's to hold the battery.
grip = cylinder_x(T, 'Grip', -1.16, -0.2, 0.215, mats['rubber'], driver, bevel=.05, radius_end=0.19)
grip.scale.z = 1.08
for side in (-1, 1):
    panel = box(T, 'GripPanel%d' % (0 if side < 0 else 1), (-0.66, 0.0, side * 0.175), (0.78, 0.3, 0.09), mats['red'], driver, bevel=.04)
cylinder_x(T, 'EndCap', -1.25, -1.13, 0.2, mats['grey'], driver, bevel=.04)
cylinder_x(T, 'Nose', -0.22, -0.08, 0.17, mats['grey'], driver, bevel=.025, radius_end=0.13)
# The power button on top near the front, and the charge light behind it.
box(T, 'Button', (-0.42, 0.215, 0.0), (0.2, 0.07, 0.11), mats['red'], driver, bevel=.025)
box(T, 'ChargeLight', (-0.72, 0.205, 0.0), (0.16, 0.04, 0.05), mats['led'], driver, bevel=.012)
# The knurled chrome collar, its dark ring, then the long chrome shaft to a hex bit holder.
cylinder_x(T, 'Collar', -0.08, 0.08, 0.125, mats['chrome'], driver, bevel=.015, vertices=24)
cylinder_x(T, 'CollarRing', 0.08, 0.13, 0.11, mats['rubber'], driver, bevel=.01)
cylinder_x(T, 'Shaft', 0.13, 1.02, 0.05, mats['chrome'], driver, bevel=0)
cylinder_x(T, 'BitHolder', 1.0, 1.12, 0.065, mats['chrome'], driver, bevel=.008, vertices=6)
cylinder_x(T, 'Bit', 1.12, 1.2, 0.04, mats['steel'], driver, bevel=0, vertices=6)
tip = cylinder_x(T, 'Tip', 1.2, 1.33, 0.045, mats['steel'], driver, bevel=.004, vertices=4, radius_end=0.008)
# A cross point: the four-sided cone turned about its own axis.
tip.data.transform(Matrix.Rotation(math.pi / 4, 4, 'Z'))

# --- Magnetic screw plate ------------------------------------------------------------------
T = 'ScrewPlate'
plate_root = root(T, Vector((0, -12, 0)))
PITCH = 0.93
# A square frame with a round window over the fan, so the rotor shows through.
plate = box(T, 'Plate', (0, 0, 0), (2.3, 0.14, 2.3), mats['plate'], plate_root, bevel=.05)
# The cutter goes where the plate is (under its preview-offset root), not at the origin.
bpy.context.view_layer.update()
bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.72, depth=0.6, location=plate.matrix_world.translation)
window = bpy.context.object
cut = plate.modifiers.new('Fan window', 'BOOLEAN')
cut.object = window
cut.operation = 'DIFFERENCE'
plate.modifiers.move(len(plate.modifiers) - 1, 0)
bpy.ops.object.select_all(action='DESELECT')
plate.select_set(True)
bpy.context.view_layer.objects.active = plate
with bpy.context.temp_override(object=plate, active_object=plate, selected_objects=[plate]):
    bpy.ops.object.modifier_apply(modifier='Fan window')
bpy.data.objects.remove(window, do_unlink=True)
for polygon in plate.data.polygons: polygon.use_smooth = True
# A rubber D handle across the top.
for side in (-1, 1):
    box(T, 'HandlePost%d' % (0 if side < 0 else 1), (side * 0.62, 0.2, 0), (0.16, 0.28, 0.24), mats['rubber'], plate_root, bevel=.05)
box(T, 'Handle', (0, 0.38, 0), (1.44, 0.14, 0.26), mats['rubber'], plate_root, bevel=.06)
box(T, 'HandleBadge', (0, 0.455, 0), (0.42, 0.02, 0.16), mats['ivory'], plate_root, bevel=.008)
# Four magnet collars under the corners, each holding a spinning bit (origin on its axis).
index = 0
for x in (-PITCH, PITCH):
    for z in (PITCH, -PITCH):
        index += 1
        cylinder_y(T, 'Magnet%d' % index, (x, -0.15, z), 0.17, 0.16, mats['magnet'], plate_root, bevel=.02)
        cylinder_y(T, 'MagnetFace%d' % index, (x, -0.245, z), 0.15, 0.03, mats['chrome'], plate_root, bevel=.008)
        cylinder_y(T, 'Bit%d' % index, (x, -0.34, z), 0.05, 0.16, mats['steel'], plate_root, bevel=0, vertices=6)
        tip = cylinder_y(T, 'Tip%d' % index, (x, -0.47, z), 0.045, 0.1, mats['steel'], plate_root, bevel=.004, vertices=4, radius_end=0.008)
        tip.data.transform(Matrix.Rotation(math.pi / 4, 4, 'Z'))

bpy.ops.wm.save_mainfile()
print('POWER_TOOLS_ADDED')
