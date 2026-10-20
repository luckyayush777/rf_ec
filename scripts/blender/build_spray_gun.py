"""Build the gravity-feed spray gun for customer resprays: models/spray-gun.blend and
godot/assets/spray-gun.glb (instanced by godot/scenes/spray_gun.tscn).

blender --background --python scripts/blender/build_spray_gun.py

Modelled on references/spraygun_ref.webp: a satin-nickel HVLP gun with a big stainless cup
tilted back on its neck, a knurled retaining ring and brass air cap with horns, a long curved
trigger hung from side arms, a slanted handle with a finger spur and grip ridges, the fluid
needle and fan knobs at the back and an air fitting with a hose barb under the handle. A paint
band round the cup shows the colour the gun is loaded with (tinted in Godot).

Authored in the tool scene's units (the stand shows it at 0.45 scale; 1 unit there is 0.2 m),
nozzle along +X, up +Z, the readable side facing Blender -Y (glTF +Z). Godot finds parts by
name: `Cup`, `CupLid`, `PaintBand` (colour clicks), `FinishKnob` (matte/gloss clicks).
Refuses to overwrite a saved source unless `-- --force` is given; export later edits with
export_spray_gun.py.
"""
from pathlib import Path
import math
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'models/spray-gun.blend'
GLB = ROOT / 'godot/assets/spray-gun.glb'
PREVIEW = ROOT / 'artifacts/spray-gun-preview.png'
args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
if SOURCE.exists() and '--force' not in args:
    raise RuntimeError('models/spray-gun.blend exists. Edit it and run export_spray_gun.py, or pass -- --force.')

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, roughness=.5, metallic=0.0):
    result = bpy.data.materials.new('Gun ' + name)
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
    'satin': ('c7c1b5', .4, .8), 'stainless': ('d6dadc', .2, .9), 'brass': ('c9a04a', .3, .9),
    'dark': ('2a2d30', .6, .2), 'white': ('ecebe5', .45), 'paint': ('c8342c', .25),
}.items()}

root = bpy.data.objects.new('SprayGun', None)
bpy.context.collection.objects.link(root)
root['art_style'] = 'gravity spray gun after references/spraygun_ref.webp'


def finish(obj, name, mat, bevel=0.0, angle=35, smooth=True):
    obj.name = name
    obj.data.name = name
    obj.parent = root
    obj.data.materials.append(mat)
    if bevel > 0:
        modifier = obj.modifiers.new('Rounded edges', 'BEVEL')
        modifier.width = bevel
        modifier.segments = 3
        modifier.limit_method = 'ANGLE'
        modifier.angle_limit = math.radians(angle)
    for polygon in obj.data.polygons:
        polygon.use_smooth = smooth
    normals = obj.modifiers.new('Weighted normals', 'WEIGHTED_NORMAL')
    normals.keep_sharp = True
    return obj


def mesh_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def place(obj, matrix):
    obj.data.transform(matrix)
    return obj


def axis_matrix(origin, axis):
    """Maps local +Z onto `axis` (a unit vector) with the origin at `origin`."""
    rotation = Vector((0, 0, 1)).rotation_difference(Vector(axis).normalized()).to_matrix().to_4x4()
    return Matrix.Translation(Vector(origin)) @ rotation


def lathe(name, profile, mat, matrix, segments=40, bevel=0.0, smooth=True):
    """A solid of revolution about local +Z from (radius, height) points, capped where open."""
    bm = bmesh.new()
    rings = []
    for radius, height in profile:
        if radius <= 1e-4:
            rings.append([bm.verts.new((0, 0, height))])
            continue
        rings.append([bm.verts.new((radius * math.cos(a), radius * math.sin(a), height))
                      for a in (2 * math.pi * i / segments for i in range(segments))])
    for lower, upper in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            if len(lower) == 1 and len(upper) == 1: continue
            if len(lower) == 1: bm.faces.new((lower[0], upper[i], upper[j]))
            elif len(upper) == 1: bm.faces.new((lower[i], upper[0], lower[j]))
            else: bm.faces.new((lower[i], lower[j], upper[j], upper[i]))
    for ring in (rings[0], rings[-1]):
        if len(ring) > 2: bm.faces.new(ring)
    return finish(place(mesh_object(name, bm), matrix), name, mat, bevel, smooth=smooth)


def knurled(name, origin, axis, radius, length, mat, teeth=28, depth=.1):
    """A knurled knob or ring: a fluted cylinder along `axis`, chamfered at both ends."""
    bm = bmesh.new()
    count = teeth * 2
    def ring(r, z):
        return [bm.verts.new(((r if i % 2 == 0 else r * (1 - depth)) * math.cos(2 * math.pi * i / count),
                              (r if i % 2 == 0 else r * (1 - depth)) * math.sin(2 * math.pi * i / count), z)) for i in range(count)]
    rings = [ring(radius * .9, -length / 2), ring(radius, -length / 2 + length * .12), ring(radius, length / 2 - length * .12),
             ring(radius * .9, length / 2)]
    for lower, upper in zip(rings, rings[1:]):
        for i in range(count):
            j = (i + 1) % count
            bm.faces.new((lower[i], lower[j], upper[j], upper[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return finish(place(mesh_object(name, bm), axis_matrix(origin, axis)), name, mat, smooth=False)


def prism(name, profile, width, mat, bevel=.03, y=0.0):
    """A solid with the given (x, z) side profile, `width` across y."""
    bm = bmesh.new()
    near = [bm.verts.new((x, y - width / 2, z)) for x, z in profile]
    far = [bm.verts.new((x, y + width / 2, z)) for x, z in profile]
    bm.faces.new(near)
    bm.faces.new(list(reversed(far)))
    for i in range(len(profile)):
        j = (i + 1) % len(profile)
        bm.faces.new((near[i], near[j], far[j], far[i]))
    return finish(mesh_object(name, bm), name, mat, bevel, angle=40)


def sweep(name, path, width, thickness, mat, bevel=.012, side=Vector((0, 1, 0))):
    """A bar of `width` (along `side`) by `thickness` swept along a polyline."""
    bm = bmesh.new()
    path = [Vector(p) for p in path]
    sections = []
    for index, point in enumerate(path):
        tangent = (path[min(index + 1, len(path) - 1)] - path[max(index - 1, 0)]).normalized()
        normal = side.cross(tangent).normalized()
        sections.append([bm.verts.new(point + side * sx * width / 2 + normal * sy * thickness / 2)
                         for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for lower, upper in zip(sections, sections[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((lower[i], lower[j], upper[j], upper[i]))
    bm.faces.new(sections[0])
    bm.faces.new(list(reversed(sections[-1])))
    return finish(mesh_object(name, bm), name, mat, bevel)


def box(name, at, size, mat, bevel=.02):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, name, mat, bevel)


def rod(name, start, end, radius, mat, sides=16):
    start, end = Vector(start), Vector(end)
    return lathe(name, [(radius, 0), (radius, (end - start).length)], mat, axis_matrix(start, (end - start).normalized()), sides)


X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
AXIS_Z = .25  # height of the gun's barrel axis

# The head: barrel, a yoke where the cup neck rises, and the tail bracket for the knobs.
lathe('Body', [(.0, -.02), (.1, -.02), (.125, .03), (.125, .62), (.14, .66), (.14, .72), (0, .72)], mats['satin'],
      axis_matrix((-.4, 0, AXIS_Z), X), bevel=.01)
box('Yoke', (.18, 0, .36), (.24, .19, .18), mats['satin'], .045)
box('TailBlock', (-.42, 0, .25), (.18, .16, .26), mats['satin'], .04)

# Front: knurled retaining ring, brass air cap and its horns, the fluid tip.
knurled('AirCapRing', (.4, 0, AXIS_Z), X, .17, .15, mats['satin'], teeth=30, depth=.07)
lathe('AirCap', [(.135, 0), (.135, .03), (.12, .07), (.085, .11), (.04, .135), (.0, .14)], mats['brass'],
      axis_matrix((.475, 0, AXIS_Z), X))
box('AirCapHorns', (.6, 0, AXIS_Z), (.1, .045, .2), mats['brass'], .012)
lathe('FluidTip', [(.022, 0), (.022, .05), (.0, .06)], mats['dark'], axis_matrix((.6, 0, AXIS_Z), X), 12)

# The cup neck and nut, then the big stainless cup tilted back, its rolled lid and lid strap.
NECK = Vector((.2, 0, .44))
CUP_AXIS = Vector((-math.sin(math.radians(14)), 0, math.cos(math.radians(14))))
CUP_BASE = NECK + CUP_AXIS * .25
rod('CupNeck', NECK, CUP_BASE, .065, mats['satin'])
lathe('CupNut', [(.1, 0), (.1, .08)], mats['satin'], axis_matrix(NECK + CUP_AXIS * .12, CUP_AXIS), segments=6)
CUP = axis_matrix(CUP_BASE, CUP_AXIS)
CUP_R = .37
CUP_H = 1.0
lathe('Cup', [(.0, 0), (.11, .008), (.21, .045), (.29, .11), (.34, .2), (.365, .31), (CUP_R, .42), (CUP_R, CUP_H - .05),
              (CUP_R + .014, CUP_H - .035), (CUP_R + .014, CUP_H), (.0, CUP_H)], mats['stainless'], CUP, segments=48)
lathe('PaintBand', [(CUP_R + .005, .47), (CUP_R + .008, .48), (CUP_R + .008, .67), (CUP_R + .005, .68)], mats['paint'], CUP, segments=48)
lathe('CupLid', [(CUP_R + .025, 0), (CUP_R + .025, .03), (CUP_R - .005, .05), (.22, .065), (.0, .07)], mats['stainless'],
      CUP @ Matrix.Translation((0, 0, CUP_H - .005)), segments=48)
# The lid's flat strap: bolted at the front of the rim, rising and folding back over the lid.
strap = [CUP @ Vector(p) for p in [(.33, 0, CUP_H + .02), (.4, 0, CUP_H + .1), (.39, 0, CUP_H + .2), (.3, 0, CUP_H + .27),
                                   (.18, 0, CUP_H + .29)]]
sweep('CupStrap', strap, .14, .045, mats['stainless'], bevel=.012)
lathe('StrapBolt', [(.04, 0), (.04, .05), (.0, .065)], mats['satin'], axis_matrix(CUP @ Vector((.4, -.07, CUP_H + .1)), -Y), 12)

# The trigger: two side arms on the yoke and a long curved blade hanging in front of the grip.
for side in (-1, 1):
    box('TriggerArm', (-.03, side * .105, .31), (.42, .025, .1), mats['satin'], .01)
    lathe('TriggerPivot', [(.03, 0), (.03, .025), (.0, .03)], mats['satin'], axis_matrix((.15, side * .118, .31), side * Y), 14)
sweep('Trigger', [(.16, 0, .3), (.2, 0, .18), (.22, 0, .02), (.215, 0, -.14), (.19, 0, -.3), (.16, 0, -.42), (.18, 0, -.5), (.24, 0, -.54)],
      .075, .07, mats['satin'], bevel=.02)

# The grip: slanted back, an index-finger spur in front, ridges down the back.
prism('Handle', [(-.3, .16), (-.18, .13), (-.15, .02), (-.17, -.06), (-.06, -.11), (-.07, -.17), (-.19, -.2), (-.21, -.32),
                 (-.25, -.46), (-.28, -.6), (-.31, -.72), (-.34, -.8), (-.42, -.83), (-.5, -.8), (-.49, -.72), (-.47, -.66),
                 (-.485, -.6), (-.45, -.54), (-.465, -.48), (-.425, -.42), (-.44, -.36), (-.4, -.3), (-.415, -.24),
                 (-.38, -.18), (-.395, -.12), (-.37, -.04), (-.4, .06), (-.45, .14)], .17, mats['satin'], bevel=.035)

# Rear adjusters: the fluid needle knob up top (matte/gloss in play), the fan knob below it.
rod('NeedleRod', (-.5, 0, .32), (-.66, 0, .32), .025, mats['stainless'])
knurled('FinishKnob', (-.71, 0, .32), X, .08, .11, mats['satin'], teeth=20, depth=.12)
rod('FanRod', (-.5, 0, .17), (-.6, 0, .17), .02, mats['stainless'])
knurled('FanKnob', (-.63, 0, .17), X, .055, .07, mats['satin'], teeth=16, depth=.12)
knurled('SideKnob', (.06, -.13, .13), -Y, .055, .06, mats['satin'], teeth=16, depth=.12)
lathe('SideKnobCap', [(.035, 0), (.035, .01), (.0, .02)], mats['white'], axis_matrix((.06, -.16, .13), -Y), 16)

# The air inlet: a hex fitting and a ribbed hose barb out of the bottom of the grip.
DOWN = Vector((-.22, 0, -1)).normalized()
INLET = Vector((-.42, 0, -.8))
lathe('AirFitting', [(.065, 0), (.065, .1)], mats['satin'], axis_matrix(INLET, DOWN), segments=6)
barb = [(.03, .1), (.03, .12)]
for step in range(4):
    base = .12 + step * .045
    barb += [(.042, base + .03), (.03, base + .045)]
barb += [(.03, .32), (.0, .32)]
lathe('HoseBarb', barb, mats['stainless'], axis_matrix(INLET, DOWN), 20)

# Where Godot puts its labels (scene coordinates: x, z, -y).
band_front = CUP @ Vector((0, -(CUP_R + .008), .575))
print('PAINT_BAND_FRONT_GODOT: (%.3f, %.3f, %.3f)' % (band_front.x, band_front.z, -band_front.y))

# Each part's origin at its own centre, so Godot can aim at a part by its position.
bpy.ops.object.select_all(action='DESELECT')
for child in root.children:
    child.select_set(True)
bpy.context.view_layer.objects.active = root.children[0]
bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY', center='BOUNDS')

bpy.ops.object.select_all(action='DESELECT')
root.select_set(True)
for child in root.children_recursive:
    child.select_set(True)
bpy.context.view_layer.objects.active = root
GLB.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(GLB), export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
    export_cameras=False, export_lights=False, export_extras=False)

# A preview stage, kept in the source only, framed like the reference photo.
stage = material('Preview background', 'f2f2f0', .9)
bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, -1.2))
bpy.context.object.name = 'Preview floor'
bpy.context.object.data.materials.append(stage)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.resolution_x = 1000
scene.render.resolution_y = 1000
scene.render.image_settings.file_format = 'PNG'
if scene.world is None:
    scene.world = bpy.data.worlds.new('Preview world')
scene.world.color = (.5, .5, .5)
for name, at, power, size in [('Key', (2, -5, 5), 700, 5), ('Rim', (-4, 4, 4), 400, 4), ('Fill', (-4, -4, 1), 250, 4)]:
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
camera.location = (1.4, -5.6, 1.3)
camera.rotation_euler = (Vector((-.1, 0, .35)) - camera.location).to_track_quat('-Z', 'Y').to_euler()
data.lens = 55
scene.camera = camera
scene.render.filepath = str(PREVIEW)
PREVIEW.parent.mkdir(parents=True, exist_ok=True)
SOURCE.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
bpy.ops.render.render(write_still=True)
print('SPRAY_GUN_BUILT: models/spray-gun.blend, godot/assets/spray-gun.glb')
