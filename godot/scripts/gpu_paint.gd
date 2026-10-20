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
				cleaning.paint_triangle(coverage, a, b, c, cleaning.face_for(normal), bounds.position, size)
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
			"weights": weights, "data": data, "texture": texture, "material": material, "mass": mass, "painted": 0.0}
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
	# Clicking the gun's cup or its fluid knob loads it rather than picking it up.
	var gun: Node3D = bench.tools.nodes.get(TOOL)
	if gun != null:
		for part in COLOUR_PARTS:
			var node := gun.find_child(part, true, false)
			if node != null: node.set_meta("action", "paint_colour")
		var knob := gun.find_child("FinishKnob", true, false)
		if knob != null: knob.set_meta("action", "paint_finish")
	load_gun()

func face_of(index: int) -> int:
	var cleaning: Node = bench.cleaning
	return (index / cleaning.WIDTH / cleaning.TILE) * 3 + (index % cleaning.WIDTH) / cleaning.TILE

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

## A click on the gun's cup: the next colour.
func cycle_colour() -> void:
	var colours: Array = COLOURS.keys()
	gun_colour = colours[(colours.find(gun_colour) + 1) % colours.size()]
	loaded()

## A click on the gun's knob: matte or gloss.
func toggle_finish() -> void:
	gun_finish = "matte" if gun_finish == "gloss" else "gloss"
	loaded()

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
	surface.texture.update(Image.create_from_data(bench.cleaning.WIDTH, bench.cleaning.HEIGHT, false, Image.FORMAT_L8, data))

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
	surface.texture.update(Image.create_from_data(cleaning.WIDTH, cleaning.HEIGHT, false, Image.FORMAT_L8, data))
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

## The hiss follows the trigger: a quick rise when pressed, a short tail when released.
func _process(delta: float) -> void:
	if hiss == null: return
	var target := 1.0 if spraying else 0.0
	hiss_level = move_toward(hiss_level, target, delta * (14.0 if target > hiss_level else 7.0))
	if hiss_level <= 0.0 or muted:
		if hiss.playing: hiss.stop()
		return
	if not hiss.playing: hiss.play()
	hiss.volume_db = linear_to_db(hiss_level) + HISS_TRIM_DB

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
	if data.get("done", false): paint_as_asked()
	changed.emit()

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
	for surface in surfaces:
		if is_instance_valid(surface.mesh): surface.mesh.material_override = null
	surfaces.clear()
	lookup.clear()
