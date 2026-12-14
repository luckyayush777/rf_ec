extends Node
## Cable, fastener and assembly state. Every entry point checks rules and action guards.
const GameMode = preload("res://scripts/game_mode.gd")
const Contract = preload("res://scripts/asset_contract.gd")
const AudioMix = preload("res://scripts/audio_mix.gd")
## The fan cable's connector latching into the board header; unplugging plays it lower.
const CABLE_SOUND = preload("res://assets/sounds/fan_cable_click.wav")
const CABLE_GAIN_DB := -6.0
const UNPLUG_PITCH := 0.8
signal changed
signal notice(text: String)
## An assembly left, or returned to, its mounted home. Contact faces react to these.
signal assembly_detached(id: String)
signal assembly_seated(id: String)

var contract: Dictionary
var rules: RefCounted
var world: Node3D
var camera: Camera3D
var can_use: Callable
var get_tool: Callable
var removed: Array = []
var stored: Array = []
var held_part := ""
var held_center := Vector3.ZERO
var held_radius := 2.0
var held_zoom := 1.0
var cable_connected := true
var cable_progress := 0.0
var moving := false
var active_screw := ""
var turns: Dictionary = {}
var fan_screws: Array = []
var cooler_screws: Array = []
var screw_seats: Dictionary = {}
var wires: Array = []
var motion: Tween
var muted := false
var audio: AudioStreamPlayer
var cable_audio: AudioStreamPlayer
## True while the debug reassembly seats parts, so seating feedback stays quiet.
var debug_seating := false
## Tray slots in RepairDesk space (scenes/repair_desk.tscn): four per row under the FAN and COOLER labels.
const TRAY_FIRST_SLOT_X := 3.1
const TRAY_SLOT_SPACING := 0.48
const TRAY_FAN_ROW_Z := 3.38
const TRAY_COOLER_ROW_Z := 4.12
## Space between parts laid out by the debug disassembly.
const DEBUG_LAYOUT_GAP := 0.3
## Controller guard for part state the rules do not track (a fan's pulled rotor); returns a reason or "".
var refit_block: Callable = func(_id: String) -> String: return ""
## Same for taking a screw out: megacorp glue over its head (gpu_glue.gd); returns a reason or "".
var screw_block: Callable = func(_id: String) -> String: return ""
## Tools that drive one screw at a time; the service rules know both as the screwdriver. The
## electric one turns ELECTRIC_SPEED times faster, to a motor whine.
const DRIVERS := ["screwdriver", "electric-screwdriver"]
const ELECTRIC := "electric-screwdriver"
const ELECTRIC_SPEED := 3.0
## Which face is being serviced during powered removal.
var plate_refitting := false
var plate_rear := false

func plate_screws() -> Array:
	return cooler_screws if plate_rear else fan_screws

const PLATE := "screw-plate"
const PLATE_TIME := 1.6
## The first share of PLATE_TIME the plate spends settling onto the shroud before its bits turn.
const PLATE_SEAT := 0.2
## Height of the plate's origin over the screw heads' seats when its bit tips touch them.
const PLATE_REST := 0.56
## 0 to 1 while the plate is backing the screws out; -1 otherwise.
var plate_progress := -1.0
var plate_click: AudioStreamPlayer
var motor_audio: AudioStreamPlayer
var busy: bool:
	get: return moving or not active_screw.is_empty() or plate_progress >= 0.0

func configure(parts: Dictionary, evaluator: RefCounted, scene: Node3D, view_camera: Camera3D, allowed: Callable, tool: Callable) -> void:
	contract = parts
	rules = evaluator
	world = scene
	camera = view_camera
	can_use = allowed
	get_tool = tool
	for definition in contract.service_parts:
		if definition.kind != "assembly": continue
		contract.objects[definition.id].set_meta("action", "assembly")
		contract.objects[definition.id].set_meta("part_id", definition.id)
		var screws: Array = []
		for id in definition.requires:
			if rules.parts[id].kind == "fastener": screws.append(id)
		if definition.id == "fan-assembly": fan_screws = screws
		if definition.id == "cooler-assembly": cooler_screws = screws
	for id in ["fan-plug", "board-fan-socket", "fan-cable"]:
		contract.objects[id].set_meta("action", "cable")
	for id in fan_screws + cooler_screws:
		contract.objects[id].set_meta("action", "screw")
		contract.objects[id].set_meta("part_id", id)
		create_screw_seat(id)
	for index in range(2):
		var id := "fan-positive-wire" if index == 0 else "fan-ground-wire"
		var wire: MeshInstance3D = contract.objects[id]
		wires.append({"node": wire, "mesh": wire.mesh, "end": Vector3(2.54, 0.244 if index == 0 else 0.205, 0.39)})
	audio = AudioStreamPlayer.new()
	audio.stream = preload("res://assets/manual-screwdriver.wav")
	audio.volume_db = -4.0
	audio.bus = AudioMix.SCREWDRIVER
	add_child(audio)
	motor_audio = AudioStreamPlayer.new()
	motor_audio.name = "DriverMotor"
	motor_audio.stream = make_motor_stream()
	motor_audio.volume_db = -10.0
	motor_audio.bus = AudioMix.SCREWDRIVER
	add_child(motor_audio)
	plate_click = AudioStreamPlayer.new()
	plate_click.name = "PlateLatch"
	plate_click.stream = CABLE_SOUND
	plate_click.pitch_scale = 1.2
	plate_click.volume_db = CABLE_GAIN_DB
	plate_click.bus = AudioMix.SCREWDRIVER
	add_child(plate_click)
	cable_audio = AudioStreamPlayer.new()
	cable_audio.name = "FanCableSound"
	cable_audio.stream = CABLE_SOUND
	cable_audio.volume_db = CABLE_GAIN_DB
	cable_audio.bus = AudioMix.FAN_CABLE
	add_child(cable_audio)

func create_screw_seat(id: String) -> void:
	var home: Dictionary = contract.homes[id]
	var seat := Node3D.new()
	seat.name = id + "-seat"
	seat.transform = home.transform
	seat.set_meta("action", "screw_hole")
	seat.set_meta("part_id", id)
	home.parent.add_child(seat)
	var rim_material := StandardMaterial3D.new()
	rim_material.albedo_color = Color(0.31, 0.34, 0.36)
	rim_material.metallic = 0.65
	rim_material.roughness = 0.54
	var rim := MeshInstance3D.new()
	rim.name = "MetalRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.085
	rim_mesh.outer_radius = 0.135
	rim_mesh.material = rim_material
	rim.mesh = rim_mesh
	rim.position.y = 0.017
	seat.add_child(rim)
	var well_material := StandardMaterial3D.new()
	well_material.albedo_color = Color(0.027, 0.031, 0.034)
	well_material.roughness = 1.0
	var well := MeshInstance3D.new()
	well.name = "Recess"
	var well_mesh := CylinderMesh.new()
	well_mesh.top_radius = 0.085
	well_mesh.bottom_radius = 0.085
	well_mesh.height = 0.006
	well_mesh.material = well_material
	well.mesh = well_mesh
	well.position.y = 0.015
	seat.add_child(well)
	screw_seats[id] = seat

func debug_disassemble() -> bool:
	if not GameMode.dev() or busy or not can_use.call(): return false
	# Normalize partial service too: paused turns and stored/placed assemblies end
	# in the same fully separated, refittable layout.
	audio.stop()
	active_screw = ""
	turns.clear()
	removed.clear()
	stored.clear()
	held_part = ""
	cable_connected = false
	apply_cable_pose(1.0)
	for id in fan_screws + cooler_screws:
		var part: Node3D = contract.objects[id]
		part.reparent(world, true)
		part.global_transform = tray_slot(id, part)
		removed.append(id)
	# Lay the parts out on the mat beside the card: heatsink nearest (it refits first), then fan.
	var mat: MeshInstance3D = world.get_node("RepairDesk/Mat")
	var mat_top: float = (mat.global_transform * mat.get_aabb()).end.y
	var card: AABB = contract.objects["gpu"].global_transform * Contract.bounds_in(contract.objects["gpu"])
	var edge := card.position.x - DEBUG_LAYOUT_GAP
	for id in ["cooler-assembly", "fan-assembly"]:
		edge = debug_place_assembly(id, edge, card.get_center().z, mat_top) - DEBUG_LAYOUT_GAP
	changed.emit()
	notice.emit("Debug: GPU fully disassembled. Refit the heatsink, then fan, screws and cable.")
	return true

## Inverse of debug_disassemble from any partial state: heatsink then fan seated (so paste and
## bearing react as on a normal refit), every screw tightened home and the cable plugged in.
## `anywhere` skips the reach check (the debug fix-and-return works from the Escape menu).
func debug_reassemble(anywhere := false) -> bool:
	if not GameMode.dev() or busy or (not anywhere and not can_use.call()): return false
	for id in ["cooler-assembly", "fan-assembly"]:
		if id in removed and refit_block.call(id) != "": return false
	audio.stop()
	active_screw = ""
	turns.clear()
	held_part = ""
	stored.clear()
	var seated: Array = []
	# The cooler first: it is the fan's home parent.
	for id in ["cooler-assembly", "fan-assembly"]:
		if id in removed: seated.append(id)
	for id in ["cooler-assembly", "fan-assembly"] + fan_screws + cooler_screws:
		var part: Node3D = contract.objects[id]
		part.reparent(contract.homes[id].parent, true)
		part.transform = contract.homes[id].transform
		part.visible = true
	removed.clear()
	cable_connected = true
	apply_cable_pose(0.0)
	debug_seating = true
	for id in seated: assembly_seated.emit(id)
	debug_seating = false
	changed.emit()
	notice.emit("Debug: GPU fully reassembled.")
	return true

## Places an upright assembly with its right edge at right_edge, centred on z, resting on the
## surface at top (the same 0.025 clearance as player placement). Returns its left edge.
func debug_place_assembly(id: String, right_edge: float, z: float, top: float) -> float:
	var left := lay_out(id, right_edge, z, top)
	removed.append(id)
	assembly_detached.emit(id)
	return left

func lay_out(id: String, right_edge: float, z: float, top: float) -> float:
	var part: Node3D = contract.objects[id]
	var home: Transform3D = contract.objects["gpu"].global_transform * contract.homes["cooler-assembly"].transform
	if id == "fan-assembly": home *= contract.homes[id].transform
	part.reparent(world, true)
	part.global_transform = home
	part.visible = true
	var bounds: AABB = part.global_transform * Contract.bounds_in(part)
	part.global_position += Vector3(right_edge - bounds.end.x, top + 0.025 - bounds.position.y, z - bounds.get_center().z)
	return right_edge - bounds.size.x

## What is off the card, for a saved game: removed screws (they rest in the tray), stored
## assemblies, the cable, and each detached assembly's pose in RepairDesk space. A screw half
## turned counts as where it started; an assembly in hand is laid out beside the card on load.
func save_state(desk: Node3D) -> Dictionary:
	var poses := {}
	for id in removed:
		if rules.parts.get(id, {}).get("kind") == "assembly" and id not in stored and id != held_part:
			poses[id] = desk.global_transform.affine_inverse() * contract.objects[id].global_transform
	return {"removed": removed.duplicate(), "stored": stored.duplicate(), "cable_connected": cable_connected, "poses": poses}

## Takes the assembled card apart to a saved state: the heatsink before the fan (it is the fan's
## home parent), screws into their tray slots and the cable to its pose. Emits no seating
## signals; the paste and bearing restore their own state.
func load_state(data: Dictionary, desk: Node3D) -> void:
	var saved: Array = data.get("removed", [])
	var stored_ids: Array = data.get("stored", [])
	var poses: Dictionary = data.get("poses", {})
	audio.stop()
	active_screw = ""
	turns.clear()
	held_part = ""
	stored.clear()
	removed.clear()
	var mat: MeshInstance3D = world.get_node("RepairDesk/Mat")
	var card: AABB = contract.objects["gpu"].global_transform * Contract.bounds_in(contract.objects["gpu"])
	var edge := card.position.x - DEBUG_LAYOUT_GAP
	for id in ["cooler-assembly", "fan-assembly"]:
		if id not in saved: continue
		var part: Node3D = contract.objects[id]
		if id in stored_ids:
			part.reparent(world, true)
			part.visible = false
			part.global_position = Vector3(0, -100, 0)
			stored.append(id)
		elif poses.get(id) is Transform3D:
			part.reparent(world, true)
			part.global_transform = desk.global_transform * poses[id]
			part.visible = true
		else:
			edge = lay_out(id, edge, card.get_center().z, (mat.global_transform * mat.get_aabb()).end.y) - DEBUG_LAYOUT_GAP
		removed.append(id)
	for id in fan_screws + cooler_screws:
		if id not in saved: continue
		var screw: Node3D = contract.objects[id]
		screw.reparent(world, true)
		screw.global_transform = tray_slot(id, screw)
		removed.append(id)
	cable_connected = data.get("cable_connected", true)
	apply_cable_pose(0.0 if cable_connected else 1.0)
	changed.emit()

## A removed screw's resting place in the desk tray: fan screws in the FAN row, cooler screws in
## the COOLER row. Slots are authored in RepairDesk space so they follow the desk.
func tray_slot(id: String, part: Node3D) -> Transform3D:
	var fan: bool = id in fan_screws
	var index: int = (fan_screws if fan else cooler_screws).find(id)
	var basis := Basis(Vector3.BACK, PI / 2).scaled(part.global_basis.get_scale())
	var desk: Node3D = world.get_node("RepairDesk")
	var tray: MeshInstance3D = desk.get_node("Tray")
	var floor_y: float = (tray.global_transform * tray.get_aabb()).end.y
	var origin: Vector3 = tray.global_transform * Vector3(TRAY_FIRST_SLOT_X + index * TRAY_SLOT_SPACING - 3.82, 0,
		(TRAY_FAN_ROW_Z if fan else TRAY_COOLER_ROW_Z) - 3.7)
	# Rest the lying screw on the tray floor.
	origin.y = floor_y - (Transform3D(basis, Vector3.ZERO) * Contract.bounds_in(part)).position.y
	return Transform3D(basis, origin)

func decision(kind: String, id: String) -> Dictionary:
	return rules.check(kind, id, removed, {"fan-plug": cable_connected}, rule_tool())

## The equipped tool as the service rules know it: any screw driver (the plate too) is the screwdriver.
func rule_tool() -> String:
	var tool: String = get_tool.call()
	return "screwdriver" if tool in DRIVERS or tool == PLATE else tool

func toggle_cable() -> bool:
	if busy or held_part != "" or not can_use.call(): return false
	var check := decision("disconnect" if cable_connected else "connect", "fan-plug")
	if not check.allowed:
		notice.emit(check.reason)
		return false
	cable_connected = not cable_connected
	moving = true
	changed.emit()
	# The latch lets go as the plug starts to move.
	if not cable_connected: play_cable(UNPLUG_PITCH)
	motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(apply_cable_pose, cable_progress, 0.0 if cable_connected else 1.0, 0.24)
	motion.finished.connect(func():
		moving = false
		# ...and clicks home as it seats.
		if cable_connected: play_cable(1.0)
		changed.emit()
		notice.emit("Fan cable connected." if cable_connected else "Fan cable unplugged. Use a screwdriver or the screw plate on the rear screws."))
	return true

func play_cable(pitch: float) -> void:
	if muted: return
	cable_audio.pitch_scale = pitch * randf_range(0.97, 1.03)
	cable_audio.play()

func apply_cable_pose(value: float) -> void:
	cable_progress = value
	var plug: Node3D = contract.objects["fan-plug"]
	var home: Transform3D = contract.homes["fan-plug"].transform
	plug.transform = home
	plug.position += Vector3(0, 0.22, 0.58) * value
	plug.basis = home.basis * Basis(Vector3.RIGHT, -0.22 * value)
	for wire in wires:
		if is_zero_approx(value):
			wire.node.mesh = wire.mesh
			continue
		var bent := ArrayMesh.new()
		for surface in range(wire.mesh.get_surface_count()):
			var arrays: Array = wire.mesh.surface_get_arrays(surface).duplicate(true)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in range(vertices.size()):
				var weight: float = smoothstep(0.0, 1.0, 1.0 - maxf(0.0, vertices[i].distance_to(wire.end) - 0.06) / 0.7)
				vertices[i] += Vector3(0, 0.22, 0.58) * value * weight
			arrays[Mesh.ARRAY_VERTEX] = vertices
			# Regenerate normals for the bent geometry; imported originals stay untouched.
			arrays[Mesh.ARRAY_TANGENT] = null
			var temporary := ArrayMesh.new()
			temporary.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var surface_tool := SurfaceTool.new()
			surface_tool.create_from(temporary, 0)
			surface_tool.generate_normals()
			surface_tool.set_material(wire.mesh.surface_get_material(surface))
			surface_tool.commit(bent)
		wire.node.mesh = bent

func begin_screw(id: String) -> bool:
	if busy or not can_use.call() or id not in fan_screws + cooler_screws: return false
	if get_tool.call() == PLATE:
		notice.emit("Click the fan shroud or back plate in focus. Single screws need a screwdriver.")
		return false
	var reinstall: bool = id in removed
	var check := decision("refit" if reinstall else "remove", id)
	if not check.allowed:
		notice.emit(check.reason)
		return false
	var sealed: String = "" if reinstall else screw_block.call(id)
	if sealed != "":
		notice.emit(sealed)
		return false
	if not turns.has(id):
		turns[id] = {"progress": 0.0, "reinstall": reinstall, "from": contract.objects[id].global_transform}
		if reinstall:
			# Place the screw at its seat immediately; the hold only drives its thread.
			var part: Node3D = contract.objects[id]
			part.reparent(contract.homes[id].parent, true)
			part.transform = contract.homes[id].transform
			part.position += part.basis.y * 0.34
	active_screw = id
	changed.emit()
	notice.emit("Hold to %s %s. Release to pause." % ["tighten" if reinstall else "remove", id.replace("-", " ")])
	return true

func end_screw() -> void:
	if active_screw.is_empty(): return
	var id := active_screw
	active_screw = ""
	audio.stop()
	motor_audio.stop()
	changed.emit()
	notice.emit("%s: %d%% \u2014 hold the same screw to continue." % [id.replace("-", " "), roundi(turns[id].progress * 100)])

func advance_turn(delta: float) -> void:
	if active_screw.is_empty(): return
	var id := active_screw
	var turn: Dictionary = turns[id]
	var speed := ELECTRIC_SPEED if get_tool.call() == ELECTRIC else 1.0
	turn.progress = minf(1.0, turn.progress + maxf(0.0, delta) * speed / 1.5)
	pose_screw(id, turn.progress, turn.reinstall)
	changed.emit()
	if turn.progress >= 1.0:
		complete_screw(id)

## A screw `progress` of the way out of its seat (or back in, with `reinstall`), turning as it goes.
func pose_screw(id: String, progress: float, reinstall := false) -> void:
	var part: Node3D = contract.objects[id]
	var home: Transform3D = contract.homes[id].transform
	var out := 1.0 - progress if reinstall else progress
	part.transform = home
	part.position += home.basis.y * 0.34 * out
	part.basis = home.basis * Basis(Vector3.UP, (-1.0 if reinstall else 1.0) * TAU * 3 * progress)

func plate_block(rear := false) -> String:
	if busy or not can_use.call(): return "Finish what you are doing first."
	var screws := cooler_screws if rear else fan_screws
	if rear and cable_connected and not cooler_screws.all(func(id): return id in removed): return "Unplug the fan cable by hand before removing the back plate screws."
	if screws.size() != 4: return "This screw pattern does not fit the plate."
	var refitting: bool = screws[0] in removed
	for id in screws:
		if (id in removed) != refitting: return "Mixed screw set. Use a screwdriver for the rest."
		if turns.has(id): return "Finish turning the loose screw with a screwdriver first."
		var check := decision("refit" if refitting else "remove", id)
		if not check.allowed: return check.reason
		var sealed: String = "" if refitting else screw_block.call(id)
		if sealed != "": return sealed
	return ""

func stick_plate(rear := false) -> bool:
	if get_tool.call() != PLATE: return false
	var reason := plate_block(rear)
	if reason != "":
		notice.emit(reason)
		return false
	plate_rear = rear
	plate_refitting = plate_screws()[0] in removed
	if plate_refitting:
		for id in plate_screws():
			var part: Node3D = contract.objects[id]
			part.reparent(contract.homes[id].parent, true)
			pose_screw(id, 0.0, true)
	if rear and not muted: plate_click.play()
	plate_progress = 0.0
	changed.emit()
	notice.emit("Tightening all four screws together." if plate_refitting else "Removing all four screws together.")
	return true

func advance_plate(delta: float) -> void:
	if plate_progress < 0.0: return
	plate_progress = minf(1.0, plate_progress + maxf(0.0, delta) / PLATE_TIME)
	for id in plate_screws(): pose_screw(id, plate_turn(), plate_refitting)
	changed.emit()
	if plate_progress >= 1.0: complete_plate()

## How far the plate's bits have backed the screws out: none while it settles on the shroud.
func plate_turn() -> float:
	return clampf((plate_progress - PLATE_SEAT) / (1.0 - PLATE_SEAT), 0.0, 1.0) if plate_progress >= 0.0 else 0.0

## Use the original seats even as the screws turn. Rear screws point out of the opposite face.
func plate_frame(rear := plate_rear) -> Transform3D:
	var screws := cooler_screws if rear else fan_screws
	var first: Transform3D = contract.homes[screws[0]].transform
	var center := Vector3.ZERO
	for id in screws: center += contract.homes[id].transform.origin
	return Transform3D(first.basis.orthonormalized(), center / screws.size())

func plate_seat(rear := plate_rear) -> Transform3D:
	var screws := cooler_screws if rear else fan_screws
	var parent: Node3D = contract.homes[screws[0]].parent
	return parent.global_transform * plate_frame(rear).translated_local(Vector3.UP * PLATE_REST)

func complete_plate() -> void:
	plate_progress = -1.0
	motor_audio.stop()
	if plate_refitting:
		for id in plate_screws():
			contract.objects[id].transform = contract.homes[id].transform
			removed.erase(id)
		plate_refitting = false
		changed.emit()
		notice.emit("All four screws tightened.")
		return
	var flights: Array = []
	for id in plate_screws():
		removed.append(id)
		var part: Node3D = contract.objects[id]
		part.reparent(world, true)
		flights.append([part, part.global_transform, tray_slot(id, part)])
	moving = true
	changed.emit()
	motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(func(t: float):
		for flight in flights:
			flight[0].global_transform = flight[1].interpolate_with(flight[2], t)
			flight[0].global_position.y += sin(PI * t) * 0.7, 0.0, 1.0, 0.68)
	motion.finished.connect(func():
		for flight in flights: flight[0].global_transform = flight[2]
		moving = false
		changed.emit()
		notice.emit("Four back plate screws in the tray." if plate_rear else "Four fan screws in the tray. Check the cable is unplugged, then lift the fan off."))

func complete_screw(id: String) -> void:
	var part: Node3D = contract.objects[id]
	var reinstall: bool = turns[id].reinstall
	turns.erase(id)
	active_screw = ""
	audio.stop()
	motor_audio.stop()
	if reinstall:
		part.reparent(contract.homes[id].parent, true)
		part.transform = contract.homes[id].transform
		removed.erase(id)
		changed.emit()
		notice.emit(id.replace("-", " ").capitalize() + " refitted.")
		return
	removed.append(id)
	part.reparent(world, true)
	var destination := tray_slot(id, part)
	var origin := part.global_transform
	moving = true
	changed.emit()
	motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(func(t: float):
		part.global_transform = origin.interpolate_with(destination, t)
		part.global_position.y += sin(PI * t) * 0.7, 0.0, 1.0, 0.68)
	motion.finished.connect(func():
		part.global_transform = destination
		moving = false
		changed.emit()
		notice.emit(id.replace("-", " ").capitalize() + " in tray. Hold it with the screwdriver to refit."))

func held_position(basis: Basis) -> Vector3:
	var offset := preload("res://scripts/held_part_pose.gd").center_offset(camera, held_radius, held_zoom)
	return camera.global_transform * offset - basis * held_center

func lift_assembly(id: String) -> bool:
	if busy or held_part != "" or not can_use.call() or rules.parts.get(id, {}).get("kind") != "assembly" or not contract.objects.has(id): return false
	var already_removed: bool = id in removed
	var check := decision("inspect" if already_removed and get_tool.call() != "" else "pickup" if already_removed else "remove", id)
	if not check.allowed:
		notice.emit(check.reason)
		return false
	var part: Node3D = contract.objects[id]
	var was_stored: bool = id in stored
	if not already_removed:
		removed.append(id)
		assembly_detached.emit(id)
	stored.erase(id)
	part.visible = true
	part.reparent(world, true)
	var bounds: AABB = Contract.bounds_in(part)
	held_center = bounds.get_center()
	held_radius = (bounds.size * part.global_basis.get_scale()).length() * 0.5
	held_zoom = 1.0
	held_part = id
	var facing := camera.global_basis * Basis.from_euler(Vector3(0.95, -0.12, -0.08)).scaled(part.global_basis.get_scale())
	var destination := Transform3D(facing, held_position(facing))
	if was_stored: part.global_position = destination.origin + Vector3(0, -0.4, 0)
	animate_assembly(part, destination, func(): notice.emit("%s lifted. Drag to rotate; click a clear table spot to place it, or use Refit." % assembly_name(id)))
	return true

func assembly_name(id: String) -> String:
	return "Fan and cable" if id == "fan-assembly" else "Heatsink and cooler" if id == "cooler-assembly" else id.replace("-", " ").capitalize()

func animate_assembly(part: Node3D, destination: Transform3D, done: Callable) -> void:
	moving = true
	changed.emit()
	var origin := part.global_transform
	motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(func(t: float):
		part.global_transform = origin.interpolate_with(destination, t)
		part.global_position.y += sin(PI * t) * 0.5, 0.0, 1.0, 0.45)
	motion.finished.connect(func():
		part.global_transform = destination
		moving = false
		changed.emit()
		done.call())

func rotate_held(relative: Vector2) -> void:
	if held_part == "" or busy: return
	var part: Node3D = contract.objects[held_part]
	part.global_basis = (Basis(camera.global_basis.y.normalized(), relative.x * 0.009)
		* Basis(camera.global_basis.x.normalized(), relative.y * 0.009) * part.global_basis).orthonormalized().scaled(part.global_basis.get_scale())

func zoom_held(factor: float) -> void:
	if held_part != "" and not busy: held_zoom = clampf(held_zoom * factor, 0.5, 1.5)

func placement_for(point: Vector3, obstacles: Array) -> Dictionary:
	if held_part == "" or busy: return {}
	var part: Node3D = contract.objects[held_part]
	var original := part.global_transform
	var home: Dictionary = contract.homes[held_part]
	var upright: Basis = home.parent.global_basis * home.transform.basis
	part.global_transform = Transform3D(upright, original.origin)
	var bounds: AABB = part.global_transform * Contract.bounds_in(part)
	part.global_transform = original
	var offset := point - bounds.get_center()
	offset.y = point.y + 0.025 - bounds.position.y
	var proposed := AABB(bounds.position + offset, bounds.size)
	var allowed: bool = Contract.fits_table(proposed, world.get_node("RepairDesk/Tabletop"))
	for obstacle in obstacles:
		if proposed.intersects(obstacle.grow(0.08)): allowed = false
	return {"allowed": allowed, "destination": Transform3D(upright, original.origin + offset)}

func place_assembly(point: Vector3, obstacles: Array) -> bool:
	if held_part == "" or busy or not can_use.call(): return false
	var placement := placement_for(point, obstacles)
	if not placement.allowed:
		notice.emit("Choose a clear table spot with room for the whole assembly.")
		return false
	var part: Node3D = contract.objects[held_part]
	animate_assembly(part, placement.destination, func():
		held_part = ""
		world.inspection.play_set_down()
		changed.emit()
		notice.emit("Assembly on the table. Click it to pick it up, or use Refit to mount it."))
	return true

func store_assembly() -> bool:
	if held_part == "" or busy or not can_use.call(): return false
	if get_tool.call() != "":
		notice.emit("Return the tool before storing the assembly.")
		return false
	var id := held_part
	var part: Node3D = contract.objects[id]
	part.visible = false
	part.global_position = Vector3(0, -100, 0)
	stored.append(id)
	held_part = ""
	changed.emit()
	notice.emit("%s stored. Use its lift button to retrieve it." % assembly_name(id))
	return true

func refit_assembly() -> bool:
	if busy or not can_use.call(): return false
	if get_tool.call() != "":
		notice.emit("Return the tool before refitting the assembly.")
		return false
	var id := held_part if held_part != "" else "cooler-assembly" if "cooler-assembly" in removed else "fan-assembly" if "fan-assembly" in removed else ""
	if id == "": return false
	var check := decision("refit", id)
	if not check.allowed:
		notice.emit(check.reason)
		return false
	var blocked: String = refit_block.call(id)
	if blocked != "":
		notice.emit(blocked)
		return false
	var part: Node3D = contract.objects[id]
	var home: Dictionary = contract.homes[id]
	var destination: Transform3D = home.parent.global_transform * home.transform
	if id in stored: part.global_transform = Transform3D(destination.basis, destination.origin + Vector3(0, 0.5, 0))
	part.visible = true
	stored.erase(id)
	animate_assembly(part, destination, func():
		part.reparent(home.parent, true)
		part.transform = home.transform
		removed.erase(id)
		held_part = ""
		changed.emit()
		notice.emit("%s seated. Refit its screws from the tray." % assembly_name(id))
		assembly_seated.emit(id))
	return true

func set_muted(value: bool) -> void:
	muted = value
	if muted:
		audio.stop()
		motor_audio.stop()
		cable_audio.stop()
		plate_click.stop()
	changed.emit()

func _process(delta: float) -> void:
	advance_turn(delta)
	advance_plate(delta)
	if held_part != "" and not moving:
		var part: Node3D = contract.objects[held_part]
		part.global_position = held_position(part.global_basis)
	# A hand screwdriver ratchets; the electric one and the plate whine.
	var motor: bool = plate_progress >= 0.0 or (not active_screw.is_empty() and get_tool.call() == ELECTRIC)
	if not muted and motor and not motor_audio.playing: motor_audio.play()
	elif not muted and not motor and not active_screw.is_empty() and not audio.playing: audio.play()

## The electric driver's motor: a high whine over a gear buzz, looped.
static func make_motor_stream() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	var hiss := 0.0
	for n in range(rate):
		var t := float(n) / rate
		hiss += (rng.randf_range(-1.0, 1.0) - hiss) * 0.3
		var whine := 0.22 * sin(TAU * 820.0 * t + 0.6 * sin(TAU * 9.0 * t)) + 0.09 * sin(TAU * 1640.0 * t)
		var gears := 0.12 * signf(sin(TAU * 110.0 * t)) * (0.6 + 0.4 * sin(TAU * 22.0 * t))
		data.encode_s16(n * 2, clampi(roundi((whine + gears + hiss * 0.12) * 0.55 * 32767.0), -32768, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = rate
	return stream

## A one-shot still playing at exit would outlive the scene.
func _exit_tree() -> void:
	if cable_audio != null: cable_audio.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and audio != null:
		end_screw()
