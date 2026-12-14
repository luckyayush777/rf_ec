extends CanvasLayer
## Independent viewing camera; live mesh proxies preserve all gameplay transforms.
const Face = preload("res://scripts/bench_ui.gd")
const GameMode = preload("res://scripts/game_mode.gd")
const Picker = preload("res://scripts/interaction_picker.gd")
const Contract = preload("res://scripts/asset_contract.gd")
var bench: Node3D
var mode := ""
var overlay: ColorRect
var viewport: SubViewport
var bag_space: Control
var surface: SubViewportContainer
var camera: Camera3D
var stage: Node3D
var pick: RefCounted
var proxies: Array = []
var center := Vector3.ZERO
var direction := Vector3(0, 1, 0.1)
var distance := 5.0
var zoom := 1.0
var rotating := false
var flick_tangent := Vector2.ZERO
var flick_origin := Vector2.ZERO
var flick_travel := 0.0
var status: Label
var gesture: Control
var measured_hint := ""
var hint_width := 0.0
var progress: ProgressBar
var was_captured := false
var selected_screw := ""
var hud_was_visible := true
var return_area: Button
var cleaning_pointer := Vector2.ZERO
var subject: Node3D
var subject_targets: Array = []
var puff_view: MultiMeshInstance3D
## Loupe: a round lens over the view, much deeper zoom, and a click centres what to magnify.
const VIEW_ZOOM := 0.4
const LOUPE_ZOOM := 0.05
var lens: ColorRect
var lens_motion: Tween
## Paste tools seen at work on the face: the spudger blade riding it (with compound beading on
## its edge) or the IPA pad pressed flat (greying as it lifts residue). Built in cell units and
## scaled to the face; lifted while hovering, pressed while LMB is held.
var work_tools: Dictionary = {}
var precision_view := preload("res://scripts/precision_tool_view.gd").new()
var cursor_hidden := false
var window_focused := true
var blade_tilt: Node3D
var blade_bead: MeshInstance3D
var pad_material: StandardMaterial3D
var tool_dir := Vector3.ZERO
var tool_press := 0.0
## Colour and finish buttons for the spray gun in hand.
var paint_buttons: Array[Button] = []
## The spray gun in hand, aimed at the pointer and spraying its cone of paint (spray_gun_at_work.gd).
var spray_gun_view: Node3D
## The magnetic screw plate at work on the card (gpu_service.gd `stick_plate`): it drops onto the
## shroud, spins its four bits and rides up with the screws.
var plate_view: Node3D
var adjusting_plate := false
var plate_extension := 0.0
var plate_dragging := false
var plate_drag_start := Vector2.ZERO
var plate_drag_axis := Vector2.ZERO
var plate_drag_length := 0.0
const SHORT_PITCH := 1.86
## How high above its seat the plate starts its drop onto the shroud (card units).
const PLATE_DROP := 1.2

func configure(owner_bench: Node3D) -> void:
	bench = owner_bench
	layer = 12
	overlay = ColorRect.new()
	var backdrop := ShaderMaterial.new()
	backdrop.shader = preload("res://shaders/closeup_backdrop.gdshader")
	overlay.material = backdrop
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var badge := PanelContainer.new()
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.add_theme_stylebox_override("panel", Face.enamel())
	column.add_child(badge)
	var hint := HBoxContainer.new()
	hint.add_theme_constant_override("separation", 10)
	badge.add_child(hint)
	gesture = Face.new("mouse", 28)
	hint.add_child(gesture)
	status = Face.UI.label("", 18, Face.CREAM, true)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.custom_minimum_size.x = 110
	hint.add_child(status)
	surface = SubViewportContainer.new()
	# The transparent view renders premultiplied colour; composite it that way so thin dust
	# clouds over the empty background are not darkened.
	var composite := CanvasItemMaterial.new()
	composite.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	surface.material = composite
	surface.stretch = true
	# The service camera fills the screen behind floating controls. Reserve the
	# space between them for the tool roll, which can have several rows of buttons.
	overlay.add_child(surface)
	overlay.move_child(surface, 0)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bag_space = Control.new()
	bag_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(bag_space)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	surface.add_child(viewport)
	stage = Node3D.new()
	viewport.add_child(stage)
	camera = Camera3D.new()
	camera.fov = 38
	camera.near = 0.01
	stage.add_child(camera)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.8
	camera.add_child(fill)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#d6e5ee")
	environment.environment.ambient_light_energy = 0.7
	stage.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, -25, 0)
	light.light_energy = 1.4
	stage.add_child(light)
	lens = ColorRect.new()
	lens.name = "LoupeLens"
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lens_material := ShaderMaterial.new()
	lens_material.shader = preload("res://shaders/loupe_lens.gdshader")
	lens.material = lens_material
	surface.add_child(lens)
	lens.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var power := Label.new()
	power.name = "Magnification"
	power.add_theme_font_size_override("font_size", 22)
	power.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
	lens.add_child(power)
	power.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	power.offset_top = -40
	power.offset_left = -60
	power.offset_right = 60
	power.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lens.hide()
	progress = ProgressBar.new()
	progress.custom_minimum_size = Vector2(260, 8)
	progress.show_percentage = false
	progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	progress.add_theme_stylebox_override("background", Face.UI.flat(Face.PETROL, 4))
	progress.add_theme_stylebox_override("fill", Face.UI.flat(Face.MINT, 4))
	column.add_child(progress)
	var bar := HFlowContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.alignment = FlowContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("h_separation", 2)
	column.add_child(bar)
	# Lifted dust shows here too: the same MultiMesh, drawn in this view's world.
	puff_view = MultiMeshInstance3D.new()
	puff_view.multimesh = bench.cleaning.puffs.multimesh
	puff_view.custom_aabb = bench.cleaning.puffs.custom_aabb
	puff_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(puff_view)
	build_work_tools()
	for item in [["↻   Flip", "flip"], ["Q    Put away", "return"], ["Screwdriver", "screwdriver"], ["Electric screwdriver", "electric-screwdriver"], ["Screw plate", "screw-plate"],
			["Air blower", "air-blower"], ["Dev blower", "dev-blower"],
			["Spudger", "spudger"], ["Wide scraper", "wide-scraper"], ["Veil", "veil-drop"], ["IPA wipe", "ipa-wipe"], ["Paste syringe", "paste-syringe"], ["Fan oiler", "fan-oiler"],
			["Loupe", "loupe"], ["Thermal camera (stand)", "thermal-camera"], ["Heat gun (stand)", "heat-gun"], ["Suction pen", "suction-pen"],
			["Spray gun (stand)", "spray-gun"], ["Empty hands", ""], ["Esc    Back", "close"]]:
		var button := Button.new()
		button.text = item[0]
		button.custom_minimum_size.y = 42
		var id: String = item[1]
		button.set_meta("id", id)
		button.set_meta("label", item[0])
		style_button(button)
		bar.add_child(button)
		if id == "return":
			return_area = button
			button.custom_minimum_size = Vector2(155, 48)
			button.pressed.connect(return_equipped_tool)
		elif id == "close":
			button.pressed.connect(request_close)
			bench.hud.tool_close_button = button
		elif id == "flip":
			button.pressed.connect(func():
				if bench.service.busy: return
				if adjusting_plate: cancel_plate()
				direction = -direction
				update_camera())
		else:
			button.pressed.connect(func(): bench.select_tool(id))
			bench.hud.tool_buttons[id] = button
	# The spray gun in hand is loaded from here: its cup and knob are out of reach in focus.
	for item in [["paint-colour", func(): bench.paint.cycle_colour()], ["paint-finish", func(): bench.paint.toggle_finish()]]:
		var button := Button.new()
		button.name = "PaintColour" if item[0] == "paint-colour" else "PaintFinish"
		button.custom_minimum_size.y = 42
		button.set_meta("id", item[0])
		button.pressed.connect(item[1])
		style_button(button)
		bar.add_child(button)
		paint_buttons.append(button)
	bench.hud.tool_overlay = overlay
	surface.gui_input.connect(view_input)
	bench.service.notice.connect(func(message: String):
		if mode == "service": status.text = message)
	bench.paste.notice.connect(func(message: String):
		if mode == "service": status.text = message)
	bench.bearing.notice.connect(func(message: String):
		if mode == "service": status.text = message)
	bench.bearing.opened_changed.connect(func():
		if mode == "service": frame_view())
	bench.glue.notice.connect(func(message: String):
		if mode == "service": status.text = message)
	bench.paint.notice.connect(func(message: String):
		if mode == "service": status.text = message)
	overlay.hide()

func style_button(button: Button) -> void:
	button.add_theme_font_override("font", Face.UI.bold_font())
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Face.CREAM)
	button.add_theme_color_override("font_hover_color", Face.CREAM)
	button.add_theme_stylebox_override("normal", Face.enamel())
	button.add_theme_stylebox_override("hover", Face.enamel(Color("#235455"), Face.GOLD))
	button.add_theme_stylebox_override("pressed", Face.enamel(Color("#09262b"), Face.MINT))
	button.add_theme_stylebox_override("disabled", Face.enamel(Color("#253335")))
	var focus := Face.UI.flat(Color.TRANSPARENT, 10, Face.GOLD)
	button.add_theme_stylebox_override("focus", focus)

func work_part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = turn
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func build_work_tools() -> void:
	stage.add_child(precision_view)
	var shapes: Node3D = preload("res://scenes/work_tool_shapes.tscn").instantiate()
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color("426485")
	plastic.roughness = 0.45
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color("293b42")
	grip.roughness = 0.7
	var gum := StandardMaterial3D.new()
	gum.albedo_color = Color(0.4, 0.4, 0.38)
	gum.roughness = 0.3
	# Spudger: the leading edge sits at the origin; the blade rises back along -x into the grip.
	var spudger := Node3D.new()
	spudger.name = "SpudgerAtWork"
	stage.add_child(spudger)
	blade_tilt = Node3D.new()
	spudger.add_child(blade_tilt)
	var blade: Mesh = shapes.get_node("SpudgerBlade").mesh
	work_part(blade_tilt, blade, Vector3(-3.5, 0.2, 0), plastic)
	var handle: Mesh = shapes.get_node("SpudgerGrip").mesh
	work_part(blade_tilt, handle, Vector3(-12.5, 0.2, 0), grip, Vector3(0, 0, PI / 2.0))
	var bead := SphereMesh.new()
	bead.radius = 0.5
	bead.height = 1.0
	blade_bead = work_part(spudger, bead, Vector3(0.6, 0.45, 0), gum)
	spudger.hide()
	work_tools["spudger"] = spudger
	# IPA pad: a folded lint-free square pressed flat under the fingers.
	pad_material = StandardMaterial3D.new()
	pad_material.albedo_color = Color(0.95, 0.95, 0.93)
	pad_material.roughness = 0.95
	var pad := Node3D.new()
	pad.name = "IpaPadAtWork"
	stage.add_child(pad)
	var sheet: Mesh = shapes.get_node("WipeSheet").mesh
	work_part(pad, sheet, Vector3(0, 0.35, 0), pad_material)
	var fold: Mesh = shapes.get_node("WipeFold").mesh
	work_part(pad, fold, Vector3(0, 0.95, -1.4), pad_material, Vector3(0.15, 0, 0))
	pad.hide()
	work_tools["ipa-wipe"] = pad
	shapes.free()
	spray_gun_view = preload("res://scripts/spray_gun_at_work.gd").new()
	stage.add_child(spray_gun_view)
	plate_view = preload("res://scenes/screw_plate.tscn").instantiate()
	plate_view.name = "ScrewPlateAtWork"
	for node in plate_view.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plate_view.hide()
	stage.add_child(plate_view)

## Rides the equipped paste tool on the face under the pointer, aimed along the stroke.
func place_work_tool(delta: float) -> void:
	var tool: String = bench.tools.equipped_tool
	var wide := tool == "wide-scraper"
	if wide: tool = "spudger"
	for id in work_tools: work_tools[id].visible = false
	if mode != "service" or not work_tools.has(tool) or paste_face() == "": return
	if not Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer): return
	var hit: Dictionary = pick.surface_hit_at(cleaning_pointer)
	var face: String = bench.paste.face_of(hit.get("mesh")) if not hit.is_empty() else ""
	if face == "": return
	var face_layer: MeshInstance3D = bench.paste.faces[face].mesh
	var cell: float = bench.paste.cell_size(face_layer)
	var normal := face_layer.global_basis.y.normalized()
	# The blade follows the stroke's locked heading (set on the stroke's first movement, never
	# reversed until release) and keeps its last heading while hovering between strokes.
	var heading: Vector2 = bench.paste.stroke_dir
	if bench.paste.working and heading != Vector2.ZERO:
		tool_dir = (face_layer.global_basis * Vector3(heading.x, 0.0, heading.y)).normalized()
	if tool_dir == Vector3.ZERO or absf(tool_dir.dot(normal)) > 0.9:
		tool_dir = face_layer.global_basis.x.normalized()
	tool_dir = (tool_dir - normal * tool_dir.dot(normal)).normalized()
	tool_press = move_toward(tool_press, 1.0 if bench.paste.working else 0.0, delta * 8.0)
	var node: Node3D = work_tools[tool]
	node.global_transform = Transform3D(Basis(tool_dir, normal, tool_dir.cross(normal)).scaled(Vector3.ONE * cell),
		hit.point + normal * cell * (0.15 + 1.8 * (1.0 - tool_press)))
	if tool == "spudger":
		var width: float = bench.paste.WIDE_FACTOR if wide else 1.0
		var blade: MeshInstance3D = blade_tilt.get_child(0)
		blade.scale.z = width
		blade.material_override.albedo_color = Color("0aad96") if wide else Color("426485")
		blade_tilt.rotation.z = -deg_to_rad(lerpf(55.0, 28.0, tool_press))
		var carried: float = bench.paste.blade_load
		blade_bead.visible = carried > 0.03
		blade_bead.scale = Vector3(0.4 + 1.2 * carried, 0.3 + 1.0 * carried, 4.4 * width)
	else:
		pad_material.albedo_color = Color(0.95, 0.95, 0.93).lerp(Color(0.42, 0.42, 0.4), bench.paste.pad_soil)
	node.visible = true

func contains_subject(node: Node) -> bool:
	return subject != null and (node == subject or subject.is_ancestor_of(node))

func show_view(kind: String, selected_part: Node3D = null) -> void:
	stow_precision_tool()
	mode = kind
	var parent: Control = bag_space if mode == "bag" else overlay
	if surface.get_parent() != parent:
		surface.reparent(parent, false)
		parent.move_child(surface, 0)
		surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	subject = selected_part if selected_part != null else bench.gpu
	if mode == "bag": subject = bench.tools.toolbox
	was_captured = bench.camera_rig.captured
	hud_was_visible = bench.hud.visible
	bench.hud.hide()
	bench.cancel_press()
	bench.camera_rig.set_captured(false)
	rotating = false
	zoom = 1.0
	selected_screw = ""
	for proxy in proxies: proxy.node.queue_free()
	proxies.clear()
	pick = Picker.new()
	pick.configure(bench, bench.gpu, camera, bench.service)
	var subject_screws: Array = []
	if mode == "service":
		for id in bench.service.screw_seats:
			if contains_subject(bench.service.screw_seats[id]): subject_screws.append(id)
	var selected: Array = []
	for entry in pick.entries:
		var belongs: bool = contains_subject(entry.node)
		if mode == "service":
			for id in subject_screws:
				var screw: Node3D = bench.asset_contract.objects[id]
				belongs = belongs or screw == entry.node or screw.is_ancestor_of(entry.node)
		if belongs:
			selected.append(entry)
			var proxy := MeshInstance3D.new()
			proxy.mesh = entry.node.mesh
			proxy.material_override = entry.node.material_override
			proxy.material_overlay = entry.node.material_overlay
			stage.add_child(proxy)
			proxies.append({"source": entry.node, "node": proxy, "entry": entry})
	pick.entries = selected
	if mode == "bag": pick.targets = []
	else:
		pick.targets = pick.targets.filter(func(target): return contains_subject(target.node) or (target.action == "screw" and target.id in subject_screws))
	subject_targets = pick.targets.duplicate()
	frame_view()
	for button in bench.hud.tool_close_button.get_parent().get_children():
		var id: String = button.get_meta("id")
		button.visible = id == "close" or (id in ["flip", "return"] if mode == "service" else id not in ["flip", "return"])
		if (id == "dev-blower" and not GameMode.dev()) or id in bench.tools.locked: button.hide()
	progress.hide()
	overlay.show()
	update_camera()
	sync_proxies()
	bench.hud.tool_close_button.grab_focus()
	if mode == "bag":
		bench.hud.refresh_tool_menu(bench.tools, bench.service, false)
		bench.hud.tool_buttons["screwdriver"].grab_focus()

## Frames the subject, or the exposed work surface for the equipped hand tool.
func frame_view() -> void:
	zoom = 1.0
	var bounds: AABB = subject.global_transform * Contract.bounds_in(subject)
	if mode == "bag":
		var width: float = subject.capacity * 5 * subject.STRIP_WIDTH
		center = subject.to_global(Vector3(width * 0.5 - subject.LEFT_EDGE, 0.3, 0))
		distance = 7.0
		direction = Vector3(0, 1, 0.22).normalized()
	else:
		center = bounds.get_center()
		distance = maxf(bounds.size.length() * 0.40 / tan(deg_to_rad(camera.fov * 0.5)), 1)
		direction = (bench.camera_rig.camera.global_position - center).normalized()
	gesture.visible = mode == "service" and bench.tools.equipped_tool != ""
	status.text = "Tool roll" if mode == "bag" else "Inspect"
	if mode == "bag" and bench.shop != null:
		status.text = "Tool bag   %d / %d" % [bench.shop.bag_tools().size(), bench.shop.bag_slots]
	if mode == "service":
		if bench.tools.driver_equipped(): status.text = "Hold to turn"
		elif bench.tools.blower_equipped(): status.text = "Blow   ↔"
	var face := paste_face()
	if face != "":
		# Paste work frames the exposed contact face, looking straight at it.
		var face_layer: MeshInstance3D = bench.paste.faces[face].mesh
		var span: float = (face_layer.mesh as PlaneMesh).size.length() * face_layer.global_basis.get_scale().x
		center = face_layer.global_position
		distance = maxf(span * 0.5 / tan(deg_to_rad(camera.fov * 0.5)), 0.2)
		direction = (face_layer.global_basis.y.normalized() + face_layer.global_basis.z.normalized() * 0.35).normalized()
		status.text = {"spudger": "Scrape   ↔", "wide-scraper": "Wide scrape   ↔", "veil-drop": "One drop", "ipa-wipe": "Wipe   ↔",
			"paste-syringe": "Hold to dispense" if face == "die" else "Imprint · Apply paste on the die"}[bench.tools.equipped_tool]
	var part := bearing_face()
	if part != "":
		# With the rotor out, frame the shaft from the side or look down into the bearing.
		var fan_basis: Basis = bench.bearing.fan.global_basis
		var fan_scale: float = fan_basis.get_scale().x
		if part == "shaft":
			center = bench.bearing.shaft.global_position
			distance = maxf(bench.bearing.SHAFT_LENGTH * 2.4 * fan_scale / tan(deg_to_rad(camera.fov * 0.5)), 0.05)
			direction = (fan_basis.z.normalized() + fan_basis.y.normalized() * 0.25).normalized()
			status.text = "Wipe shaft   ↔"
		else:
			# Keep the rotor resting beside the housing in view so it can be clicked back in.
			var sleeve: Vector3 = bench.bearing.sleeve.global_position
			var hub: Vector3 = bench.bearing.rotor.global_position
			center = sleeve.lerp(hub, 0.4)
			distance = maxf(sleeve.distance_to(hub) * 0.9 / tan(deg_to_rad(camera.fov * 0.5)), 0.05)
			direction = (fan_basis.y.normalized() + fan_basis.z.normalized() * 0.45).normalized()
			status.text = "Hold to oil   ·   Click rotor to refit"
	elif mode == "service" and subject == bench.bearing.fan and "fan-assembly" in bench.service.removed and not bench.tools.blower_equipped():
		status.text = "Refit rotor" if "fan-rotor" in bench.bearing.opened else "Pull hub" if "hub-label" in bench.bearing.opened else "Peel hub sticker"
	if can_flick():
		status.text = "Flick blade" + ("   ·   " + status.text if subject == bench.bearing.fan else "")
	if mode == "service" and bench.tools.equipped_tool in bench.tools.GLUE_TOOLS:
		status.text = "Heat until glossy" if bench.tools.equipped_tool == "heat-gun" else "Lift softened glue"
		if bench.glue.sealed.is_empty(): status.text = "No glue left"
	if mode == "service" and bench.tools.equipped_tool in bench.tools.PAINT_TOOLS:
		var paint: Node = bench.paint
		var blocked: String = paint.spray_block(subject)
		var asked: String = "" if paint.wanted_colour == "" else "   ·   " + paint.paint_label(paint.wanted_colour, paint.wanted_finish)
		status.text = "RESPRAY" + asked + "   ↔" if blocked == "" else blocked
	if mode == "service" and loupe_view():
		status.text = "Click to magnify"
		if subject == bench.gpu:
			# The card opens on its gold fingers, looking at the fan-side face from past the edge.
			var card: Basis = bench.gpu.global_basis
			center = bench.connector.centre()
			distance = maxf(bench.connector.span() * 0.45 / tan(deg_to_rad(camera.fov * 0.5)), 0.1)
			direction = (card.y.normalized() + card.z.normalized() * 0.8).normalized()
	if plate_in_hand():
		status.text = "Click fan shroud or back plate"
	update_camera()

func plate_in_hand() -> bool:
	return mode == "service" and subject == bench.gpu and bench.tools.equipped_tool in bench.tools.PLATE_TOOLS

func place_rear_plate() -> void:
	var reason: String = bench.service.plate_block(true)
	if reason != "":
		status.text = reason
		return
	adjusting_plate = true
	plate_extension = 0.0
	status.text = "Drag either end of the screw plate outward until it clicks."
	show_plate()

## Project the remaining travel onto the screen so zoom and camera rotation follow the hand.
func begin_plate_drag(at: Vector2) -> void:
	var seat: Transform3D = bench.service.plate_seat(true)
	var center_px := camera.unproject_position(seat.origin)
	var half_axis := camera.unproject_position(seat * (Vector3.RIGHT * SHORT_PITCH * 0.5)) - center_px
	var axis := half_axis.normalized()
	var offset := at - center_px
	if absf(offset.dot(axis)) > half_axis.length() * 1.6 or absf(offset.cross(axis)) > half_axis.length() * 1.5:
		return
	plate_drag_axis = -axis if offset.dot(axis) < 0 else axis
	# Measure at the heads, below the handle, so the short tips meet the exposed screws.
	var home: Transform3D = bench.asset_contract.homes[bench.service.cooler_screws[0]].transform
	var half_length := absf((bench.service.plate_frame(true).inverse() * home.origin).x)
	var side := signf(plate_drag_axis.dot(axis))
	var head_plane := seat.translated_local(Vector3.DOWN * bench.service.PLATE_REST)
	var tip := camera.unproject_position(head_plane * (Vector3.RIGHT * side * SHORT_PITCH * 0.5))
	var goal := camera.unproject_position(head_plane * (Vector3.RIGHT * side * half_length))
	plate_drag_length = maxf(16.0, tip.distance_to(goal))
	plate_drag_start = at
	plate_dragging = true

func stretch_plate(at: Vector2) -> void:
	plate_extension = clampf((at - plate_drag_start).dot(plate_drag_axis) / plate_drag_length, 0.0, 1.0)
	if plate_extension >= 0.90:
		adjusting_plate = false
		plate_dragging = false
		bench.service.stick_plate(true)
	show_plate()

func cancel_plate() -> void:
	adjusting_plate = false
	plate_dragging = false
	plate_extension = 0.0

func loupe_view() -> bool:
	return bench.tools.equipped_tool in bench.tools.VIEW_TOOLS

func min_zoom() -> float:
	return LOUPE_ZOOM if mode == "service" and loupe_view() else VIEW_ZOOM

## Centres the view on the clicked spot and doubles the magnification.
func magnify_at(point: Vector2) -> void:
	var hit: Dictionary = pick.surface_hit_at(point)
	if hit.is_empty() or not contains_subject(hit.mesh): return
	if lens_motion != null: lens_motion.kill()
	lens_motion = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	lens_motion.tween_property(self, "center", hit.point, 0.25)
	lens_motion.tween_property(self, "zoom", maxf(zoom * 0.5, LOUPE_ZOOM), 0.25)

## The bearing part this service view should frame for the equipped tool, once the rotor is out.
func bearing_face() -> String:
	if mode != "service" or not bench.bearing.WORK.has(bench.tools.equipped_tool): return ""
	if not contains_subject(bench.bearing.fan) or "fan-rotor" not in bench.bearing.opened: return ""
	return "shaft" if bench.tools.equipped_tool == "ipa-wipe" else "bearing"

## The contact face this service view should frame for the equipped paste tool, if exposed.
func paste_face() -> String:
	if mode != "service" or bench.tools.equipped_tool not in bench.tools.PASTE_TOOLS: return ""
	for face in ["die", "heatsink"]:
		var face_layer: MeshInstance3D = bench.paste.faces[face].mesh
		if contains_subject(face_layer) and bench.service_rules.check_surface("scrape", face, bench.service.removed, "spudger").allowed:
			return face
	return ""

func update_camera() -> void:
	var aspect := maxf(0.25, surface.size.x / maxf(surface.size.y, 1))
	var reach := distance / minf(1, aspect)
	if mode == "bag":
		var width: float = subject.capacity * 5 * subject.STRIP_WIDTH
		reach = maxf(distance, (width + 0.6) / (2.0 * aspect * tan(deg_to_rad(camera.fov * 0.5))))
	camera.global_position = center + direction * reach * zoom
	camera.look_at(center, Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.98 else Vector3.UP)

func sync_proxies() -> void:
	var visible_entries: Array = []
	for proxy in proxies:
		# Cable deformation replaces the mesh resource while this view stays open.
		proxy.node.mesh = proxy.source.mesh
		proxy.node.global_transform = proxy.source.global_transform
		proxy.node.visible = proxy.source.is_visible_in_tree()
		# Damage can change a part's look while the view is open (tarnished contacts).
		proxy.node.material_override = proxy.source.material_override
		# A removed screw leaves this view; a seated screw returns immediately.
		if mode == "service":
			proxy.node.visible = proxy.node.visible and contains_subject(proxy.source)
		if proxy.node.visible: visible_entries.append(proxy.entry)
	pick.entries = visible_entries
	pick.targets = subject_targets.filter(func(target): return contains_subject(target.node) and target.node.is_visible_in_tree())

func can_flick() -> bool:
	return mode == "service" and bench.tools.equipped_tool == "" and contains_subject(bench.bearing.fan) and bench.testing_station.can_freewheel()

func begin_flick(hit: Dictionary, at: Vector2) -> void:
	var rotor: Node3D = bench.testing_station.rotor
	var radial: Vector3 = hit.point - rotor.global_position
	var tangent := rotor.global_basis.y.normalized().cross(radial)
	flick_tangent = (camera.unproject_position(hit.point + tangent) - at).normalized()
	flick_origin = at
	flick_travel = 0.0

func release_flick() -> void:
	if flick_tangent == Vector2.ZERO: return
	flick_tangent = Vector2.ZERO
	if not can_flick() or not bench.ready_for_action(): return
	# A tap gives a repeatable test. A swipe chooses direction and strength.
	var strength := 0.8 if absf(flick_travel) < 5.0 else signf(flick_travel) * clampf(absf(flick_travel) / 75.0, 0.4, 1.0)
	bench.testing_station.flick_fan(strength)

func view_input(event: InputEvent) -> void:
	if mode == "": return
	if event is InputEventMouse: cleaning_pointer = event.position
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			rotating = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				release_flick()
				bench.cancel_press()
			elif bench.ready_for_action():
				var hit: Dictionary = pick.hit_at(event.position)
				var opening: String = bench.bearing.click_target(hit.get("mesh")) if mode == "service" else ""
				if opening != "" and bench.tools.equipped_tool in bench.bearing.HANDLING_TOOLS:
					bench.bearing.operate(opening)
				elif mode == "service" and loupe_view():
					magnify_at(event.position)
				elif mode == "service" and bench.tools.blower_equipped():
					bench.cleaning.begin()
				elif mode == "service" and bench.tools.equipped_tool in bench.tools.GLUE_TOOLS:
					bench.glue.begin()
					if bench.glue.sealed.is_empty(): status.text = "There is no glue on this card."
				elif mode == "service" and bench.tools.equipped_tool in bench.tools.PAINT_TOOLS:
					bench.paint.begin(subject)
				elif mode == "service" and bench.tools.equipped_tool in bench.tools.PLATE_TOOLS:
					var facing := direction.dot(bench.gpu.global_basis.y.normalized())
					if adjusting_plate: begin_plate_drag(event.position)
					elif plate_in_hand() and facing < -0.2 and hit.get("target") != null:
						place_rear_plate()
					elif facing > 0.2 and on_fan(hit): bench.service.stick_plate()
					else: status.text = "Click the fan shroud or flip the GPU and click its back plate."
				elif mode == "service" and bench.tools.equipped_tool in bench.tools.SURFACE_TOOLS:
					bench.paste.begin()
					if bench.tools.equipped_tool == "veil-drop":
						bench.paste.work_at(hit, 0.0)
						bench.paste.end()
					bench.bearing.begin()
					if bench.paste.face_of(hit.get("mesh")) == "" and bench.bearing.surface_of(hit.get("mesh")) == "":
						status.text = ("Pull the rotor out, then work the shaft or the bearing." if contains_subject(bench.bearing.fan) and "fan-assembly" in bench.service.removed else
							"Aim at the bare die or the heatsink base. Remove the heatsink first if it is still mounted.")
				elif mode == "service" and hit.get("action") in ["screw", "screw_hole"]:
					selected_screw = hit.target.get_meta("part_id")
					bench.service.begin_screw(selected_screw)
				elif mode == "service" and bench.tools.equipped_tool == "":
					if hit.has("mesh") and hit.mesh.name.begins_with("fan-blade-") and can_flick():
						begin_flick(hit, event.position)
					elif hit.get("action") == "cable":
						bench.service.toggle_cable()
					elif hit.get("action") == "assembly" and bench.service.held_part == "":
						var part_id: String = hit.target.get_meta("part_id")
						var check: Dictionary = bench.service.decision("pickup" if part_id in bench.service.removed else "remove", part_id)
						if check.allowed:
							close()
							bench.lift_assembly(part_id)
						else: status.text = check.reason
				elif mode == "bag" and hit.get("action") in bench.tools.ROLL_NODES:
					bench.select_tool(hit.action)
		elif event.pressed and not bench.service.busy and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), min_zoom(), 1.6)
			update_camera()
	elif event is InputEventMouseMotion and flick_tangent != Vector2.ZERO:
		flick_travel = (event.position - flick_origin).dot(flick_tangent)
	elif event is InputEventMouseMotion and plate_dragging:
		stretch_plate(event.position)
	elif event is InputEventMouseMotion and rotating and mode == "service" and not bench.service.busy:
		direction = (Basis(camera.global_basis.y, -event.relative.x * 0.008) * Basis(camera.global_basis.x, -event.relative.y * 0.008) * direction).normalized()
		update_camera()

func _input(event: InputEvent) -> void:
	if mode == "": return
	if event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ESCAPE, KEY_TAB]:
		request_close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		# T swaps tools without leaving the job: the bag opens, then this close-up returns.
		if mode == "service": bench.open_tool_menu(true)
		else: request_close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q and mode == "service":
		# Q puts the tool back in the kit; the part stays in hand and the close-up stays open.
		if bench.tools.equipped_tool != "": return_equipped_tool()
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			release_flick()
			plate_dragging = false
			plate_extension = 0.0
			bench.service.end_screw()
			bench.paste.end()
			bench.bearing.end()
			bench.glue.end()
			bench.paint.end()
		if event.button_index == MOUSE_BUTTON_RIGHT: rotating = false

func request_close() -> void:
	if mode == "bag": bench.close_tool_menu()
	else: close()

func can_return_tool() -> bool:
	return bench.tools.equipped_tool != "" and not bench.tools.busy and not bench.inspection.moving and not bench.service.moving and bench.service.plate_progress < 0.0

func return_equipped_tool() -> void:
	if not can_return_tool(): return
	bench.cancel_press()
	await bench.tools.return_tool()
	if bench.tools.equipped_tool != "": return
	gesture.hide()
	status.text = "Flick blade   ·   Lift shroud" if can_flick() else "Click cable or loose part"

func clean_under_pointer(delta: float) -> void:
	if mode != "service" or not bench.tools.blower_equipped() or not bench.ready_for_action(): return
	if not Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer): return
	var hit: Dictionary = pick.surface_hit_at(cleaning_pointer, true)
	if hit.is_empty() or not contains_subject(hit.mesh): return
	bench.tools.aim_blower(bench.camera_rig.camera.unproject_position(hit.point), hit)
	# The jet comes from this view, the way the player sees the nozzle pointed.
	if bench.cleaning.blowing: bench.cleaning.blow_at(cleaning_pointer, delta, hit, (hit.point - camera.global_position).normalized(), subject)

func paste_under_pointer(delta: float) -> void:
	if mode != "service" or not bench.paste.working or not bench.ready_for_action(): return
	if not Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer): return
	var hit: Dictionary = pick.surface_hit_at(cleaning_pointer)
	if hit.is_empty() or not contains_subject(hit.mesh): return
	bench.paste.work_at(hit, delta)

func bearing_under_pointer(delta: float) -> void:
	if mode != "service" or not bench.bearing.working or not bench.ready_for_action(): return
	if not Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer): return
	var hit: Dictionary = pick.surface_hit_at(cleaning_pointer)
	if hit.is_empty() or not contains_subject(hit.mesh): return
	bench.bearing.work_at(hit, delta)

## The heat gun blows along the view, warming every blob on the facing side of the part; the
## suction pen works the blob under the pointer.
func glue_under_pointer(delta: float) -> void:
	if mode != "service" or not bench.glue.working or not bench.ready_for_action(): return
	if bench.glue.work_kind == "heat":
		bench.glue.heat_from(-camera.global_basis.z, delta)
		return
	if not Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer): return
	var hit: Dictionary = pick.surface_hit_at(cleaning_pointer)
	if hit.is_empty() or not contains_subject(hit.mesh): return
	bench.glue.work_at(hit, delta)

## The spray travels along the view, the way the player sees the can pointed, onto the shroud
## under the pointer.
func paint_under_pointer(delta: float) -> void:
	if mode != "service" or not bench.paint.spraying or not bench.ready_for_action(): return
	if not Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer): return
	var hit: Dictionary = pick.surface_hit_at(cleaning_pointer, true)
	if hit.is_empty() or not contains_subject(hit.mesh): return
	bench.paint.spray_at(hit, (hit.point - camera.global_position).normalized(), delta, subject)

## A click on the fan assembly (on the card) or one of its screws.
func on_fan(hit: Dictionary) -> bool:
	var fan: Node3D = bench.asset_contract.objects.get("fan-assembly")
	var node: Node = hit.get("mesh", hit.get("target"))
	if hit.get("target") is Node and String(hit.target.get_meta("part_id", "")) in bench.service.fan_screws: return true
	return fan != null and node != null and (node == fan or fan.is_ancestor_of(node))

## The authored deck has a 1.86 square pitch. Move each bit and collar as a rigid unit.
func fit_plate(rear: bool) -> void:
	var frame: Transform3D = bench.service.plate_frame(rear).inverse()
	var span := Vector3.ZERO
	var index := 0
	for id in (bench.service.cooler_screws if rear else bench.service.fan_screws):
		index += 1
		var offset: Vector3 = frame * bench.asset_contract.homes[id].transform.origin
		if adjusting_plate:
			offset.x = lerpf(signf(offset.x) * SHORT_PITCH * 0.5, offset.x, plate_extension)
		span = span.max(offset.abs() * 2.0)
		for prefix in ["Magnet", "MagnetFace", "Bit", "Tip"]:
			var part := plate_view.get_node(prefix + str(index)) as Node3D
			part.position = Vector3(offset.x, part.position.y, offset.z)
	var extension := span.x / SHORT_PITCH
	plate_view.get_node("Plate").scale = Vector3(extension, 1.0, span.z / 1.86)
	plate_view.get_node("Handle").scale.x = extension
	plate_view.get_node("HandlePost0").position.x = -0.62 * extension
	plate_view.get_node("HandlePost1").position.x = 0.62 * extension

func show_plate() -> void:
	var service: Node = bench.service
	if adjusting_plate and (not plate_in_hand() or direction.dot(bench.gpu.global_basis.y.normalized()) >= -0.2):
		cancel_plate()
		status.text = "Click the fan shroud or flip the GPU and click its back plate."
	plate_view.visible = mode == "service" and (service.plate_progress >= 0.0 or adjusting_plate)
	if not plate_view.visible: return
	var rear: bool = adjusting_plate or service.plate_rear
	fit_plate(rear)
	var settle := clampf(service.plate_progress / service.PLATE_SEAT, 0.0, 1.0)
	var turn: float = service.plate_turn()
	if service.plate_refitting: turn = 1.0 - turn
	var lift := (0.0 if rear else PLATE_DROP * pow(1.0 - settle, 2.0)) + 0.34 * turn
	plate_view.global_transform = service.plate_seat(rear) * Transform3D(Basis.IDENTITY, Vector3.UP * lift)
	for index in range(1, 5):
		for part in ["Bit%d" % index, "Tip%d" % index]:
			var node := plate_view.get_node_or_null(part) as Node3D
			if node != null: node.rotation.y = TAU * 3 * turn

## The gun in hand turns its nozzle onto the shroud under the pointer (or the view beyond it),
## spraying its cone while LMB is held.
func hold_spray_gun(delta: float) -> void:
	if mode != "service" or bench.tools.equipped_tool not in bench.tools.PAINT_TOOLS:
		spray_gun_view.stow()
		return
	var reach := camera.global_position.distance_to(center)
	var hit: Dictionary = pick.surface_hit_at(cleaning_pointer, true) if Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer) else {}
	var target: Vector3 = hit.point if not hit.is_empty() and contains_subject(hit.mesh) else \
		camera.project_ray_origin(cleaning_pointer) + camera.project_ray_normal(cleaning_pointer) * reach
	spray_gun_view.hold(camera, target, reach, bench.paint.spraying, bench.paint, delta)

func paste_progress() -> float:
	var part := bearing_face()
	if part != "": return bench.bearing.progress(part)
	var face := paste_face()
	if face == "": return 0.0
	if bench.tools.equipped_tool == "paste-syringe":
		return clampf(bench.paste.paste_volume() / (2.0 * bench.paste.IDEAL_VOLUME), 0.0, 1.0)
	return bench.paste.face_progress(face)

func subject_cleaning_progress() -> float:
	var total := 0.0
	var remaining := 0.0
	for entry in bench.cleaning.surfaces:
		if contains_subject(entry.mesh):
			total += entry.mass
			remaining += entry.remaining
	return 1.0 - remaining / total if total > 0 else 1.0

func stow_precision_tool() -> void:
	precision_view.stow()
	if cursor_hidden and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cursor_hidden = false

func show_precision_tool(delta: float) -> void:
	if mode != "service" or not window_focused or bench.tools.equipped_tool not in precision_view.MODELS:
		if precision_view.visible or cursor_hidden: stow_precision_tool()
		return
	# A SubViewportContainer may forward hover to the viewport inside it.
	# Check the actual overlay controls, independent of that forwarding.
	var over_surface := Rect2(Vector2.ZERO, surface.size).has_point(cleaning_pointer)
	var pointer := surface.global_position + cleaning_pointer
	for button in return_area.get_parent().get_children():
		if button.visible and button.get_global_rect().has_point(pointer):
			over_surface = false
			break
	if not over_surface and bench.service.active_screw == "":
		stow_precision_tool()
		return
	precision_view.aim(self, delta)
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		cursor_hidden = true

func close() -> void:
	stow_precision_tool()
	flick_tangent = Vector2.ZERO
	bench.cancel_press()
	mode = ""
	rotating = false
	spray_gun_view.stow()
	cancel_plate()
	plate_view.hide()
	overlay.hide()
	bench.hud.visible = hud_was_visible
	bench.camera_rig.set_captured(was_captured)
	bench.refresh_ui()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN: window_focused = true
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		window_focused = false
		stow_precision_tool()
		flick_tangent = Vector2.ZERO
		plate_dragging = false
		plate_extension = 0.0
		rotating = false

func _process(delta: float) -> void:
	if mode == "": return
	sync_proxies()
	update_camera()
	return_area.disabled = not can_return_tool()
	return_area.visible = mode == "service" and bench.tools.equipped_tool != ""
	if measured_hint != status.text:
		measured_hint = status.text
		var font := status.get_theme_font("font")
		hint_width = ceilf(font.get_string_size(measured_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x) + 4
	status.custom_minimum_size.x = minf(hint_width, overlay.size.x - 126)
	cleaning_pointer = surface.get_local_mouse_position()
	clean_under_pointer(delta)
	paste_under_pointer(delta)
	place_work_tool(delta)
	bearing_under_pointer(delta)
	show_precision_tool(delta)
	glue_under_pointer(delta)
	paint_under_pointer(delta)
	hold_spray_gun(delta)
	show_plate()
	var gun_in_hand: bool = mode == "service" and bench.tools.equipped_tool in bench.tools.PAINT_TOOLS
	for button in paint_buttons:
		button.visible = gun_in_hand
		button.disabled = bench.paint.spraying
	if gun_in_hand:
		paint_buttons[0].text = "Colour: " + bench.paint.COLOURS[bench.paint.gun_colour].label.capitalize()
		paint_buttons[1].text = "Finish: " + bench.paint.FINISHES[bench.paint.gun_finish].label.capitalize()
	var id: String = bench.service.active_screw
	if id != "": selected_screw = id
	puff_view.visible = bench.cleaning.puffs.visible
	lens.visible = mode == "service" and loupe_view()
	var tool: String = bench.tools.equipped_tool
	progress.visible = mode == "service" and (tool in bench.tools.GLUE_TOOLS or tool in bench.tools.PAINT_TOOLS or tool == "paste-syringe" or bench.service.active_screw != "")
	if lens.visible:
		(lens.material as ShaderMaterial).set_shader_parameter("view_size", lens.size)
		(lens.get_node("Magnification") as Label).text = "%d×" % maxi(1, roundi(2.0 / zoom))
	elif zoom < VIEW_ZOOM:
		zoom = VIEW_ZOOM
	if progress.visible:
		if tool in bench.tools.GLUE_TOOLS: progress.value = bench.glue.progress() * 100
		elif tool in bench.tools.PAINT_TOOLS: progress.value = bench.paint.progress() * 100
		elif tool == "paste-syringe": progress.value = paste_progress() * 100
		elif bench.service.turns.has(selected_screw): progress.value = bench.service.turns[selected_screw].progress * 100
