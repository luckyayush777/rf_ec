"""Build the low-poly visitors: the neighbourhood customers who carry their cards up to the
delivery hatch and come back to collect them. One small rig drives a kit of flat-shaded,
skinned meshes that Godot mixes into individual visitors and families:

  Head                     head, ears, nose, eyes and neck (always shown)
  Body_M, Body_F           two builds: broad shoulders, or a narrower waist and wider hips
  Hair_<style>             short, buzz, bald, long, bob, ponytail, bun, curly, spiky
  Beard, Lashes            optional
  Face_<mood>              sad, happy, neutral, grumpy: brows, mouth and blush
  SchoolKit                child's hoodie and backpack

and twelve actions:

  walk_carry, idle_carry        sad, with the parcel in both hands, shoulders dropped (loop)
  walk_empty, idle              sad, empty-handed (loop)
  hand_over                     lean in, set the parcel on the outer ledge, push it, let go, sigh
  walk_upright, idle_upright    upright and hopeful, empty-handed (loop)
  walk_carry_upright, idle_carry_upright   upright, carrying (loop)
  take_back                     lean in, lift a parcel off the ledge, straighten up
  child_walk, wave              child's brisk walk and happy greeting

Walk cycles are in place: Godot moves the visitor at WALK_SPEED. Legs and the carrying arms use
IK while authoring; the glTF export samples the evaluated pose, so Godot gets plain bone keys.

  blender --background --factory-startup --python scripts/blender/build_visitor.py -- --force

Writes models/visitor.blend. It refuses to overwrite an existing file unless `--force` is given,
which discards manual edits. Export with scripts/blender/export_visitor.py.
Metres, Blender Z up, the visitor faces -Y (Godot +Z) and their left is +X.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'models/visitor.blend'
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
if SOURCE.exists() and '--force' not in ARGS:
    raise SystemExit('models/visitor.blend exists. Edit it directly, or pass -- --force to rebuild (discards manual edits).')

FPS = 24
# Shared with godot/scripts/visitor.gd: walking speed, cycle length and the ledge timings.
WALK_SPEED = 0.95          # m/s
CYCLE = 24                 # frames per walk cycle (two steps)
DUTY = 0.6                 # share of the cycle each foot is planted
STANCE = WALK_SPEED * CYCLE / FPS * DUTY
LIFT = 0.06                # a shuffle: the feet barely clear the lawn
RELEASE_FRAME = 30         # hand_over lets go of the parcel
HAND_OVER_FRAMES = 60
GRAB_FRAME = 20            # take_back closes its hands on the parcel
TAKE_BACK_FRAMES = 48
# The outer ledge relative to the visitor's feet when they stand at the hatch: Godot stands them
# 2 cm above the lawn (halfway up the stepping stones) and the ledge top is 0.9 m above the lawn.
LEDGE_REACH = 0.52
LEDGE_HEIGHT = 0.88
# The parcel (delivery_box.gd box_size x 0.2 m): its bottom centre while carried.
BOX = (0.44, 0.14, 0.26)
CARRY = Vector((0.0, -0.31, 0.93))
STYLES = ['short', 'buzz', 'bald', 'long', 'bob', 'ponytail', 'bun', 'curly', 'spiky']
MOODS = ['sad', 'happy', 'neutral', 'grumpy']

# --- scene ------------------------------------------------------------------------------------

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = FPS
scene.frame_start = 0


def linear(hex_colour):
    channels = [int(hex_colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels)


def material(name, hex_colour, roughness=0.8):
    result = bpy.data.materials.new(name)
    colour = linear(hex_colour)
    result.diffuse_color = (*colour, 1.0)
    if result.node_tree is None:
        result.use_nodes = True
    bsdf = next(n for n in result.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs['Base Color'].default_value = (*colour, 1.0)
    bsdf.inputs['Roughness'].default_value = roughness
    return result


# Godot recolours Skin, Lid (eyelids, a shade darker than the skin), Hair (also brows and beard),
# Shirt, Pants and Shoes per person; the face keeps the rest.
MATERIALS = {name: material(name, colour) for name, colour in [
    ('Skin', 'e0ac8a'), ('Lid', 'c99878'), ('Hair', '4a3426'), ('Shirt', '6f8fb0'), ('Pants', '3d4352'),
    ('Shoes', '2b2724'), ('Eye', '211929'), ('Glint', 'fff9ed'), ('Mouth', '612e35'), ('Blush', 'e8857a'),
    ('Trim', 'ffe9bb'), ('Canvas', '226375'), ('Patch', 'f4a238'), ('Iris', '70412a')]}
MATERIAL_NAMES = list(MATERIALS)

# --- rig --------------------------------------------------------------------------------------

# name: (head, tail, parent, deform). Mirrored .R bones are generated from .L.
BONES = {
    'root': ((0, 0, 0), (0, 0, 0.15), None, True),
    'hips': ((0, 0, 0.92), (0, 0, 1.04), 'root', True),
    'spine': ((0, 0, 1.04), (0, 0, 1.22), 'hips', True),
    'chest': ((0, 0, 1.22), (0, 0, 1.42), 'spine', True),
    'neck': ((0, 0, 1.42), (0, 0.004, 1.47), 'chest', True),
    'head': ((0, 0.004, 1.47), (0, 0.004, 1.80), 'neck', True),
    # Upright controls, animated after the baked action in Godot. Local Y is up.
    'eye.L': ((0.045, -0.14, 1.625), (0.045, -0.14, 1.65), 'head', True),
    'brow.L': ((0.049, -0.13, 1.68), (0.049, -0.13, 1.71), 'head', True),
    'lip.L': ((0.032, -0.13, 1.56), (0.032, -0.13, 1.58), 'head', True),
    'smile': ((0, -0.14, 1.56), (0, -0.14, 1.58), 'head', True),
    'shoulder.L': ((0.03, 0, 1.40), (0.18, 0, 1.385), 'chest', True),
    'upper_arm.L': ((0.198, 0, 1.375), (0.224, 0.012, 1.115), 'shoulder.L', True),
    'forearm.L': ((0.224, 0.012, 1.115), (0.244, -0.008, 0.875), 'upper_arm.L', True),
    'hand.L': ((0.244, -0.008, 0.875), (0.25, -0.016, 0.775), 'forearm.L', True),
    'thigh.L': ((0.095, 0, 0.92), (0.095, -0.014, 0.50), 'hips', True),
    'shin.L': ((0.095, -0.014, 0.50), (0.095, 0, 0.085), 'thigh.L', True),
    'foot.L': ((0.095, 0, 0.085), (0.095, -0.13, 0.03), 'shin.L', True),
    # The parcel rides on this bone: Godot reads its head as the parcel's bottom centre.
    'carry': (tuple(CARRY), tuple(CARRY + Vector((0, 0, 0.1))), 'root', True),
    # Authoring helpers, not exported.
    'foot_ik.L': ((0.095, 0, 0.085), (0.095, -0.13, 0.03), 'root', False),
    'knee_pole.L': ((0.095, -0.7, 0.5), (0.095, -0.7, 0.6), 'root', False),
    'hand_ik.L': ((0.252, CARRY.y + 0.05, CARRY.z + 0.085), (0.252, CARRY.y - 0.01, CARRY.z + 0.06), 'carry', False),
    'elbow_pole.L': ((0.55, 0.45, 1.05), (0.55, 0.45, 1.15), 'chest', False),
}
for name in [n for n in BONES if n.endswith('.L')]:
    head, tail, parent, deform = BONES[name]
    mirror = lambda p: (-p[0], p[1], p[2])
    BONES[name[:-2] + '.R'] = (mirror(head), mirror(tail), parent[:-2] + '.R' if parent.endswith('.L') else parent, deform)

rig_data = bpy.data.armatures.new('VisitorRig')
rig = bpy.data.objects.new('VisitorRig', rig_data)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for name, (head, tail, parent, deform) in BONES.items():
    bone = rig_data.edit_bones.new(name)
    bone.head, bone.tail, bone.roll, bone.use_deform = head, tail, 0.0, deform
for name, (head, tail, parent, deform) in BONES.items():
    if parent:
        rig_data.edit_bones[name].parent = rig_data.edit_bones[parent]
bpy.ops.object.mode_set(mode='OBJECT')
REST = {bone.name: bone.matrix_local.copy() for bone in rig_data.bones}

# --- mesh kit ---------------------------------------------------------------------------------


def frame_for(axis):
    axis = axis.normalized()
    reference = Vector((1, 0, 0)) if abs(axis.x) < 0.9 else Vector((0, 1, 0))
    u = (reference - axis * axis.dot(reference)).normalized()
    return u, axis.cross(u)


class Piece:
    """One mesh object of the kit: rigidly skinned, each vertex following one bone."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.layer = self.bm.verts.layers.deform.verify()
        self.groups = []

    def vert(self, co, group):
        if group not in self.groups:
            self.groups.append(group)
        v = self.bm.verts.new(co)
        v[self.layer][self.groups.index(group)] = 1.0
        return v

    def face(self, verts, mat):
        f = self.bm.faces.new(verts)
        f.material_index = MATERIAL_NAMES.index(mat)
        f.smooth = False
        return f

    def loft(self, rings, mat, sides=8, caps=(True, True), phase=0.0, arc=None):
        """rings: (centre, radius_u, radius_w, group), each ring facing along the loft. `arc`
        (degrees, from +X toward +Y = back) makes an open sheet instead of a closed tube."""
        built = []
        centres = [Vector(r[0]) for r in rings]
        if arc:
            angles = [math.radians(arc[0] + (arc[1] - arc[0]) * s / sides) for s in range(sides + 1)]
        else:
            angles = [math.tau * (s + phase) / sides for s in range(sides)]
        for i, (centre, a, b, group) in enumerate(rings):
            ahead = centres[min(i + 1, len(rings) - 1)] - centres[max(i - 1, 0)]
            u, w = frame_for(ahead)
            # An open sheet keeps its angles in world terms whichever way the loft runs.
            if arc and w.y < 0:
                w = -w
            built.append([self.vert(Vector(centre) + u * a * math.cos(t) + w * b * math.sin(t), group) for t in angles])
        count = len(angles)
        for lower, upper in zip(built, built[1:]):
            for s in range(count if not arc else count - 1):
                n = (s + 1) % count
                self.face([lower[s], lower[n], upper[n], upper[s]], mat)
        if not arc:
            if caps[0]:
                self.face(list(reversed(built[0])), mat)
            if caps[1]:
                self.face(built[-1], mat)

    def ellipsoid(self, centre, radii, mat, group, segments=8, rings=6, rotation=None, keep=None, shape=None):
        """A low-poly UV ellipsoid. `shape(local)` may reshape points; `keep(world)` drops faces."""
        rotation = rotation or Matrix.Identity(3)
        centre = Vector(centre)
        shape = shape or (lambda local: local)

        def point(theta, phi):
            return centre + rotation @ shape(Vector((radii[0] * math.sin(theta) * math.cos(phi),
                                                     radii[1] * math.sin(theta) * math.sin(phi), radii[2] * math.cos(theta))))

        grid = [[point(math.pi * r / rings, math.tau * s / segments) for s in range(segments)] for r in range(1, rings)]
        top = centre + rotation @ shape(Vector((0, 0, radii[2])))
        bottom = centre + rotation @ shape(Vector((0, 0, -radii[2])))
        cache = {}

        def v(co):
            key = tuple(round(c, 6) for c in co)
            if key not in cache:
                cache[key] = self.vert(co, group)
            return cache[key]

        def add(points):
            if keep is None or keep(sum(points, Vector()) / len(points)):
                self.face([v(p) for p in points], mat)

        for s in range(segments):
            n = (s + 1) % segments
            add([top, grid[0][n], grid[0][s]])
            for r in range(rings - 2):
                add([grid[r][s], grid[r][n], grid[r + 1][n], grid[r + 1][s]])
            add([bottom, grid[-1][s], grid[-1][n]])

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for mat in MATERIALS.values():
            mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
        scene.collection.objects.link(obj)
        for group in self.groups:
            obj.vertex_groups.new(name=group)
        obj.parent = rig
        obj.modifiers.new('Rig', 'ARMATURE').object = rig
        return obj


def rot(x=0.0, y=0.0, z=0.0):
    return Euler((math.radians(x), math.radians(y), math.radians(z)), 'XYZ').to_quaternion()


def tilt(degrees):
    return Matrix.Rotation(math.radians(degrees), 3, 'Y')


# Head: a big soft egg, narrower at the chin, so the face reads from across the shop.
HEAD = Vector((0, -0.004, 1.625))
HEAD_R = (0.136, 0.142, 0.158)


def chin(local):
    below = max(0.0, -local.z / HEAD_R[2])
    return Vector((local.x * (1 - 0.2 * below), local.y * (1 - 0.08 * below), local.z))


def face_y(x, z, proud=0.0):
    """Front surface of the head at (x, z), `proud` metres out from it."""
    below = max(0.0, -(z - HEAD.z) / HEAD_R[2])
    rx = HEAD_R[0] * (1 - 0.2 * below)
    ry = HEAD_R[1] * (1 - 0.08 * below)
    inside = 1 - (x / rx) ** 2 - ((z - HEAD.z) / HEAD_R[2]) ** 2
    return HEAD.y - ry * math.sqrt(max(inside, 0.0)) - proud


def on_face(u, v):
    """A point on the face from head-relative coordinates (fractions of the head radii)."""
    return HEAD.x + u * HEAD_R[0], HEAD.z + v * HEAD_R[2]


def rel(c):
    """A world point in head-relative coordinates (fractions of the head radii)."""
    return Vector(((c.x - HEAD.x) / HEAD_R[0], (c.y - HEAD.y) / HEAD_R[1], (c.z - HEAD.z) / HEAD_R[2]))


head = Piece('Head')
head.ellipsoid(HEAD, HEAD_R, 'Skin', 'head', segments=22, rings=15, shape=chin)
for side in (1, -1):
    head.ellipsoid((0.134 * side, 0.006, HEAD.z - 0.012), (0.02, 0.03, 0.042), 'Skin', 'head', segments=6, rings=4)
    ex, ez = on_face(0.33 * side, 0.0)
    eye = 'eye.L' if side > 0 else 'eye.R'
    head.ellipsoid((0.143 * side, -0.014, HEAD.z - 0.012), (0.011, 0.01, 0.023), 'Lid', 'head')
    y = face_y(ex, ez, 0.003)
    head.ellipsoid((ex, y, ez), (0.022, 0.011, 0.029), 'Eye', eye, segments=12, rings=8)
    head.ellipsoid((ex, y - 0.008, ez - 0.006), (0.016, 0.005, 0.018), 'Iris', eye)
    head.ellipsoid((ex, y - 0.012, ez + 0.003), (0.014, 0.004, 0.019), 'Eye', eye)
    head.ellipsoid((ex - 0.006, y - 0.016, ez + 0.011), (0.0065, 0.003, 0.007), 'Glint', eye)
    head.ellipsoid((ex + 0.007, y - 0.014, ez - 0.008), (0.003, 0.002, 0.003), 'Glint', eye)
nx, nz = on_face(0.0, -0.17)
head.ellipsoid((nx, face_y(nx, nz, 0.007), nz), (0.015, 0.015, 0.02), 'Skin', 'head', segments=7, rings=4)
head.loft([((0, 0.0, 1.40), 0.055, 0.052, 'neck'), ((0, 0.006, 1.49), 0.050, 0.048, 'neck')], 'Skin', sides=7, caps=(False, False))
head.build()

# --- faces ------------------------------------------------------------------------------------

MOUTH_Z = 1.56


def expression(mood, width, cheeks=False):
    """Keep the corners separate so the same mouth can smile, fall and open in speech."""
    piece = Piece('Face_' + mood)
    for side in (1, -1):
        bx, bz = on_face(0.36 * side, 0.29)
        piece.ellipsoid((bx, face_y(bx, bz, 0.009), bz), (0.031, 0.008, 0.008), 'Hair',
                        'brow.L' if side > 0 else 'brow.R', segments=10, rings=5)
        if cheeks:
            cx, cz = on_face(0.55 * side, -0.3)
            piece.ellipsoid((cx, face_y(cx, cz, 0.001), cz), (0.024, 0.006, 0.015), 'Blush', 'head', segments=7, rings=3)
    points = []
    for i in range(15):
        x = width * (i / 7 - 1)
        group = 'lip.R' if i < 7 else 'lip.L' if i > 7 else 'smile'
        points.append((Vector((x, face_y(x, MOUTH_Z, 0.009), MOUTH_Z)), 0.004, 0.003 if i in (0, 14) else 0.005, group))
    piece.loft(points, 'Mouth', sides=8)
    # Blend the control weights along a parabola so moving the corners bends a smooth arc.
    for vertex in piece.bm.verts:
        weights = vertex[piece.layer]
        for group in ('lip.L', 'lip.R'):
            index = piece.groups.index(group)
            if index in weights:
                weight = min(1, (vertex.co.x / width) ** 2)
                weights[index] = weight
                weights[piece.groups.index('smile')] = 1 - weight
    piece.build()


expression('sad', 0.029)
expression('happy', 0.038, cheeks=True)
expression('neutral', 0.025)
expression('grumpy', 0.028)

lashes = Piece('Lashes')
for side in (1, -1):
    ex, ez = on_face(0.33 * side, 0.0)
    for k, (dx, dz, angle) in enumerate(((0.019, 0.013, 35), (0.024, 0.006, 55))):
        x, z = ex + dx * side, ez + dz
        lashes.ellipsoid((x, face_y(x, z, 0.01), z), (0.008, 0.0028, 0.0032), 'Eye', 'eye.L' if side > 0 else 'eye.R', segments=5, rings=3,
                         rotation=tilt(-angle * side))
lashes.build()

# --- bodies -----------------------------------------------------------------------------------


def body(name, fem):
    piece = Piece(name)
    if fem:
        torso = [((0, 0.0, 0.89), 0.168, 0.114, 'hips'), ((0, 0.0, 0.98), 0.174, 0.120, 'hips'),
                 ((0, -0.004, 1.10), 0.146, 0.106, 'spine'), ((0, -0.006, 1.22), 0.158, 0.120, 'chest'),
                 ((0, 0.004, 1.33), 0.160, 0.104, 'chest'), ((0, 0.008, 1.40), 0.136, 0.086, 'chest'),
                 ((0, 0.008, 1.445), 0.066, 0.058, 'chest')]
        pelvis = [((0, 0.0, 0.80), 0.166, 0.106, 'hips'), ((0, 0.0, 0.93), 0.162, 0.108, 'hips')]
        limb, hand = 0.92, 0.9
    else:
        torso = [((0, 0.0, 0.89), 0.158, 0.112, 'hips'), ((0, 0.0, 0.98), 0.166, 0.118, 'hips'),
                 ((0, -0.008, 1.10), 0.166, 0.116, 'spine'), ((0, 0.0, 1.24), 0.176, 0.114, 'chest'),
                 ((0, 0.004, 1.34), 0.184, 0.108, 'chest'), ((0, 0.008, 1.41), 0.150, 0.090, 'chest'),
                 ((0, 0.008, 1.445), 0.070, 0.060, 'chest')]
        pelvis = [((0, 0.0, 0.80), 0.158, 0.104, 'hips'), ((0, 0.0, 0.93), 0.155, 0.106, 'hips')]
        limb, hand = 1.0, 1.0
    piece.loft(torso, 'Shirt', sides=14, caps=(True, False))
    # Ribbed collar, contrasting hem and a little enamel sun pin.
    piece.loft([((0, 0, z), a, b, 'chest') for z, a, b in
                [(1.416, .106, .09), (1.446, .099, .081), (1.462, .075, .068)]], 'Trim', sides=14)
    piece.loft([((0, 0, z), .176, .123, 'hips') for z in (.89, .923)], 'Pants', sides=14)
    piece.ellipsoid((.092, -.108, 1.296), (.029, .012, .029), 'Trim', 'chest')
    piece.ellipsoid((.092, -.118, 1.296), (.02, .007, .02), 'Patch', 'chest')
    hand *= 1.24
    piece.loft(pelvis, 'Pants', sides=10)
    for side in (1, -1):
        s = '.L' if side > 0 else '.R'
        x = 0.095 * side
        hip = 1.04 if fem else 1.0
        piece.loft([((x, 0.0, 0.90), 0.088 * hip, 0.088, 'thigh' + s), ((x, -0.006, 0.70), 0.080 * limb, 0.080 * limb, 'thigh' + s),
                    ((x, -0.012, 0.53), 0.070 * limb, 0.070 * limb, 'thigh' + s), ((x, -0.012, 0.47), 0.066 * limb, 0.066 * limb, 'shin' + s),
                    ((x, -0.005, 0.25), 0.060 * limb, 0.060 * limb, 'shin' + s), ((x, 0.0, 0.105), 0.064 * limb, 0.064 * limb, 'shin' + s)],
                   'Pants', sides=7)
        # Shoe: lofted heel to toe, flat underneath.
        piece.loft([((x, 0.07, 0.045), 0.048 * limb, 0.045, 'foot' + s), ((x, 0.02, 0.05), 0.058 * limb, 0.05, 'foot' + s),
                    ((x, -0.08, 0.04), 0.058 * limb, 0.04, 'foot' + s), ((x, -0.15, 0.03), 0.044 * limb, 0.03, 'foot' + s),
                    ((x, -0.178, 0.026), 0.024, 0.018, 'foot' + s)], 'Shoes', sides=7, phase=0.5)
        # Sleeves, then mitten hands with a thumb.
        piece.ellipsoid((.188 * side, 0, 1.353), (.084, .081, .079), 'Shirt', 'upper_arm' + s, segments=10)
        piece.loft([((.243 * side, -.008, z), .054 * limb, .054 * limb, 'forearm' + s)
                    for z in (.871, .914)], 'Trim', sides=10)
        piece.loft([((x, y, .018), a, .017, 'foot' + s) for y, a in
                    [(.07, .048), (.02, .062), (-.093, .064), (-.166, .042)]], 'Trim', sides=8)
        piece.loft([((0.192 * side, 0.0, 1.39), 0.066 * limb, 0.064 * limb, 'upper_arm' + s),
                    ((0.210 * side, 0.004, 1.25), 0.058 * limb, 0.058 * limb, 'upper_arm' + s),
                    ((0.221 * side, 0.010, 1.14), 0.053 * limb, 0.053 * limb, 'upper_arm' + s),
                    ((0.227 * side, 0.010, 1.095), 0.051 * limb, 0.051 * limb, 'forearm' + s),
                    ((0.239 * side, -0.003, 0.945), 0.045 * limb, 0.045 * limb, 'forearm' + s),
                    ((0.244 * side, -0.008, 0.883), 0.049 * limb, 0.049 * limb, 'forearm' + s)], 'Shirt', sides=7)
        piece.ellipsoid((0.248 * side, -0.014, 0.827), (0.026 * hand, 0.046 * hand, 0.060 * hand), 'Skin', 'hand' + s, segments=7, rings=5)
        piece.ellipsoid((0.236 * side, -0.052, 0.848), (0.016 * hand, 0.018 * hand, 0.028 * hand), 'Skin', 'hand' + s, segments=5, rings=4)
    piece.build()


body('Body_M', fem=False)
body('Body_F', fem=True)

# The child shares the skeleton, with a wider hoodie, high collar and school bag.
kit = Piece('SchoolKit')
kit.ellipsoid((0, .134, 1.175), (.182, .106, .238), 'Canvas', 'chest', segments=12)
kit.ellipsoid((0, .2, 1.104), (.142, .07, .112), 'Patch', 'chest')
kit.ellipsoid((0, .06, 1.37), (.19, .15, .108), 'Shirt', 'chest')
kit.loft([((0, 0, z), a, b, 'chest') for z, a, b in
          [(1.05, .183, .126), (1.29, .192, .138), (1.39, .17, .124), (1.45, .11, .106)]], 'Shirt', sides=14)
for side in (-1, 1):
    kit.loft([((side * x, y, z), .024, .017, 'chest') for x, y, z in
              [(.14, .106, 1.3), (.138, 0, 1.424), (.124, -.103, 1.35),
               (.105, -.13, 1.22), (.148, -.089, 1.09)]], 'Canvas')
    kit.ellipsoid((.104 * side, -.142, 1.22), (.025, .009, .023), 'Patch', 'chest')
    kit.ellipsoid((.03 * side, -.142, 1.33), (.006, .006, .059), 'Trim', 'chest')
kit.build()

# --- hair -------------------------------------------------------------------------------------


def tufts(local, strength=1.0):
    """Clumps around the crown and a fuller back, so a cap reads as hair."""
    around = math.atan2(local.y, local.x)
    up = local.z / HEAD_R[2]
    bump = 0.055 * math.sin(around * 7 + 0.5) * math.cos(up * 3.5) + 0.03 * math.sin(around * 3 - 1.0)
    fuller = 0.05 * max(0.0, local.y / HEAD_R[1]) * (1 - abs(up))
    return local * (1 + (bump + fuller) * strength)


def curls(local):
    around = math.atan2(local.y, local.x)
    up = local.z / (HEAD_R[2] * 1.22)
    return local * (1 + 0.075 * math.sin(around * 9 + 0.3) * math.sin(up * 6 + 0.8) + 0.04 * math.cos(around * 5))


def hairline(r):
    return r.z > 0.5 or (r.y > -0.3 and r.z > 0.12) or (r.y > 0.2 and r.z > -0.5)


def cap(piece, scale=(1.08, 1.08, 1.0), lift=0.03, back=0.012, keep=hairline, shape=tufts, segments=14):
    piece.ellipsoid(HEAD + Vector((0, back, lift)), (HEAD_R[0] * scale[0], HEAD_R[1] * scale[1], HEAD_R[2] * scale[2]), 'Hair', 'head',
                    segments=segments, rings=9, keep=lambda c: keep(rel(c)), shape=shape)


def bangs(piece, z=1.735, width=0.11):
    piece.ellipsoid((0.0, face_y(0.0, z, -0.016), z), (width, 0.032, 0.03), 'Hair', 'head', segments=10, rings=4, shape=lambda l: tufts(l, 0.5))


def hair(style):
    piece = Piece('Hair_' + style)
    if style == 'short':
        cap(piece)
        for i in range(5):
            piece.ellipsoid(((i - 2) * .043, -.112 + .01 * abs(i - 2), 1.74 + .009 * i),
                            (.049, .044, .052), 'Hair', 'head', rotation=tilt(-22))
    elif style == 'buzz':
        cap(piece, scale=(1.03, 1.03, 1.02), lift=0.008, back=0.004, shape=None,
            keep=lambda r: r.z > 0.45 or (r.y > -0.25 and r.z > 0.05) or (r.y > 0.25 and r.z > -0.45))
    elif style == 'bald':
        # A horseshoe of hair round the back and over the ears.
        cap(piece, scale=(1.05, 1.05, 1.02), lift=0.0, back=0.006, shape=lambda l: tufts(l, 0.6),
            keep=lambda r: -0.45 < r.z < 0.25 and r.y > -0.1)
    elif style == 'long':
        cap(piece)
        # Falls past the jaw down the back, framing the face; the lower part follows the chest.
        piece.loft([((0, 0.012, HEAD.z + 0.07), 0.150, 0.156, 'head'), ((0, 0.02, HEAD.z - 0.04), 0.154, 0.150, 'head'),
                    ((0, 0.04, HEAD.z - 0.13), 0.146, 0.13, 'head'), ((0, 0.10, 1.40), 0.15, 0.05, 'chest'),
                    ((0, 0.11, 1.29), 0.13, 0.038, 'chest')], 'Hair', sides=12, arc=(-25, 205))
    elif style == 'bob':
        cap(piece)
        piece.loft([((0, 0.012, HEAD.z + 0.05), 0.150, 0.156, 'head'), ((0, 0.016, HEAD.z - 0.06), 0.160, 0.160, 'head'),
                    ((0, 0.016, HEAD.z - 0.118), 0.156, 0.152, 'head')], 'Hair', sides=12, arc=(-32, 212))
        bangs(piece)
    elif style == 'ponytail':
        cap(piece, scale=(1.06, 1.06, 1.0), shape=lambda l: tufts(l, 0.35))
        piece.ellipsoid((0, HEAD.y + 0.152, HEAD.z + 0.01), (0.03, 0.02, 0.03), 'Hair', 'head', segments=6, rings=4)
        piece.loft([((0, 0.16, HEAD.z + 0.0), 0.032, 0.032, 'head'), ((0, 0.18, 1.57), 0.037, 0.034, 'head'),
                    ((0, 0.172, 1.50), 0.03, 0.028, 'head'), ((0, 0.158, 1.43), 0.022, 0.02, 'chest'),
                    ((0, 0.148, 1.37), 0.008, 0.008, 'chest')], 'Hair', sides=7)
    elif style == 'bun':
        cap(piece, scale=(1.06, 1.06, 1.0), shape=lambda l: tufts(l, 0.35))
        piece.ellipsoid((0, HEAD.y + 0.06, HEAD.z + 0.165), (0.062, 0.058, 0.052), 'Hair', 'head', segments=9, rings=6,
                        shape=lambda l: l * (1 + 0.08 * math.sin(math.atan2(l.y, l.x) * 5)))
    elif style == 'curly':
        piece.ellipsoid(HEAD + Vector((0, 0.02, 0.045)), (HEAD_R[0] * 1.32, HEAD_R[1] * 1.3, HEAD_R[2] * 1.22), 'Hair', 'head',
                        segments=16, rings=11, shape=curls,
                        keep=lambda c: (lambda r: r.z > 0.42 or (r.y > -0.35 and r.z > -0.1) or (r.y > 0.1 and r.z > -0.6))(rel(c)))
    elif style == 'spiky':
        cap(piece, scale=(1.05, 1.05, 1.0), shape=None)
        for around, up in ((-90, 70), (-50, 55), (-130, 55), (-20, 35), (-160, 35), (90, 60), (40, 45), (140, 45), (-90, 40)):
            a, e = math.radians(around), math.radians(up)
            out = Vector((math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e)))
            base = HEAD + Vector((0, 0.012, 0.03)) + Vector((out.x * HEAD_R[0], out.y * HEAD_R[1], out.z * HEAD_R[2])) * 0.98
            point = (out + Vector((0, 0.35, 0.6))).normalized()
            piece.loft([(base, 0.032, 0.032, 'head'), (base + point * 0.045, 0.018, 0.018, 'head'),
                        (base + point * 0.085, 0.002, 0.002, 'head')], 'Hair', sides=5)
    piece.build()


for style in STYLES:
    hair(style)

beard = Piece('Beard')
beard.ellipsoid(HEAD, (HEAD_R[0] * 1.05, HEAD_R[1] * 1.06, HEAD_R[2] * 1.03), 'Hair', 'head', segments=14, rings=9,
                shape=lambda l: tufts(chin(l), 0.4),
                # Chin and jaw below the mouth corners, and sideburns by the ears; the cheeks stay bare.
                keep=lambda c: (lambda r: r.y < 0.3 and (r.z < -0.66 or (abs(r.x) > 0.62 and r.y > -0.62 and r.z < 0.08) or
                                                         (abs(r.x) > 0.34 and r.z < -0.46)))(rel(c)))
beard.ellipsoid((0, face_y(0, 1.571, 0.004), 1.571), (0.034, 0.008, 0.0075), 'Hair', 'head', segments=8, rings=3,
                shape=lambda l: Vector((l.x, l.y, l.z - 0.12 * abs(l.x))))
beard.build()

# --- IK ---------------------------------------------------------------------------------------

pose = rig.pose.bones
for bone in pose:
    bone.rotation_mode = 'QUATERNION'


def ik(bone, target, pole):
    constraint = pose[bone].constraints.new('IK')
    constraint.name = 'IK'
    constraint.target, constraint.subtarget = rig, target
    constraint.pole_target, constraint.pole_subtarget = rig, pole
    constraint.chain_count = 2
    return constraint


def solve_pole(constraint, upper, lower, target, nudge):
    """Picks the pole angle that bends the chain toward its pole, measured with the target nudged
    by `nudge` (armature axes) so the chain is clearly bent."""
    pose[target].location = REST[target].to_3x3().inverted() @ nudge
    best = None
    for step in range(-180, 180, 3):
        constraint.pole_angle = math.radians(step)
        bpy.context.view_layer.update()
        start, joint, end = pose[upper].head, pose[lower].head, pose[lower].tail
        pole = pose[constraint.pole_subtarget].head
        normal = (end - start).cross(pole - start).normalized()
        middle = (start + end) * 0.5
        error = abs((joint - start).dot(normal)) + (0 if (joint - middle).dot(pole - middle) > 0 else 1)
        if best is None or error < best[0]:
            best = (error, step)
    constraint.pole_angle = math.radians(best[1])
    pose[target].location = (0, 0, 0)
    bpy.context.view_layer.update()


for s in ('.L', '.R'):
    leg = ik('shin' + s, 'foot_ik' + s, 'knee_pole' + s)
    solve_pole(leg, 'thigh' + s, 'shin' + s, 'foot_ik' + s, Vector((0, -0.05, 0.2)))
    flat = pose['foot' + s].constraints.new('COPY_ROTATION')
    flat.target, flat.subtarget = rig, 'foot_ik' + s
    arm = ik('forearm' + s, 'hand_ik' + s, 'elbow_pole' + s)
    solve_pole(arm, 'upper_arm' + s, 'forearm' + s, 'hand_ik' + s, Vector((0, 0.0, 0.05)))

# --- animation --------------------------------------------------------------------------------

CONTROLLED = ['hips', 'spine', 'chest', 'neck', 'head', 'carry'] + [n + s for s in ('.L', '.R') for n in
              ('shoulder', 'upper_arm', 'forearm', 'hand', 'foot_ik')]
# `slump` for the two postures: shoulders dropped and back curved, or upright and hopeful.
SAD, UPRIGHT = 1.0, -0.35


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def curve(keys, frame):
    """Eased interpolation through (frame, value) keys; values may be floats or Vectors."""
    if frame <= keys[0][0]:
        return keys[0][1]
    for (f0, v0), (f1, v1) in zip(keys, keys[1:]):
        if frame <= f1:
            t = smooth((frame - f0) / (f1 - f0))
            return v0 + (v1 - v0) * t
    return keys[-1][1]


def apply(frame, values, arm_ik):
    """values: bone -> (rotation in armature axes, location offset in armature axes)."""
    for name in CONTROLLED:
        rotation, offset = values.get(name, (Quaternion(), Vector()))
        rest = REST[name].to_quaternion()
        pose[name].rotation_quaternion = rest.inverted() @ rotation @ rest
        pose[name].location = REST[name].to_3x3().inverted() @ Vector(offset)
        pose[name].keyframe_insert('rotation_quaternion', frame=frame)
        pose[name].keyframe_insert('location', frame=frame)
    for s in ('.L', '.R'):
        pose['forearm' + s].constraints['IK'].influence = arm_ik
        pose['forearm' + s].constraints['IK'].keyframe_insert('influence', frame=frame)


def posture(values, slump=SAD, breath=0.0, look=0.0):
    """slump 1: shoulders dropped and rolled forward, back curved, head hung; negative: chest up,
    shoulders back. `look` lifts the head (deg)."""
    values['spine'] = (rot(5 * slump + breath * 0.5), Vector())
    values['chest'] = (rot(7 * slump - breath * 1.5), Vector())
    values['neck'] = (rot(2 * slump), Vector())
    values['head'] = (rot(7 * slump - look), Vector())
    drop = 13 * slump - breath * 2.0
    values['shoulder.L'] = (rot(0, drop, -11 * slump), Vector())
    values['shoulder.R'] = (rot(0, -drop, 11 * slump), Vector())


def hanging_arms(values, swing=0.0, sway=0.0):
    """Limp arms; `swing` (deg) takes the left arm back and the right forward."""
    for s, sign in (('.L', 1), ('.R', -1)):
        angle = swing * sign
        values['upper_arm' + s] = (rot(angle - 2, -3 * sign * sway), Vector())
        values['forearm' + s] = (rot(-10 - max(0.0, -angle) * 0.6), Vector())
        values['hand' + s] = (rot(-4), Vector())


def foot(phase, lift=LIFT):
    """Foot target offset and pitch over one cycle; phase 0 is heel strike at the front."""
    half = STANCE / 2
    if phase < DUTY:
        s = phase / DUTY
        y, z = -half + STANCE * s, 0.0
        pitch = 10 * smooth((s - 0.8) / 0.2)          # heel peels up before toe-off
    else:
        s = (phase - DUTY) / (1 - DUTY)
        y, z = half - STANCE * smooth(s), lift * math.sin(math.pi * s)
        pitch = 10 * (1 - smooth(s / 0.5)) - 6 * smooth((s - 0.6) / 0.4)
    # Pivot on the toe while it points down, on the heel while it points up.
    if pitch > 0:
        z += 0.13 * math.sin(math.radians(pitch))
        y -= 0.13 * (1 - math.cos(math.radians(pitch)))
    else:
        z += 0.06 * math.sin(math.radians(-pitch))
    return Vector((0, y, z)), rot(pitch)


def walk(frame, carrying, slump=SAD):
    p = (frame % CYCLE) / CYCLE
    upright = slump < 0
    values = {}
    drop, bounce = (-0.04, 0.016) if upright else (-0.045, 0.012)
    bob = drop - bounce * math.cos(4 * math.pi * p)
    sway = 0.024 * math.sin(math.tau * (p - 0.05))
    values['hips'] = (rot(0, 0, -5 * math.cos(math.tau * p)), Vector((sway, 0.0, bob)))
    posture(values, slump=slump, look=4.0 if upright else 0.0)
    nod = 2.0 * math.sin(4 * math.pi * p + 0.6)
    values['head'] = (values['head'][0] @ rot(nod, 1.8 * math.sin(math.tau * p), 2 * math.cos(math.tau * p)), Vector())
    # A little counter-twist through the chest.
    values['chest'] = (values['chest'][0] @ rot(0, 0, (5 if carrying else 9) * math.cos(math.tau * p)), Vector())
    for s, offset in (('.L', 0.0), ('.R', 0.5)):
        location, pitch = foot((p + offset) % 1.0, LIFT * (1.4 if upright else 1.0))
        values['foot_ik' + s] = (pitch, location)
    if carrying:
        values['carry'] = (Quaternion(), Vector((sway * 0.5, 0.0, (bob - drop) * 0.9 + 0.004 * math.sin(4 * math.pi * p))))
        hanging_arms(values)
    else:
        hanging_arms(values, swing=(17 if upright else 9) * math.cos(math.tau * p))
    return values


def idle(frame, carrying, slump=SAD, length=48):
    breath = math.sin(math.tau * frame / length)
    values = {'hips': (rot(0, 1.2 * breath, 0), Vector((.017 * breath, 0, -0.014 + 0.004 * breath)))}
    # Sad with a parcel they look up and in through the window; empty-handed, back down.
    look = 4.0 if slump < 0 else 7.0 if carrying else 0.0
    posture(values, slump=slump, breath=breath, look=look)
    values['head'] = (values['head'][0] @ rot(0, -2 * breath, 3 * breath), Vector())
    if carrying:
        values['carry'] = (Quaternion(), Vector((0, 0, 0.004 * breath)))
    hanging_arms(values, sway=1.0)
    return values


def hand_over(frame):
    values = {}
    lean = curve([(0, 0.0), (16, 16.0), (30, 18.0), (40, 9.0), (50, 0.0)], frame)
    dip = curve([(0, -0.012), (16, -0.035), (30, -0.035), (44, -0.012)], frame)
    back = curve([(0, 0.0), (16, 0.04), (30, 0.045), (44, 0.0)], frame)
    # Sigh: the chest lifts once the parcel is gone, then everything sinks.
    breath = curve([(0, 0.0), (42, 0.0), (47, 1.6), (56, -0.6), (60, -0.4)], frame)
    look = curve([(0, 7.0), (12, -6.0), (30, -8.0), (42, 4.0), (48, 8.0), (56, -2.0)], frame)
    values['hips'] = (Quaternion(), Vector((0, back, dip)))
    posture(values, slump=SAD, breath=breath, look=look)
    values['spine'] = (values['spine'][0] @ rot(lean * 0.55), Vector())
    values['chest'] = (values['chest'][0] @ rot(lean * 0.45), Vector())
    ledge = Vector((0, -LEDGE_REACH, LEDGE_HEIGHT))
    target = curve([(0, CARRY), (16, ledge + Vector((0, 0.07, 0.05))), (22, ledge + Vector((0, 0.07, 0.0))),
                    (RELEASE_FRAME, ledge)], frame)
    values['carry'] = (Quaternion(), target - CARRY)
    hanging_arms(values, swing=curve([(30, -8.0), (44, 0.0)], frame), sway=1.0)
    arm_ik = curve([(RELEASE_FRAME, 1.0), (RELEASE_FRAME + 10, 0.0)], frame)
    return values, arm_ik


def take_back(frame):
    values = {}
    lean = curve([(0, 0.0), (14, 15.0), (GRAB_FRAME + 2, 16.0), (34, 6.0), (44, 0.0)], frame)
    dip = curve([(0, -0.012), (14, -0.035), (GRAB_FRAME + 2, -0.035), (38, -0.012)], frame)
    back = curve([(0, 0.0), (14, 0.04), (GRAB_FRAME + 2, 0.04), (38, 0.0)], frame)
    look = curve([(0, 4.0), (14, -8.0), (24, -6.0), (40, 6.0), (48, 4.0)], frame)
    values['hips'] = (Quaternion(), Vector((0, back, dip)))
    posture(values, slump=UPRIGHT, look=look)
    values['spine'] = (values['spine'][0] @ rot(lean * 0.55), Vector())
    values['chest'] = (values['chest'][0] @ rot(lean * 0.45), Vector())
    # The hands find the parcel on the ledge, close on it, lift it and draw it in.
    ledge = Vector((0, -LEDGE_REACH, LEDGE_HEIGHT))
    target = curve([(0, ledge), (GRAB_FRAME, ledge), (GRAB_FRAME + 4, ledge + Vector((0, 0.02, 0.04))), (38, CARRY)], frame)
    values['carry'] = (Quaternion(), target - CARRY)
    hanging_arms(values, swing=curve([(0, 0.0), (12, -12.0)], frame), sway=1.0)
    arm_ik = curve([(4, 0.0), (16, 1.0)], frame)
    return values, arm_ik


rig.animation_data_create()


def action(name, length, pose_at):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    for frame in range(length + 1):
        values, arm_ik = pose_at(frame)
        apply(frame, values, arm_ik)
    act.use_frame_range = True
    act.frame_start, act.frame_end = 0, length
    return act


def child_walk(frame):
    values = walk(frame, False, UPRIGHT)
    phase = math.tau * frame / CYCLE
    hanging_arms(values, swing=26 * math.cos(phase), sway=1)
    values['hips'][1].z -= .013 * math.cos(2 * phase)
    values['head'] = (rot(-10, 4 * math.sin(phase), 5 * math.cos(phase)), Vector())
    return values, 0.0


def wave(frame):
    values = idle(frame, False, UPRIGHT)
    up = curve([(0, 0), (9, 1), (36, 1), (48, 0)], frame)
    values['upper_arm.L'] = (rot(-27 * up, -86 * up), Vector())
    values['forearm.L'] = (rot(-12, -(76 + 20 * math.sin(frame * math.pi / 6)) * up), Vector())
    values['head'] = (rot(-12, -9 * up), Vector())
    return values, 0.0


action('child_walk', CYCLE, child_walk)
action('wave', 48, wave)
action('walk_carry', CYCLE, lambda f: (walk(f, True), 1.0))
action('walk_empty', CYCLE, lambda f: (walk(f, False), 0.0))
action('idle_carry', 48, lambda f: (idle(f, True), 1.0))
action('idle', 48, lambda f: (idle(f, False), 0.0))
action('hand_over', HAND_OVER_FRAMES, hand_over)
action('walk_upright', CYCLE, lambda f: (walk(f, False, UPRIGHT), 0.0))
action('walk_carry_upright', CYCLE, lambda f: (walk(f, True, UPRIGHT), 1.0))
action('idle_upright', 48, lambda f: (idle(f, False, UPRIGHT), 0.0))
action('idle_carry_upright', 48, lambda f: (idle(f, True, UPRIGHT), 1.0))
action('take_back', TAKE_BACK_FRAMES, take_back)
rig.animation_data.action = bpy.data.actions['idle_carry']
scene.frame_end = 48
scene.frame_set(0)

rig['visitor'] = 'low-poly neighbourhood customers'
SOURCE.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
print('VISITOR_BUILT', SOURCE, ', '.join('%s %d' % (o.name, len(o.data.polygons)) for o in scene.objects if o.type == 'MESH'))
