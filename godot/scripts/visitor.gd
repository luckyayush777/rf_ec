extends Node3D
## One visit to the delivery hatch by a neighbourhood customer. Dropping a card off ("drop"),
## they come in at the yard gate and follow the stepping stones with the parcel in both hands,
## shoulders dropped; look in through the window and say what is wrong; set the parcel on the
## outer ledge and push it in; sigh; and trudge off. Collecting it ("collect"), the same person
## walks up upright and hopeful (carrying a thank-you gift if they are delighted, to hand over
## first), shows how they feel about the job, lifts their parcel off the ledge and goes.
## Everyone leaves round the side of the shop, so they never meet the next customer coming up the
## path. `delivery_window.gd` creates one per visit, opens the shutter as they come through the
## gate and works the ledge; the visitor frees itself once out of sight.
## Each person is rolled (`roll_person`): build, name, hairdo, hair colour, beard, skin and
## clothes, picked from the kit of meshes in `models/visitor.blend` (built by
## `scripts/blender/build_visitor.py`). Lit like the outdoor scenery, by the day cycle
## (`outdoor_scenery.gd`), not the workshop lights. Takes no clicks.
## World units, 1 unit = 0.2 m; the model is authored in metres.
## Through the yard gate, in view of the window.
signal approaching
signal arrived
## Let go of what they carried, on the outer ledge.
signal released
## Lifted the offered parcel off the ledge.
signal grabbed
signal gone

const SCENE = preload("res://assets/visitor.glb")
const SCENERY_SHADER = preload("res://shaders/scenery.gdshader")
const PEN_FONT = preload("res://assets/fonts/Caveat-Variable.ttf")
const METRE := 5.0
## From build_visitor.py: the in-place walk cycles' ground speed and the ledge timings.
const WALK_SPEED := 0.95 * METRE
const RELEASE_TIME := 30.0 / 24.0
const HAND_OVER_TIME := 60.0 / 24.0
const GRAB_TIME := 20.0 / 24.0
const TAKE_BACK_TIME := 48.0 / 24.0
## At the ledge before handing over or taking back: long enough to read what they say.
const PAUSE_TIME := 2.4
## A moment at the ledge before turning to go.
const LINGER_TIME := 0.7
const TURN_TIME := 0.9
const BLEND := 0.25
## Route distance from the lane to just inside the gate.
const GATE_DISTANCE := 4.0
## Halfway up the stepping stones (0.2 proud of the lawn at `outdoor_scenery.YARD_TOP`); the
## hand-over is authored for the ledge top 0.88 m above this.
const GROUND_Y := -4.5 + 0.1
## On the first stepping stone, 0.52 m back from the parcel's spot on the outer ledge
## (`delivery_window.OUTSIDE_X`), facing the hatch.
const STAND := Vector2(39.6, -7.0)
## From the lane beyond the fence, in through the gate (build_outdoor_scenery.py GATE).
const LANE := [Vector2(81.0, -2.0), Vector2(77.5, -2.2)]
## Stepping stone centres along the yard path, gate end first (build_outdoor_scenery.py).
const STONES := [Vector2(74.4, -2.30), Vector2(69.2, -4.80), Vector2(64.0, -6.53), Vector2(58.8, -8.94),
	Vector2(53.6, -8.51), Vector2(48.4, -5.87), Vector2(43.2, -4.88)]
## Off along the shop wall and round its side, out of the window's view.
const EXIT := [Vector2(39.6, -7.0), Vector2(41.8, -3.0), Vector2(42.6, 6.0), Vector2(41.6, 16.0), Vector2(40.0, 28.0)]
const LOOPS := ["walk_carry", "walk_empty", "idle_carry", "idle", "walk_upright", "walk_carry_upright", "idle_upright",
	"idle_carry_upright"]
const MOODS := ["sad", "happy", "neutral", "grumpy"]
## Meshes of the kit, by the person's build.
const BODIES := {"woman": "Body_F", "man": "Body_M"}
## Hairdos with how often each build wears them.
const STYLES := {
	"short": {"woman": 2, "man": 4}, "buzz": {"woman": 1, "man": 3}, "bald": {"woman": 0.3, "man": 2},
	"long": {"woman": 4, "man": 1}, "bob": {"woman": 3, "man": 0.5}, "ponytail": {"woman": 3, "man": 1},
	"bun": {"woman": 3, "man": 0.7}, "curly": {"woman": 2, "man": 2}, "spiky": {"woman": 1, "man": 2}}
## Hair colours with weights: natural shades, greys, and the odd bold dye.
const HAIR_COLOURS := {"2a211c": 6, "4a3426": 6, "7a5233": 5, "8a3b1e": 2, "b5562a": 2, "c9a25a": 4, "e0d4b0": 2,
	"9a9a9a": 3, "e6e2da": 2, "3f9c9a": 0.5, "d0688f": 0.5, "7b5aa6": 0.5}
const PALETTE := {
	"Skin": ["f1c7a8", "e0ac8a", "c68b65", "9a6748", "6e4630"],
	"Shirt": ["6f8fb0", "8a6e9e", "b5674f", "5f8a6a", "c49a4a", "7c7f86", "9e5462", "4f6d7a", "d8c9a3", "2f4858"],
	"Pants": ["3d4352", "4a4038", "2f3a30", "5b5048", "2c2f36", "6b5a45"],
	"Shoes": ["2b2724", "5a3d2c", "3a3f47", "7a6a5a", "b8b2a6"],
}
const NAMES := {
	"woman": ["Priya", "Elena", "Aisha", "Mei", "Fatima", "Grace", "Noor", "Yuki", "Rosa", "Ingrid", "Amara", "Sofia", "Hana", "Leila"],
	"man": ["Marcus", "Tomasz", "Jonah", "Diego", "Lukas", "Ben", "Ivan", "Kwame", "Mateo", "Omar", "Felix", "Hiro", "Arjun", "Theo"],
	"either": ["Sam", "Ola", "Alex", "Robin", "Kai", "Jordan"],
}
const BEARD_CHANCE := 0.35
const BUBBLE_INK := Color("1f3a8f")
const BUBBLE_PAPER := Color("fbf7ec")
## Text width before it wraps, in pixels at the bubble's font size.
const BUBBLE_WRAP := 520.0

var model: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D
var carry_bone := -1
var scenery: Node3D
## Material name -> the scenery-lit material that replaces it.
var looks := {}
## Kit pieces by mesh name.
var pieces := {}
var route := Curve3D.new()
var exit_route := Curve3D.new()
var person := {}
## "drop" or "collect".
var mode := "drop"
var mood := "sad"
var line := ""
## What is in their hands: the parcel, a gift tray, or the parcel they collected.
var parcel: Node3D
## The parcel waiting on the ledge for them to take back (set by the hatch).
var offered: Node3D
var collected := false
## Time scale for everything they do; `delivery_window.gd` hurries them in tests.
var pace := 1.0
## "", "arriving", "waiting" (at the ledge), "handing", "taking", "lingering", "turning", "leaving".
var state := ""
## Set while the shutter is up and the ledge is theirs to use.
var ledge_open := false
var announced := false
## Route distance walked in the current direction.
var travelled := 0.0
var clock := 0.0
var turn_from := 0.0
var bubble: Node3D
var bubble_label: Label3D

## A random neighbour: `family` is their household's surname (empty for a walk-in). `previous`
## is the last person rolled; the next one never shares their hairdo or hair colour.
static func roll_person(rng: RandomNumberGenerator, family: String, previous: Dictionary = {}) -> Dictionary:
	var gender := "woman" if rng.randf() < 0.5 else "man"
	var names: Array = NAMES[gender] + NAMES.either
	var first: String = names[rng.randi_range(0, names.size() - 1)]
	var styles := {}
	for style in STYLES:
		if style != previous.get("hair", ""): styles[style] = STYLES[style][gender]
	var colours := HAIR_COLOURS.duplicate()
	colours.erase(previous.get("hair_colour", ""))
	var result := {"gender": gender, "first": first, "name": first if family == "" else "%s %s" % [first, family], "family": family,
		"hair": weighted(rng, styles), "hair_colour": weighted(rng, colours), "beard": gender == "man" and rng.randf() < BEARD_CHANCE}
	for id in PALETTE:
		var choices: Array = PALETTE[id]
		result[id.to_lower()] = choices[rng.randi_range(0, choices.size() - 1)]
	return result

static func weighted(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for key in weights: total += weights[key]
	var roll := rng.randf() * total
	for key in weights:
		roll -= weights[key]
		if roll <= 0.0: return key
	return weights.keys().back()

func configure(outdoors: Node3D) -> void:
	scenery = outdoors
	model = SCENE.instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * METRE
	add_child(model)
	player = model.find_child("AnimationPlayer", true, false)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	carry_bone = skeleton.find_bone("carry")
	# Stepped from `_process`, so a carried parcel always follows this frame's hands.
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for id in LOOPS: player.get_animation(id).loop_mode = Animation.LOOP_LINEAR
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		pieces[String(mesh.name)] = mesh
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for index in mesh.mesh.get_surface_count():
			var authored: BaseMaterial3D = mesh.mesh.surface_get_material(index)
			var id := authored.resource_name
			if not looks.has(id):
				var look := ShaderMaterial.new()
				look.shader = SCENERY_SHADER
				look.set_shader_parameter("facet_strength", 1.0)
				look.set_shader_parameter("wrap", 0.9)
				look.set_shader_parameter("ground_lift", 0.6)
				look.set_shader_parameter("tint", authored.albedo_color)
				looks[id] = look
				# The day cycle lights them with the rest of the outdoors.
				if scenery != null: scenery.materials.append(look)
			mesh.set_surface_override_material(index, looks[id])
	smooth_route(route, LANE + STONES + [STAND])
	smooth_route(exit_route, EXIT)
	build_bubble()
	visible = false
	set_process(false)

func _exit_tree() -> void:
	if scenery == null: return
	for look in looks.values(): scenery.materials.erase(look)

## Catmull-Rom through `points`: a path that curves from stone to stone.
static func smooth_route(curve: Curve3D, waypoints: Array) -> void:
	var points: Array[Vector2] = []
	points.assign(waypoints)
	for index in points.size():
		var handle := Vector2.ZERO
		if index > 0 and index < points.size() - 1: handle = (points[index + 1] - points[index - 1]) / 6.0
		curve.add_point(flat(points[index]), -flat(handle), flat(handle))
	curve.bake_interval = 0.25

static func flat(point: Vector2) -> Vector3:
	return Vector3(point.x, 0.0, point.y)

## Shows the kit pieces that make up `who` and gives them their colours.
func dress(who: Dictionary) -> void:
	person = who
	var shown := ["Head", BODIES[who.get("gender", "man")], "Hair_" + String(who.get("hair", "short"))]
	if who.get("beard", false): shown.append("Beard")
	if who.get("gender", "") == "woman": shown.append("Lashes")
	for id in pieces:
		if not String(id).begins_with("Face_"): pieces[id].visible = id in shown
	looks.Hair.set_shader_parameter("tint", Color(who.get("hair_colour", "4a3426")))
	for id in PALETTE:
		looks[id].set_shader_parameter("tint", Color(who.get(id.to_lower(), PALETTE[id][0])))
	# Eyelids are always a shade darker than the skin.
	looks.Lid.set_shader_parameter("tint", looks.Skin.get_shader_parameter("tint").darkened(0.12))
	set_mood(mood)

func set_mood(feeling: String) -> void:
	mood = feeling
	for id in MOODS: pieces["Face_" + id].visible = id == feeling

## Sets off from the lane. "drop": `item` is the parcel they bring, `line` what they will say and
## they are sad. "collect": `item` is an optional gift to hand over first, and `feeling` shows on
## their face once they reach the ledge.
func visit(who: Dictionary, purpose: String, says := "", feeling := "sad", item: Node3D = null) -> void:
	mode = purpose
	line = says
	parcel = item
	offered = null
	collected = false
	ledge_open = false
	announced = false
	travelled = 0.0
	state = "arriving"
	mood = "sad" if mode == "drop" else "neutral"
	dress(who)
	if mode == "collect": mood = feeling
	visible = true
	set_process(true)
	place(route, 0.0)
	rotation.y = heading(route, 0.0, 1.0)
	player.play(walk_animation())
	player.advance(0.0)
	follow_hands()

func walk_animation() -> String:
	if mode == "drop": return "walk_carry" if parcel != null else "walk_empty"
	if parcel != null and collected and mood == "grumpy": return "walk_carry"
	return "walk_carry_upright" if parcel != null else "walk_upright"

func idle_animation() -> String:
	if mode == "drop": return "idle_carry" if parcel != null else "idle"
	return "idle_carry_upright" if parcel != null else "idle_upright"

## At the ledge with the shutter open: lean in, set what they carry down, push it, let go.
func hand_over() -> void:
	state = "handing"
	clock = 0.0
	rotation.y = -PI * 0.5
	player.play("hand_over", 0.2)

## Lean in and lift the offered parcel off the ledge.
func take_back() -> void:
	state = "taking"
	clock = 0.0
	rotation.y = -PI * 0.5
	player.play("take_back", 0.2)

func leave() -> void:
	state = "lingering"
	clock = 0.0
	player.play(idle_animation(), BLEND)

func _process(delta: float) -> void:
	var step := delta * pace
	player.advance(step)
	match state:
		"arriving":
			var length := route.get_baked_length()
			travelled = minf(travelled + WALK_SPEED * step, length)
			place(route, travelled)
			face(heading(route, travelled, 1.0), step)
			if not announced and travelled >= GATE_DISTANCE:
				announced = true
				approaching.emit()
			if travelled >= length:
				state = "waiting"
				clock = 0.0
				set_mood(mood)
				player.play(idle_animation(), BLEND)
				if line != "": say(line)
				arrived.emit()
		"waiting":
			clock += step
			face(-PI * 0.5, step)
			if ledge_open and clock >= PAUSE_TIME:
				if parcel != null and not collected: hand_over()
				elif offered != null: take_back()
				elif mode == "drop" or collected: leave()
		"handing":
			clock += step
			if parcel != null and clock >= RELEASE_TIME:
				follow_hands()
				parcel = null
				released.emit()
			if clock >= HAND_OVER_TIME:
				if mode == "collect" and not collected:
					# Their gift is in; now they wait for their parcel to come out.
					state = "waiting"
					clock = PAUSE_TIME
					ledge_open = offered != null
					player.play(idle_animation(), BLEND)
				else:
					leave()
		"taking":
			clock += step
			if offered != null and clock >= GRAB_TIME:
				parcel = offered
				offered = null
				collected = true
				grabbed.emit()
			if clock >= TAKE_BACK_TIME: leave()
		"lingering":
			clock += step
			if clock >= LINGER_TIME:
				state = "turning"
				clock = 0.0
				turn_from = rotation.y
				hush()
				player.play(walk_animation(), BLEND)
		"turning":
			clock += step
			rotation.y = lerp_angle(turn_from, heading(exit_route, 0.0, 1.0), smoothstep(0.0, 1.0, clock / TURN_TIME))
			if clock >= TURN_TIME:
				state = "leaving"
				travelled = 0.0
		"leaving":
			var length := exit_route.get_baked_length()
			travelled = minf(travelled + WALK_SPEED * step, length)
			place(exit_route, travelled)
			face(heading(exit_route, travelled, 1.0), step)
			if travelled >= length:
				state = ""
				gone.emit()
				queue_free()
				return
	follow_hands()

## Stands on `curve`, `distance` along it.
func place(curve: Curve3D, distance: float) -> void:
	var at := curve.sample_baked(distance, true)
	global_position = Vector3(at.x, GROUND_Y, at.z)

## The yaw that faces along `curve` at `distance`, forward (+1) or back (-1).
func heading(curve: Curve3D, distance: float, direction: float) -> float:
	var length := curve.get_baked_length()
	var ahead := curve.sample_baked(clampf(distance + 0.8, 0.0, length), true) - curve.sample_baked(clampf(distance - 0.8, 0.0, length), true)
	ahead *= direction
	# The model faces +Z.
	return atan2(ahead.x, ahead.z)

func face(yaw: float, step: float) -> void:
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-7.0 * step))

## What they carry rides on the `carry` bone (its bottom centre), square to the visitor.
func follow_hands() -> void:
	if parcel == null: return
	var socket := skeleton.global_transform * skeleton.get_bone_global_pose(carry_bone).origin
	parcel.global_transform = Transform3D(global_basis, socket)

func walking() -> bool:
	return state != ""

# --- speech bubble ----------------------------------------------------------------------------

## A paper bubble above their head, handwritten, always turned to the viewer.
func build_bubble() -> void:
	bubble = Node3D.new()
	bubble.name = "SpeechBubble"
	bubble.position = Vector3(0, 2.2 * METRE, 0)
	add_child(bubble)
	var paper := MeshInstance3D.new()
	paper.name = "Paper"
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(BUBBLE_PAPER, 0.96)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.material_override = material
	bubble.add_child(paper)
	bubble_label = Label3D.new()
	bubble_label.name = "Words"
	bubble_label.font = PEN_FONT
	bubble_label.font_size = 64
	bubble_label.pixel_size = 0.0075
	bubble_label.modulate = BUBBLE_INK
	bubble_label.outline_size = 0
	bubble_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble_label.width = BUBBLE_WRAP
	bubble_label.render_priority = 1
	bubble_label.double_sided = true
	bubble.add_child(bubble_label)
	bubble.visible = false

## Shows `words` in the bubble, sized to fit them.
func say(words: String) -> void:
	bubble_label.text = words
	var size := PEN_FONT.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_CENTER, BUBBLE_WRAP, bubble_label.font_size,
		-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND) * bubble_label.pixel_size
	var paper: MeshInstance3D = bubble.get_node("Paper")
	paper.mesh = bubble_mesh(size + Vector2(0.9, 0.6))
	bubble.visible = true

func hush() -> void:
	bubble.visible = false

## A rounded rectangle with a little tail pointing down at the speaker.
static func bubble_mesh(size: Vector2) -> ArrayMesh:
	var outline: Array[Vector2] = []
	var radius := minf(0.5, minf(size.x, size.y) * 0.4)
	var half := size * 0.5 - Vector2(radius, radius)
	for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var start: float = atan2(corner.y, corner.x) - PI * 0.25
		for step in range(5):
			var angle: float = start + PI * 0.5 * step / 4.0
			outline.append(Vector2(half.x * corner.x, half.y * corner.y) + Vector2(cos(angle), sin(angle)) * radius)
	var tools := SurfaceTool.new()
	tools.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in outline.size():
		for point in [Vector2.ZERO, outline[index], outline[(index + 1) % outline.size()]]:
			tools.add_vertex(Vector3(point.x, point.y, 0.0))
	var bottom := -size.y * 0.5
	for point in [Vector2(-0.35, bottom + 0.05), Vector2(0.15, bottom + 0.05), Vector2(-0.2, bottom - 0.55)]:
		tools.add_vertex(Vector3(point.x, point.y, 0.0))
	return tools.commit()
