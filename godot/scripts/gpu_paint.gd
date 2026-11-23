extends Node
## A customer's respray: the fan shroud (`fan-housing` and its four `fan-mount-N` bosses) sprayed a
## new colour and finish with the spray gun, in focus, once the fan assembly is off the card so no
## overspray lands on the board. The gun is loaded by clicking it: its paint cup steps through
## COLOURS, its back knob toggles matte and gloss (or the focus view's buttons, gun in hand).
## Each shroud mesh keeps a coat-thickness mask on the dust masks' face/tile mapping
## (gpu_cleaning.gd builds and addresses it), drawn by `paint_layer.gdshader` as the mesh's
## `material_override` while a respray job is on the bench; other cards keep their brand plastic.
## The spray lands like the blower's jet: full on the aimed face, a share on faces turned toward it.
## One coat is on the shroud at a time (`coat_colour`/`coat_finish`). A full coat in the wrong
## paint can be sprayed over (it becomes the base); a coat still wet cannot be switched.
## Created by `workbench.gd` as `Paint`, after the cleaning controller is configured.
const GameMode = preload("res://scripts/game_mode.gd")
signal changed
signal notice(text: String)
## Material used, as a `bill_of_materials.gd` CATALOG id; repair_jobs.gd charges it to the card.
signal consumed(item: String, quantity: float)

const AudioMix = preload("res://scripts/audio_mix.gd")
const SHADER = preload("res://shaders/paint_layer.gdshader")
const TARGETS := ["fan-housing", "fan-mount-1", "fan-mount-2", "fan-mount-3", "fan-mount-4"]
const PART := "fan-assembly"
const TOOL := "spray-gun"
## The gun's parts (from models/spray-gun.blend) a click loads the next colour with; its
## `FinishKnob` swaps matte and gloss, and its `PaintBand` shows the loaded paint.
const COLOUR_PARTS := ["Cup", "CupLid", "CupStrap", "PaintBand"]
## The gun's colours, in the order a click on its cup steps through them; a job asks for one.
const COLOURS := {
	"red": {"label": "red", "color": "c8342c"},
	"green": {"label": "green", "color": "2f9a47"},
	"blue": {"label": "blue", "color": "2c5cc2"},
	"white": {"label": "white", "color": "dcdad2"},
	"black": {"label": "black", "color": "232529"}}
## Finishes, toggled by the gun's knob: how rough the dried coat is.
const FINISHES := {"gloss": {"label": "gloss", "roughness": 0.16}, "matte": {"label": "matte", "roughness": 0.88}}
## A full coat, in mask bytes.
const FULL := 255
## Faces turned further down than this (with the card in its holder) are the shroud's underside:
## nobody sees it, so it is neither painted nor counted.
const UNDERSIDE := -0.3
## A triangle whose normal leans this close to a second axis (as on a 45-degree bevel) is drawn
## into that axis's mask face too: the shader picks the face per pixel and can land on either.
const TIE := 0.97
## Texels the coat is copied out into around every covered texel before upload, so the shader's
## filtering never blends a painted edge with the empty mask beyond it.
const BLEED := 2
## The spray's footprint on the part and how far behind the aimed face it still reaches, in world
## units, and how fast it builds the coat at its centre (mask bytes per second).
const SPRAY_RADIUS := 0.09
const SPRAY_DEPTH := 0.1
const SPRAY_RATE := 560.0
## Share of the spray that wraps onto other faces turned toward the gun.
const SPLASH := 0.5
## Coat share that counts as done; the last thin patches are filled in, like the last of the dust.
const DONE_AT := 0.96
## Paint used while the trigger is held, in millilitres per second.
const ML_PER_SECOND := 1.5
## A supplied recording replaces the synthesized placeholder hiss.
const HISS_RECORDING := "res://assets/sounds/spray_paint.wav"
const HISS_TRIM_DB := -10.0
## The gun's controls answer a press (ASSET_CREDITS.md): a shake of paint as the cup loads the
## next colour, a detent click as the knob turns between gloss and matte; each slightly re-pitched.
const COLOUR_SOUND = preload("res://assets/sounds/spray_gun_colour.wav")
const FINISH_SOUND = preload("res://assets/sounds/spray_gun_finish.wav")
const CONTROL_SOUND_DB := {"colour": -9.0, "finish": -6.0}
## Aiming at the gun out of hand (on its stand or the desk) lights its two controls so it is
## clear where to click: the one under the crosshair brighter. A press flashes it.
const HIGHLIGHT = preload("res://shaders/press_highlight.gdshader")
const HALO = preload("res://shaders/press_halo.gdshader")
const HIGHLIGHT_COLOR := Color("ffcc5c")
## The ring round the knob, as a multiple of the knob's size.
const HALO_SIZE := 2.6
const GLOW_AIMED := 1.0
const GLOW_OTHER := 0.45
const FLASH_GLOW := 2.4
const FLASH_TIME := 0.35
## The knob is small: the picker also takes clicks within this radius of it (gun units).
const KNOB_REACH := 0.13
## The knob sits a quarter turn round for matte, back for gloss.
const KNOB_TURN := PI * 0.5
## A loaded colour sloshes the cup on its neck: how far it rocks (degrees) and for how long.
const SLOSH_DEGREES := 5.0
const SLOSH_TIME := 0.45
## What rocks with the cup.
const CUP_PARTS := ["Cup", "CupLid", "CupStrap", "PaintBand", "StrapBolt", "ColourLabel"]

var bench: Node3D
var surfaces: Array[Dictionary] = []
var lookup: Dictionary = {}
## What the job on the bench asked for; "" when there is no respray to do.
var wanted_colour := ""
var wanted_finish := ""
## The coat on the shroud now ("" before any paint), and whether it is a full coat.
var coat_colour := ""
var coat_finish := ""
var finished := false
## What the gun is loaded with.
var gun_colour: String = COLOURS.keys()[0]
var gun_finish := "gloss"
var spraying := false
var muted := false
var hiss: AudioStreamPlayer
var jingle: AudioStreamPlayer
var hiss_level := 0.0
var speckle: ImageTexture
var band_material: StandardMaterial3D
var control_audio: AudioStreamPlayer
## "colour" (the cup) and "finish" (the knob): their meshes, glow material, and how bright the
## glow and a press's flash are now.
var controls: Dictionary = {}
## The control under the crosshair ("gun" for the rest of it or its stand), kept while `hover`
## keeps reporting it.
var aimed_control := ""
var aim_age := 1.0
var knob: MeshInstance3D
var knob_rest: Transform3D
var knob_axis := Vector3.RIGHT
var knob_center := Vector3.ZERO
var knob_angle := 0.0
var knob_motion: Tween
## While the cup sloshes: [node, rest transform, pivot and axis in its parent's space] per part.
var slosh: Array = []
var slosh_left := 0.0

func configure(world: Node3D) -> void:
	bench = world
	var cleaning: Node = bench.cleaning
	speckle = make_speckle()
	for id in TARGETS:
		var mesh := bench.gpu.find_child(id, true, false) as MeshInstance3D
		if mesh == null or mesh.mesh == null: continue
		var bounds: AABB = mesh.get_aabb()
		var size := bounds.size.max(Vector3.ONE * 0.001)
		var coverage := PackedByteArray()
		coverage.resize(cleaning.WIDTH * cleaning.HEIGHT)
		for surface_index in range(mesh.mesh.get_surface_count()):
			var arrays: Array = mesh.mesh.surface_get_arrays(surface_index)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var count := indices.size() if not indices.is_empty() else vertices.size()
			for triangle in range(count / 3):
				var offset: int = triangle * 3
				var a: Vector3 = vertices[indices[offset] if not indices.is_empty() else offset]
				var b: Vector3 = vertices[indices[offset + 1] if not indices.is_empty() else offset + 1]
				var c: Vector3 = vertices[indices[offset + 2] if not indices.is_empty() else offset + 2]
				var normal: Vector3 = cleaning.surface_normal(a, b, c)
				if (mesh.global_basis * normal).normalized().y < UNDERSIDE: continue
				for face in faces_for(normal):
					cleaning.paint_triangle(coverage, a, b, c, face, bounds.position, size)
		var weights: Array[float] = []
		var faces: Array[int] = []
		var mass := 0.0
		for face in range(6):
			var axes: Array = cleaning.AXES[face]
			weights.append(size[axes[0]] * size[axes[1]] / float((cleaning.TILE - 2) * (cleaning.TILE - 2)))
		for index in range(coverage.size()):
			if coverage[index] == 0: continue
			var face := face_of(index)
			mass += weights[face] * FULL
			if face not in faces: faces.append(face)
		if mass <= 0.0: continue
		var data := PackedByteArray()
		data.resize(coverage.size())
		var texture := ImageTexture.create_from_image(Image.create_from_data(cleaning.WIDTH, cleaning.HEIGHT, false, Image.FORMAT_L8, data))
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("paint_map", texture)
		material.set_shader_parameter("speckle", speckle)
		material.set_shader_parameter("paint_min", bounds.position)
		material.set_shader_parameter("paint_size", size)
		var axis_scale := mesh.global_basis.get_scale()
		material.set_shader_parameter("unit_scale", (axis_scale.x + axis_scale.y + axis_scale.z) / 3.0)
		var surface := {"mesh": mesh, "name": id, "bounds": bounds, "size": size, "coverage": coverage, "faces": faces,
			"weights": weights, "data": data, "texture": texture, "material": material, "mass": mass, "painted": 0.0,
			"bleed": bleed_pairs(coverage), "dirty": false}
		surfaces.append(surface)
		lookup[mesh] = surface
	band_material = StandardMaterial3D.new()
	hiss = AudioStreamPlayer.new()
	hiss.name = "SprayPaintHiss"
	hiss.stream = load(HISS_RECORDING) if ResourceLoader.exists(HISS_RECORDING) else make_hiss_stream()
	hiss.volume_db = -80.0
	hiss.bus = AudioMix.SPRAY_PAINT
	add_child(hiss)
	jingle = AudioStreamPlayer.new()
	jingle.name = "PaintDoneJingle"
	jingle.stream = preload("res://assets/sounds/clean_jingle.wav")
	jingle.volume_db = -4.0
	jingle.bus = AudioMix.JINGLE
	add_child(jingle)
	control_audio = AudioStreamPlayer.new()
	control_audio.name = "SprayGunControls"
	control_audio.bus = AudioMix.SPRAY_GUN_CONTROLS
	add_child(control_audio)
	# Clicking the gun's cup or its fluid knob loads it rather than picking it up.
	var gun: Node3D = bench.tools.nodes.get(TOOL)
	if gun != null:
		for part in COLOUR_PARTS:
			var node := gun.find_child(part, true, false)
			if node != null: node.set_meta("action", "paint_colour")
		knob = gun.find_child("FinishKnob", true, false) as MeshInstance3D
		if knob != null: knob.set_meta("action", "paint_finish")
		build_controls(gun)
	load_gun()

## The glow over the cup and the knob, the knob's turning axis (its thinnest extent, through its
## middle), and a forgiving click target round the knob while the gun is out of hand.
func build_controls(gun: Node3D) -> void:
	for control in [["colour", COLOUR_PARTS], ["finish", ["FinishKnob"]]]:
		var meshes: Array[MeshInstance3D] = []
		for part in control[1]:
			var mesh := gun.find_child(part, true, false) as MeshInstance3D
			if mesh != null: meshes.append(mesh)
		var material := ShaderMaterial.new()
		material.shader = HIGHLIGHT
		material.set_shader_parameter("glow_color", HIGHLIGHT_COLOR)
		controls[control[0]] = {"meshes": meshes, "material": material, "glow": 0.0, "flash": 0.0, "shown": false}
	if knob == null: return
	var box := knob.get_aabb()
	knob_axis = Vector3.RIGHT if box.size.x <= box.size.y and box.size.x <= box.size.z else Vector3.UP if box.size.y <= box.size.z else Vector3.BACK
	knob_center = box.get_center()
	knob_rest = knob.transform
	# The knob is too small for its glow alone to read: a ring round it shows with the glow. It
	# follows the knob from here, out of the gun's own meshes (and so its bounds and clicks).
	var halo := MeshInstance3D.new()
	halo.name = "KnobHalo"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * box.size[box.size.max_axis_index()] * HALO_SIZE
	halo.mesh = quad
	var ring := ShaderMaterial.new()
	ring.shader = HALO
	ring.set_shader_parameter("glow_color", HIGHLIGHT_COLOR)
	halo.material_override = ring
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.visible = false
	add_child(halo)
	controls.finish.halo = halo
	var camera: Camera3D = bench.camera_rig.camera
	if bench.picker != null:
		bench.picker.targets.append({"node": knob, "id": "FinishKnob", "action": "paint_finish", "radius": KNOB_REACH,
			"active": func(): return gun.is_visible_in_tree() and not camera.is_ancestor_of(gun)})

func face_of(index: int) -> int:
	var cleaning: Node = bench.cleaning
	return (index / cleaning.WIDTH / cleaning.TILE) * 3 + (index % cleaning.WIDTH) / cleaning.TILE

## The mask faces a triangle with this normal is drawn into: the axis it points along most, and
## any other axis within TIE of it.
func faces_for(normal: Vector3) -> Array[int]:
	var faces: Array[int] = [bench.cleaning.face_for(normal)]
	var absolute := normal.abs()
	var most := maxf(absolute.x, maxf(absolute.y, absolute.z))
	for axis in range(3):
		var face := axis * 2 + (1 if normal[axis] < 0.0 else 0)
		if face not in faces and absolute[axis] >= most * TIE: faces.append(face)
	return faces

## Pairs of mask indices, (empty texel, covered texel whose coat it shows), for every texel within
## BLEED of the covered ones in the same face tile, nearest first.
func bleed_pairs(coverage: PackedByteArray) -> PackedInt32Array:
	var width: int = bench.cleaning.WIDTH
	var tile: int = bench.cleaning.TILE
	var source := PackedInt32Array()
	source.resize(coverage.size())
	source.fill(-1)
	var ring := PackedInt32Array()
	for index in range(coverage.size()):
		if coverage[index] == 0: continue
		source[index] = index
		ring.append(index)
	var pairs := PackedInt32Array()
	for step in range(BLEED):
		var next := PackedInt32Array()
		for index in ring:
			var x := index % width
			var y := index / width
			var left := x - x % tile
			var top := y - y % tile
			for ny in range(maxi(y - 1, top), mini(y + 1, top + tile - 1) + 1):
				for nx in range(maxi(x - 1, left), mini(x + 1, left + tile - 1) + 1):
					var other := ny * width + nx
					if source[other] != -1: continue
					source[other] = source[index]
					pairs.append(other)
					pairs.append(source[index])
					next.append(other)
		ring = next
	return pairs

## Sends a shroud mesh's coat mask to its shader, each covered texel's coat bled out over the
## empty texels around it (`bleed_pairs`).
func upload(surface: Dictionary) -> void:
	var data: PackedByteArray = surface.data
	var bleed: PackedInt32Array = surface.bleed
	for pair in range(0, bleed.size(), 2):
		data[bleed[pair]] = data[bleed[pair + 1]]
	surface.texture.update(Image.create_from_data(bench.cleaning.WIDTH, bench.cleaning.HEIGHT, false, Image.FORMAT_L8, data))
	surface.dirty = false

## "gloss red".
static func paint_label(colour: String, finish: String) -> String:
	return ("%s %s" % [FINISHES[finish].label if FINISHES.has(finish) else finish, COLOURS[colour].label if COLOURS.has(colour) else colour]).strip_edges()

static func roughness(finish: String) -> float:
	return FINISHES.get(finish, FINISHES.gloss).roughness

## The card on the bench: the colour and finish its owner asked for, or "" for a card that is not
## being resprayed (its shroud keeps the brand plastic). Every new card starts unpainted.
func set_job(colour: String, finish := "gloss") -> void:
	end()
	wanted_colour = colour if COLOURS.has(colour) else ""
	wanted_finish = (finish if FINISHES.has(finish) else "gloss") if wanted_colour != "" else ""
	coat_colour = ""
	coat_finish = ""
	finished = false
	for surface in surfaces:
		fill(surface, 0)
		var mesh: MeshInstance3D = surface.mesh
		mesh.material_override = surface.material if wanted_colour != "" else null
		if wanted_colour == "": continue
		# The brand's plastic, as gpu_style.gd last coloured it, shows wherever the paint is not.
		var plastic := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		var material: ShaderMaterial = surface.material
		if plastic != null:
			material.set_shader_parameter("base_color", plastic.albedo_color)
			material.set_shader_parameter("base_roughness", plastic.roughness)
			material.set_shader_parameter("base_metallic", plastic.metallic)
	changed.emit()

## The respray is done as asked: a full coat in the wanted colour and finish (or none asked for).
func satisfied() -> bool:
	return wanted_colour == "" or (finished and coat_colour == wanted_colour and coat_finish == wanted_finish)

## A click on the gun's cup (or the focus view's Colour button): the next colour.
func cycle_colour() -> void:
	var colours: Array = COLOURS.keys()
	gun_colour = colours[(colours.find(gun_colour) + 1) % colours.size()]
	loaded()
	pressed("colour")

## A click on the gun's knob (or the focus view's Finish button): matte or gloss.
func toggle_finish() -> void:
	gun_finish = "matte" if gun_finish == "gloss" else "gloss"
	loaded()
	pressed("finish")

## A control answers its press: its sound, a flash of its glow, and the cup sloshing on its
## neck or the knob turning to the finish's position.
func pressed(control: String) -> void:
	if not muted:
		control_audio.stream = COLOUR_SOUND if control == "colour" else FINISH_SOUND
		control_audio.volume_db = CONTROL_SOUND_DB[control]
		control_audio.pitch_scale = randf_range(0.94, 1.06)
		control_audio.play()
	if controls.has(control): controls[control].flash = 1.0
	if control == "colour": start_slosh()
	else: turn_knob()

## The knob turns, with a little overshoot, to where this finish sits.
func turn_knob() -> void:
	if knob == null: return
	if knob_motion != null: knob_motion.kill()
	knob_motion = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	knob_motion.tween_method(set_knob_angle, knob_angle, KNOB_TURN if gun_finish == "matte" else 0.0, 0.22)

func set_knob_angle(angle: float) -> void:
	knob_angle = angle
	var turn := Basis(knob_axis, angle)
	knob.transform = knob_rest * Transform3D(turn, knob_center - turn * knob_center)

## The cup rocks on its neck about the gun's side-on axis (its readable face's normal), as if the
## paint in it had just been swapped.
func start_slosh() -> void:
	var gun: Node3D = bench.tools.nodes.get(TOOL)
	if gun == null: return
	var neck := gun.find_child("CupNeck", true, false) as MeshInstance3D
	if neck == null: return
	end_slosh()
	var top := neck.get_aabb()
	var pivot: Vector3 = neck.global_transform * (top.get_center() + Vector3(0, top.size.y * 0.5, 0))
	var axis: Vector3 = gun.global_basis.z.normalized()
	for part in CUP_PARTS:
		var node := gun.find_child(part, true, false) as Node3D
		if node == null: continue
		var parent := node.get_parent() as Node3D
		var to_parent := parent.global_transform.affine_inverse()
		slosh.append([node, node.transform, to_parent * pivot, (to_parent.basis * axis).normalized()])
	slosh_left = SLOSH_TIME

## Settles the cup where it rests.
func end_slosh() -> void:
	for entry in slosh:
		if is_instance_valid(entry[0]): entry[0].transform = entry[1]
	slosh.clear()
	slosh_left = 0.0

## What the crosshair is on, a few times a second from workbench.gd: the gun out of hand (or the
## stand it is on) lights both its controls, the one aimed at brighter.
func hover(target: Node) -> void:
	var gun: Node3D = bench.tools.nodes.get(TOOL)
	if gun == null or target == null or bench.camera_rig.camera.is_ancestor_of(gun): return
	var stand: Node3D = bench.tools.stands.get(TOOL)
	var on_stand: bool = stand != null and stand.is_ancestor_of(gun)
	if target != gun and not gun.is_ancestor_of(target) and not (on_stand and stand.is_ancestor_of(target)): return
	var action: String = target.get_meta("action", "")
	aimed_control = "colour" if action == "paint_colour" else "finish" if action == "paint_finish" else "gun"
	aim_age = 0.0

func loaded() -> void:
	end()
	load_gun()
	notice.emit("Spray gun loaded with %s paint." % paint_label(gun_colour, gun_finish))
	changed.emit()

## The gun shows what it is loaded with: the paint band round its cup, the colour's name on the
## band and the finish on the grip.
func load_gun() -> void:
	band_material.albedo_color = Color(COLOURS[gun_colour].color)
	band_material.roughness = roughness(gun_finish)
	var gun: Node3D = bench.tools.nodes.get(TOOL)
	if gun == null: return
	var band := gun.find_child("PaintBand", true, false) as MeshInstance3D
	if band != null: band.material_override = band_material
	var colour_label := gun.find_child("ColourLabel", true, false) as Label3D
	if colour_label != null: colour_label.text = COLOURS[gun_colour].label.to_upper()
	var finish_label := gun.find_child("FinishLabel", true, false) as Label3D
	if finish_label != null: finish_label.text = FINISHES[gun_finish].label.to_upper()

func fill(surface: Dictionary, value: int) -> void:
	var data: PackedByteArray = surface.data
	var coverage: PackedByteArray = surface.coverage
	for index in range(data.size()): data[index] = value if coverage[index] != 0 else 0
	surface.data = data
	surface.painted = surface.mass if value >= FULL else 0.0
	upload(surface)

## How much of the shroud the current coat covers.
func progress() -> float:
	if wanted_colour == "": return 1.0
	var total := 0.0
	var painted := 0.0
	for surface in surfaces:
		total += surface.mass
		painted += surface.painted
	return painted / total if total > 0.0 else 1.0

## Why the gun cannot spray `subject` (the part in focus), or "" when it can.
func spray_block(subject: Node3D) -> String:
	if bench.tools.equipped_tool != TOOL: return "Take the spray gun from its stand first."
	if wanted_colour == "": return "Nobody asked for a respray on this card."
	if satisfied(): return "The shroud is already %s. Refit the fan." % paint_label(coat_colour, coat_finish)
	var fan: Node3D = bench.asset_contract.objects.get(PART)
	if PART not in bench.service.removed or fan == null: return "Take the fan off the card first, or the overspray coats the board too."
	if subject != null and subject != fan and not fan.is_ancestor_of(subject):
		return "Spray the fan assembly: open it in focus."
	if coat_colour != "" and not finished and (coat_colour != gun_colour or coat_finish != gun_finish):
		return "The %s coat is still wet. Load the gun with %s again and finish it before spraying over it." % [
			paint_label(coat_colour, coat_finish), paint_label(coat_colour, coat_finish)]
	return ""

## Pulls the trigger while the fan assembly is in focus; refused (with the reason) otherwise. A
## different paint over a finished coat starts a new coat on top of it.
func begin(subject: Node3D = null) -> bool:
	var reason := spray_block(subject)
	if reason != "":
		notice.emit(reason)
		return false
	if coat_colour != gun_colour or coat_finish != gun_finish: start_coat()
	spraying = true
	return true

## A fresh coat in the gun's paint; a finished coat underneath becomes its base.
func start_coat() -> void:
	var under := coat_colour != "" and finished
	for surface in surfaces:
		var material: ShaderMaterial = surface.material
		if under:
			material.set_shader_parameter("base_color", Color(COLOURS[coat_colour].color))
			material.set_shader_parameter("base_roughness", roughness(coat_finish))
			material.set_shader_parameter("base_metallic", 0.0)
		material.set_shader_parameter("paint_color", Color(COLOURS[gun_colour].color))
		material.set_shader_parameter("paint_roughness", roughness(gun_finish))
		fill(surface, 0)
	coat_colour = gun_colour
	coat_finish = gun_finish
	finished = false
	changed.emit()

func end() -> void:
	spraying = false

## One frame of spray at a surface hit, travelling along `jet` from the gun. Paint builds on the
## aimed face and wraps onto the shroud's other faces turned toward the gun within reach.
func spray_at(hit: Dictionary, jet: Vector3, delta: float, subject: Node3D = null) -> float:
	if not spraying or finished or hit.is_empty(): return 0.0
	var seconds := minf(delta, 0.05)
	consumed.emit("spray-paint", seconds * ML_PER_SECOND)
	jet = jet.normalized()
	var center: Vector3 = hit.point
	var primary: MeshInstance3D = hit.get("mesh")
	var primary_face: int = bench.cleaning.face_for(hit.normal) if lookup.has(primary) else -1
	var added := 0.0
	if primary_face >= 0: added += coat_at(lookup[primary], center, primary_face, seconds)
	for surface in surfaces:
		var mesh: MeshInstance3D = surface.mesh
		if not mesh.is_visible_in_tree(): continue
		if subject != null and mesh != subject and not subject.is_ancestor_of(mesh): continue
		var box: AABB = mesh.global_transform * surface.bounds
		var offset: Vector3 = center.clamp(box.position, box.end) - center
		var depth := offset.dot(jet)
		if offset.length() > SPRAY_RADIUS or depth < -SPRAY_RADIUS * 0.5 or depth > SPRAY_DEPTH: continue
		for face in surface.faces:
			if mesh == primary and face == primary_face: continue
			var local_normal := Vector3.ZERO
			local_normal[face / 2] = -1.0 if face % 2 == 1 else 1.0
			var facing := -(mesh.global_basis * local_normal).normalized().dot(jet)
			if facing > 0.15: added += coat_at(surface, center, face, seconds * SPLASH * facing)
	for surface in surfaces:
		if surface.dirty: upload(surface)
	var normal: Vector3 = (primary.global_basis * hit.normal).normalized() if primary != null else -jet
	bench.cleaning.puffs.mist(center, normal, jet, seconds, Color(COLOURS[coat_colour].color).lerp(Color.WHITE, 0.25))
	if added > 0.0:
		changed.emit()
		finish_if_ready()
	return added

## Builds the coat on one face of a shroud mesh around a world point, strongest at the centre.
func coat_at(surface: Dictionary, world_point: Vector3, face: int, seconds: float) -> float:
	var cleaning: Node = bench.cleaning
	var mesh: MeshInstance3D = surface.mesh
	var axes: Array = cleaning.AXES[face]
	var center: Vector2 = cleaning.pixel(mesh.to_local(world_point), face, surface.bounds.position, surface.size)
	var scale_u: float = (mesh.global_basis * Vector3(1 if axes[0] == 0 else 0, 1 if axes[0] == 1 else 0, 1 if axes[0] == 2 else 0)).length()
	var scale_v: float = (mesh.global_basis * Vector3(1 if axes[1] == 0 else 0, 1 if axes[1] == 1 else 0, 1 if axes[1] == 2 else 0)).length()
	var rx: float = SPRAY_RADIUS / maxf(scale_u * surface.size[axes[0]], 0.001) * (cleaning.TILE - 2)
	var ry: float = SPRAY_RADIUS / maxf(scale_v * surface.size[axes[1]], 0.001) * (cleaning.TILE - 2)
	var tile_x: int = (face % 3) * cleaning.TILE
	var tile_y: int = (face / 3) * cleaning.TILE
	var data: PackedByteArray = surface.data
	var coverage: PackedByteArray = surface.coverage
	var added := 0
	for y in range(maxi(tile_y, floori(center.y - ry)), mini(tile_y + cleaning.TILE - 1, ceili(center.y + ry)) + 1):
		for x in range(maxi(tile_x, floori(center.x - rx)), mini(tile_x + cleaning.TILE - 1, ceili(center.x + rx)) + 1):
			var index: int = y * cleaning.WIDTH + x
			if coverage[index] == 0 or data[index] >= FULL: continue
			var falloff := 1.0 - pow((x - center.x) / rx, 2.0) - pow((y - center.y) / ry, 2.0)
			if falloff <= 0.0: continue
			var amount := mini(FULL - data[index], maxi(1, roundi(seconds * falloff * SPRAY_RATE)))
			data[index] += amount
			added += amount
	if added == 0: return 0.0
	surface.data = data
	var gained: float = added * surface.weights[face]
	surface.painted = minf(surface.mass, surface.painted + gained)
	# Uploaded once per frame by `spray_at`, however many faces the spray reached.
	surface.dirty = true
	return gained

func finish_if_ready(play_audio := true) -> bool:
	if finished or coat_colour == "" or progress() < DONE_AT: return false
	for surface in surfaces: fill(surface, FULL)
	finished = true
	end()
	if play_audio and not muted: jingle.play()
	var done := paint_label(coat_colour, coat_finish)
	notice.emit("Shroud resprayed %s! Refit the fan and plug its cable back in." % done if satisfied() else
		"Shroud sprayed %s, but they asked for %s. Load the gun with %s and spray over it." % [done,
			paint_label(wanted_colour, wanted_finish), paint_label(wanted_colour, wanted_finish)])
	changed.emit()
	return true

## A full coat of the wanted paint at once (debug, and loading a finished respray).
func paint_as_asked() -> void:
	if wanted_colour == "": return
	gun_colour = wanted_colour
	gun_finish = wanted_finish
	load_gun()
	snap_knob()
	if coat_colour != wanted_colour or coat_finish != wanted_finish: start_coat()
	for surface in surfaces: fill(surface, FULL)
	finished = true
	changed.emit()

## Debug: the respray done as asked, at once.
func debug_finish() -> bool:
	if not GameMode.dev() or satisfied(): return false
	paint_as_asked()
	return true

func set_muted(value: bool) -> void:
	muted = value
	if muted:
		hiss.stop()
		jingle.stop()
		control_audio.stop()

## The hiss follows the trigger: a quick rise when pressed, a short tail when released.
func _process(delta: float) -> void:
	update_controls(delta)
	if hiss == null: return
	var target := 1.0 if spraying else 0.0
	hiss_level = move_toward(hiss_level, target, delta * (14.0 if target > hiss_level else 7.0))
	if hiss_level <= 0.0 or muted:
		if hiss.playing: hiss.stop()
		return
	if not hiss.playing: hiss.play()
	hiss.volume_db = linear_to_db(hiss_level) + HISS_TRIM_DB

## The controls' glow fades toward what the aim asks for and a press's flash fades out (the cup's
## flash tinted with the paint it just loaded); the cup rocks while it sloshes.
func update_controls(delta: float) -> void:
	aim_age += delta
	if aim_age > 0.25: aimed_control = ""
	for id in controls:
		var control: Dictionary = controls[id]
		control.flash = maxf(0.0, control.flash - delta / FLASH_TIME)
		var target := 0.0 if aimed_control == "" else GLOW_AIMED if aimed_control == id else GLOW_OTHER
		control.glow = move_toward(control.glow, target, delta * 5.0)
		var strength: float = control.glow + control.flash * FLASH_GLOW
		var material: ShaderMaterial = control.material
		material.set_shader_parameter("strength", strength)
		if id == "colour":
			material.set_shader_parameter("glow_color", HIGHLIGHT_COLOR.lerp(Color(COLOURS[gun_colour].color).lightened(0.35), control.flash))
		var shown := strength > 0.001
		var halo: MeshInstance3D = control.get("halo")
		if halo != null and shown:
			(halo.material_override as ShaderMaterial).set_shader_parameter("strength", strength)
			halo.global_transform = Transform3D(Basis.IDENTITY.scaled(knob.global_basis.get_scale()), knob.global_transform * knob_center)
		if shown == control.shown: continue
		control.shown = shown
		for mesh in control.meshes: mesh.material_overlay = material if shown else null
		if halo != null: halo.visible = shown
	if slosh.is_empty(): return
	slosh_left -= delta
	if slosh_left <= 0.0:
		end_slosh()
		return
	var t := 1.0 - slosh_left / SLOSH_TIME
	var angle := deg_to_rad(SLOSH_DEGREES) * sin(t * TAU * 2.0) * (1.0 - t)
	for entry in slosh:
		var node: Node3D = entry[0]
		if not is_instance_valid(node): continue
		var rock := Basis(entry[3], angle)
		node.transform = Transform3D(rock, entry[2] - rock * entry[2]) * entry[1]

## The gun's paint, and whether the respray is done as asked, for a saved game; a half-sprayed
## or wrong coat loads unpainted.
func save_state() -> Dictionary:
	return {"done": wanted_colour != "" and satisfied(), "gun": [gun_colour, gun_finish]}

func load_state(data: Dictionary) -> void:
	var gun: Array = data.get("gun", [])
	if gun.size() == 2 and COLOURS.has(gun[0]) and FINISHES.has(gun[1]):
		gun_colour = gun[0]
		gun_finish = gun[1]
		load_gun()
		snap_knob()
	if data.get("done", false): paint_as_asked()
	changed.emit()

## The knob straight to where the loaded finish sits, with no press.
func snap_knob() -> void:
	if knob == null: return
	if knob_motion != null: knob_motion.kill()
	set_knob_angle(KNOB_TURN if gun_finish == "matte" else 0.0)

## Fine grain for the droplets: sparse bright specks over a dark field.
func make_speckle() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.frequency = 0.18
	noise.seed = 9031
	var image := noise.get_seamless_image(128, 128)
	image.convert(Image.FORMAT_L8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## Placeholder until a recording is supplied: bright, airy noise with a faint flutter, looping
## seamlessly over one second.
func make_hiss_stream() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	var previous := 0.0
	var smooth := 0.0
	for n in range(rate):
		var t := float(n) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		# A first difference tilts the noise toward the hiss's high end; a little smoothing takes
		# the harshest edge off.
		var bright := noise - previous * 0.85
		previous = noise
		smooth += (bright - smooth) * 0.55
		var flutter := 0.85 + 0.15 * sin(TAU * 7.0 * t)
		data.encode_s16(n * 2, clampi(roundi(smooth * flutter * 0.32 * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = rate
	return stream

func _exit_tree() -> void:
	if hiss != null:
		hiss.stop()
		hiss.stream = null
	if jingle != null: jingle.stop()
	if control_audio != null: control_audio.stop()
	end_slosh()
	for control in controls.values():
		for mesh in control.meshes:
			if is_instance_valid(mesh): mesh.material_overlay = null
	for surface in surfaces:
		if is_instance_valid(surface.mesh): surface.mesh.material_override = null
	surfaces.clear()
	lookup.clear()
