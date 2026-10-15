"""Build the retro cash register on the hatch counter: models/cash-register.blend and .glb.

blender --background --python scripts/blender/build_cash_register.py
Then run `python godot/tools/sync_assets.py` to copy the GLB into Godot.

An old brass till in the rounded shop style: a walnut cash drawer on bun feet, a brass body
with a sloped bed of round cream keys (a red one and a tall total bar among them), a pop-up
amount display glazed front and back under an arched crest, and a crank on its right side.
Authored in Godot world units (1 unit = 0.2 m) with the origin at the bottom centre and the
keys facing Blender -Y, which exports as +Z. Refuses to overwrite a saved source unless
`-- --force` is given; export later edits with export_cash_register.py.
"""
from pathlib import Path
import math
import sys
import bpy
import bmesh

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'models/cash-register.blend'
GLB = ROOT / 'models/cash-register.glb'
PREVIEW = ROOT / 'artifacts/cash-register-preview.png'
args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
if SOURCE.exists() and '--force' not in args:
    raise RuntimeError('models/cash-register.blend exists. Edit it and run export_cash_register.py, or pass -- --force.')

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, roughness=.5, metallic=0.0):
    result = bpy.data.materials.new('Register ' + name)
    channels = [int(color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    linear = tuple(c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in channels)
    result.diffuse_color = (*linear, 1)
    result.use_nodes = True
    node = next(n for n in result.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    node.inputs['Base Color'].default_value = (*linear, 1)
    node.inputs['Roughness'].default_value = roughness
    node.inputs['Metallic'].default_value = metallic
    return result


mats = {name: material(name, *values) for name, values in {
    'brass': ('c9a24a', .32, .85), 'old brass': ('9c7a35', .42, .8), 'walnut': ('4a2e1f', .62),
    'cream': ('eddec3', .45), 'rim': ('2b2622', .55), 'red key': ('b5503f', .45),
    'glass': ('22343a', .08, .2), 'card': ('f2ead2', .7), 'ink': ('1f2a2e', .6), 'teal': ('2f6f6c', .4),
}.items()}

root = bpy.data.objects.new('CashRegister', None)
bpy.context.collection.objects.link(root)
root['art_style'] = 'rounded shop prop'


def soften(obj, width, angle=30):
    if width > 0:
        bevel = obj.modifiers.new('Rounded edges', 'BEVEL')
        bevel.width = width
        bevel.segments = 3
        bevel.limit_method = 'ANGLE'
        bevel.angle_limit = math.radians(angle)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    normals = obj.modifiers.new('Weighted normals', 'WEIGHTED_NORMAL')
    normals.keep_sharp = True


def adopt(obj, name, mat, bevel):
    obj.name = name
    obj.data.name = name
    obj.parent = root
    obj.data.materials.append(mat)
    soften(obj, bevel)
    return obj


def box(name, at, size, mat, bevel=.03):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return adopt(obj, name, mat, bevel)


def cylinder(name, at, radius, depth, mat, rotation=(0, 0, 0), bevel=.012, sides=24):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius, depth=depth, location=at, rotation=rotation)
    obj = bpy.context.object
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return adopt(obj, name, mat, bevel)


def sphere(name, at, radius, scale, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=radius, location=at)
    obj = bpy.context.object
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return adopt(obj, name, mat, 0)


def prism(name, profile, width, mat, bevel=.04):
    """A solid with the given (y, z) side profile, `width` across x."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    left = [bm.verts.new((-width / 2, y, z)) for y, z in profile]
    right = [bm.verts.new((width / 2, y, z)) for y, z in profile]
    bm.faces.new(list(reversed(left)))
    bm.faces.new(right)
    count = len(profile)
    for index in range(count):
        following = (index + 1) % count
        bm.faces.new((left[index], left[following], right[following], right[index]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return adopt(obj, name, mat, bevel)


def text(name, body, at, size, rotation, mat):
    bpy.ops.object.text_add(location=at, rotation=rotation)
    obj = bpy.context.object
    obj.data.body = body
    obj.data.size = size
    obj.data.extrude = .006
    obj.data.align_x = 'CENTER'
    obj.data.align_y = 'CENTER'
    bpy.ops.object.convert(target='MESH')
    obj = bpy.context.object
    return adopt(obj, name, mat, 0)


# The cash drawer: walnut on brass bun feet, a brass trim band and a panelled drawer front.
for x in (-1.0, 1.0):
    for y in (-0.88, 0.88):
        sphere('Foot', (x, y, .07), .11, (1, 1, .7), mats['brass'])
box('Drawer', (0, 0, .36), (2.3, 2.1, .5), mats['walnut'], .05)
box('DrawerTrim', (0, 0, .64), (2.38, 2.18, .08), mats['brass'], .025)
box('DrawerFront', (0, -1.06, .36), (1.86, .05, .32), mats['old brass'], .015)
box('DrawerFrontInset', (0, -1.085, .36), (1.6, .02, .2), mats['walnut'], .006)
sphere('DrawerPull', (0, -1.12, .36), .065, (1, .8, 1), mats['brass'])
cylinder('DrawerKeyhole', (.62, -1.1, .36), .035, .03, mats['rim'], rotation=(math.pi / 2, 0, 0), bevel=.004, sides=12)

# The brass body: a sloped key bed rising to the display at the back.
SLOPE_FRONT = (-.96, .9)
SLOPE_BACK = (.3, 1.5)
prism('Body', [(-.98, .68), SLOPE_FRONT, SLOPE_BACK, (.96, 1.5), (.96, .68)], 2.12, mats['brass'], .05)
for x in (-1.075, 1.075):
    prism('SidePanel', [(-.7, .8), (-.7, .95), (.15, 1.37), (.75, 1.37), (.75, .8)], .04, mats['old brass'], .012).location.x = x
box('BedPlate', (0, -.33, 1.2), (1.96, 1.3, .03), mats['teal'], .01).rotation_euler.x = math.atan2(SLOPE_BACK[1] - SLOPE_FRONT[1], SLOPE_BACK[0] - SLOPE_FRONT[0])

# Round keys on the slope, 4 rows of 6, a red no-sale key and a tall total bar on the right.
angle = math.atan2(SLOPE_BACK[1] - SLOPE_FRONT[1], SLOPE_BACK[0] - SLOPE_FRONT[0])
normal = (-math.sin(angle), math.cos(angle))
for row in range(4):
    t = .16 + row * .22
    y = SLOPE_FRONT[0] + (SLOPE_BACK[0] - SLOPE_FRONT[0]) * t
    z = SLOPE_FRONT[1] + (SLOPE_BACK[1] - SLOPE_FRONT[1]) * t
    for column in range(6):
        x = -.82 + column * .27
        lift = .1
        at = (x, y + normal[0] * lift, z + normal[1] * lift)
        cap = mats['red key'] if (row, column) == (3, 5) else mats['cream']
        cylinder('KeyStem', (x, y + normal[0] * .05, z + normal[1] * .05), .035, .1, mats['rim'], rotation=(angle, 0, 0), bevel=.004, sides=10)
        cylinder('KeyRim', at, .1, .035, mats['rim'], rotation=(angle, 0, 0), bevel=.008)
        cylinder('KeyCap', (at[0], at[1] + normal[0] * .025, at[2] + normal[1] * .025), .085, .03, cap, rotation=(angle, 0, 0), bevel=.012)
bar = box('TotalBar', (.86, -.33 + normal[0] * .1, 1.2 + normal[1] * .1), (.16, 1.0, .07), mats['cream'], .03)
bar.rotation_euler.x = angle

# The pop-up amount display, read from both sides: an amount card in a dark window frame on
# each face, a brass sill under it, and an arched crest with a finial on top.
box('DisplayHousing', (0, .62, 1.84), (1.5, .62, .7), mats['brass'], .05)
for side, face in ((-1, .31), (1, .93)):
    box('DisplayWindow', (0, face + side * .005, 1.86), (1.22, .02, .46), mats['glass'], .01)
    box('DisplayCard', (0, face + side * .02, 1.86), (1.1, .02, .34), mats['card'], .01)
    box('DisplaySill', (0, face + side * .02, 1.6), (1.3, .05, .06), mats['old brass'], .015)
    text('DisplayAmount', '$ 4.20', (0, face + side * .035, 1.86), .26, (math.pi / 2, 0, 0 if side < 0 else math.pi), mats['ink'])
cylinder('Crest', (0, .62, 2.19), .5, .1, mats['brass'], rotation=(math.pi / 2, 0, 0), bevel=.02, sides=40)
cylinder('CrestInset', (0, .62, 2.19), .38, .12, mats['old brass'], rotation=(math.pi / 2, 0, 0), bevel=.01, sides=40)
sphere('Finial', (0, .62, 2.74), .08, (1, 1, 1.15), mats['brass'])
box('CrestSign', (0, .62, 2.36), (.62, .14, .14), mats['teal'], .02)
for side, y in ((-1, .54), (1, .7)):
    text('CrestText', 'BENCH', (0, y, 2.36), .1, (math.pi / 2, 0, 0 if side < 0 else math.pi), mats['card'])

# The crank on the right side.
cylinder('CrankHub', (1.13, .2, 1.05), .17, .08, mats['old brass'], rotation=(0, math.pi / 2, 0), bevel=.015)
arm = box('CrankArm', (1.2, .2, .85), (.05, .08, .46), mats['brass'], .02)
cylinder('CrankKnob', (1.3, .2, .66), .06, .24, mats['walnut'], rotation=(0, math.pi / 2, 0), bevel=.02)

bpy.ops.object.select_all(action='DESELECT')
root.select_set(True)
for child in root.children_recursive:
    child.select_set(True)
bpy.context.view_layer.objects.active = root
bpy.ops.export_scene.gltf(filepath=str(GLB), export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
    export_cameras=False, export_lights=False, export_extras=False)

# A preview stage, kept in the source only.
stage = material('Preview background', '34464c', .9)
bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
bpy.context.object.name = 'Preview floor'
bpy.context.object.data.materials.append(stage)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.resolution_x = 1200
scene.render.resolution_y = 900
scene.render.image_settings.file_format = 'PNG'
if scene.world is None:
    scene.world = bpy.data.worlds.new('Preview world')
scene.world.color = (.12, .12, .12)
for name, at, power, size in [('Key', (-4, -5, 7), 900, 5), ('Rim', (4, 4, 6), 600, 4), ('Fill', (3, -5, 3), 250, 4)]:
    data = bpy.data.lights.new(name, 'AREA')
    data.energy = power
    data.size = size
    light = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(light)
    light.location = at
    light.rotation_euler = (-light.location).to_track_quat('-Z', 'Y').to_euler()
data = bpy.data.cameras.new('Preview camera')
camera = bpy.data.objects.new('Preview camera', data)
bpy.context.collection.objects.link(camera)
camera.location = (3.6, -5.2, 3.6)
from mathutils import Vector
camera.rotation_euler = (Vector((0, 0, 1.25)) - camera.location).to_track_quat('-Z', 'Y').to_euler()
data.lens = 50
scene.camera = camera
scene.render.filepath = str(PREVIEW)
PREVIEW.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
bpy.ops.render.render(write_still=True)
print('CASH_REGISTER_BUILT: models/cash-register.blend, models/cash-register.glb')
