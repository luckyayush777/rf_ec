extends Node3D
## The shop PC: a beige 486 cabinet, a deep mono-VGA CRT, a clacky keyboard and a ball mouse.
## Its tube shows the internal repair portal, a native Control page in a SubViewport drawn as
## green phosphor through crt_screen.gdshader. Using it eases the camera square onto the tube
## and frees the cursor; mouse events are cast onto the screen plane, bent through the same
## glass curvature as the shader, and pushed into the page. F1-F4 switch pages; Esc or Tab
## steps away.
signal used(active: bool)

const Face = preload("res://scripts/bench_ui.gd")
const UI = preload("res://scripts/screen_ui.gd")
const CRT = preload("res://shaders/crt_screen.gdshader")
const AudioMix = preload("res://scripts/audio_mix.gd")
const GameMode = preload("res://scripts/game_mode.gd")
const Materials = preload("res://scripts/bill_of_materials.gd")
const Previews = preload("res://scripts/shop_previews.gd")
const Quality = preload("res://scripts/repair_quality.gd")
const Paint = preload("res://scripts/gpu_paint.gd")
## Supply catalog: three product cards per row, each with its turntable shot.
const CARD_WIDTH := 232
const SHOT_SIZE := Vector2(214, 125)
## Recorded keystrokes (unicaegames, CC0) and mouse buttons (Kenney, CC0); see ASSET_CREDITS.md.
const KEY_SOUNDS := 12
const KEY_SOUND_PATH := "res://assets/sounds/pc/keypress-%03d.wav"
## Sitting down types a quick login-like burst of keys, this many with gaps in this range.
const LOGIN_KEYS := 5
const KEY_GAP := Vector2(0.06, 0.13)
## A 4:3 tube; low resolution keeps the type chunky.
const PAGE_SIZE := Vector2i(800, 600)
## Glass bulge shared with crt_screen.gdshader: corners curve out of view.
const CURVATURE := 0.08
const USE_TIME := 0.35
## Share of the view height the tube fills while in use; the beige bezel stays in view.
const SCREEN_FILL := 0.8
const BG := Color("#030a05")
const PHOSPHOR := Color("#46f27e")
const BRIGHT := Color("#c6ffd8")
const DIM := Color("#23824a")
const FAINT := Color("#0e3a1e")
const PAGE_KEYS := {KEY_F1: "board", KEY_F2: "bench", KEY_F3: "ledger", KEY_F4: "shop"}
const Neighbourhood = preload("res://scripts/neighbourhood.gd")
const GLUE_WARNING := Neighbourhood.MEGACORP + " WARRANTY GLUE OVER THE SCREWS: HEAT GUN, THEN SUCTION PEN"

@onready var screen: MeshInstance3D = $Screen
var viewport: SubViewport
var bench: Node3D
var jobs: Node
var in_use := false
var motion: Tween
var tab := "board"
var shop_section := "Tools"
var page_scroll: ScrollContainer
var mono: Font
var mono_bold: Font
var credit_label: Label
var clock_label: Label
## The bench page's bill grows with labour time; it is rebuilt each BILL_REFRESH shop minutes.
const BILL_REFRESH := 5
var bill_stamp := -1
var tab_buttons: Dictionary = {}
var content: VBoxContainer
var prompt_label: Label
var job_notes: VBoxContainer
var selected_row: PanelContainer
var hidden_tool: Node3D
var blink := 0.0
var led_on := {}
var led_off: StandardMaterial3D
var disk_time := 0.0
var floppy_time := 0.0
var keys_audio: AudioStreamPlayer
var mouse_down_audio: AudioStreamPlayer
var mouse_up_audio: AudioStreamPlayer
var typing: Tween
## Counted for tests: every keystroke and mouse button the PC has sounded.
var keystrokes := 0
var mouse_clicks := 0
## Product shots for the supply catalog; progression play only.
var previews: Node

func _ready() -> void:
	for node in [screen, $Housing, $Keyboard, $Cabinet]:
		node.set_meta("action", "computer")
	mono = UI.mono_font()
	mono_bold = UI.mono_font(true)
	viewport = UI.attach_viewport(screen, PAGE_SIZE, CRT)
	(screen.material_override as ShaderMaterial).set_shader_parameter("curvature", CURVATURE)
	build_page()
	build_hardware()
	build_sounds()

func configure(world: Node3D, repair_jobs: Node) -> void:
	bench = world
	jobs = repair_jobs
	if bench.shop != null:
		# Beside the computer, not under it: the PC's own bounds must not include the models.
		previews = Previews.new()
		previews.name = "CatalogPreviews"
		bench.add_child(previews)
		previews.build(bench.shop)
	# Deferred: a page button's own click can change the jobs, and its page is rebuilt.
	jobs.changed.connect(func(): refresh.call_deferred())
	refresh()

# --- Keyboard and mouse sounds ------------------------------------------------------------

func build_sounds() -> void:
	# Each keystroke is a different recorded key, slightly re-pitched, overlapping when fast.
	var keys := AudioStreamRandomizer.new()
	for index in range(1, KEY_SOUNDS + 1):
		keys.add_stream(-1, load(KEY_SOUND_PATH % index))
	keys.random_pitch = 1.06
	keys.random_volume_offset_db = 2.0
	keys_audio = make_player("KeyboardClack", keys, -3.0)
	keys_audio.max_polyphony = 4
	mouse_down_audio = make_player("MouseClick", load("res://assets/sounds/pc/mouse_click.wav"), -6.0)
	mouse_up_audio = make_player("MouseRelease", load("res://assets/sounds/pc/mouse_release.wav"), -8.0)

func make_player(player_name: String, sound: AudioStream, trim_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.stream = sound
	player.volume_db = trim_db
	player.set_meta("trim_db", trim_db)
	player.bus = AudioMix.PC_INPUT
	add_child(player)
	return player

func set_muted(value: bool) -> void:
	for player in [keys_audio, mouse_down_audio, mouse_up_audio]:
		player.volume_db = -80.0 if value else float(player.get_meta("trim_db"))

func clack() -> void:
	keystrokes += 1
	keys_audio.play()

## A short run of keys at an uneven human pace.
func type_burst(count: int) -> void:
	if typing != null: typing.kill()
	typing = create_tween()
	for index in range(count):
		typing.tween_callback(clack)
		typing.tween_interval(randf_range(KEY_GAP.x, KEY_GAP.y))

func mouse_button(pressed: bool) -> void:
	if pressed:
		mouse_clicks += 1
		mouse_down_audio.play()
	else:
		mouse_up_audio.play()

# --- Hardware details -------------------------------------------------------------------

func build_hardware() -> void:
	led_off = StandardMaterial3D.new()
	led_off.albedo_color = Color(0.12, 0.13, 0.12)
	for entry in [["green", Color(0.3, 1.0, 0.4)], ["amber", Color(1.0, 0.62, 0.12)]]:
		var lit := StandardMaterial3D.new()
		lit.albedo_color = entry[1]
		lit.emission_enabled = true
		lit.emission = entry[1]
		lit.emission_energy_multiplier = 1.6
		led_on[entry[0]] = lit
	$MonitorLED.material_override = led_on.green
	$PowerLight.material_override = led_on.green
	$DiskLight.material_override = led_off
	$FloppyLED.material_override = led_off
	var slot := StandardMaterial3D.new()
	slot.albedo_color = Color(0.06, 0.06, 0.06)
	# Cooling slots across the tube's shell and under the cabinet's power button.
	for index in range(7):
		add_box(self, Vector3(1.9, 0.012, 0.045), Vector3(0, 6.977, -0.16 - index * 0.085), slot)
	for index in range(5):
		add_box(self, Vector3(0.62, 0.022, 0.012), Vector3(2.45, 4.32 + index * 0.05, 0.506), slot)
	build_keys()
	var cord := StandardMaterial3D.new()
	cord.albedo_color = Color(0.5, 0.48, 0.43)
	cord.roughness = 0.7
	add_cord([Vector3(0.75, 4.3, 0.17), Vector3(0.95, 4.23, -0.05), Vector3(1.6, 4.23, -0.25), Vector3(1.95, 4.3, -1.3)], cord)
	add_cord([Vector3(1.48, 4.27, 0.67), Vector3(1.42, 4.225, 0.4), Vector3(1.6, 4.225, 0.1), Vector3(1.95, 4.26, -1.1)], cord)

func add_box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node

## A full-travel board in the old layout: function row, main block and numeric pad, drawn as
## one MultiMesh of keycaps on the keyboard case.
func build_keys() -> void:
	var u := 0.105
	var caps: Array = []
	var x0 := -1.27
	var rows := [
		[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -2],
		[-1.5, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1.5],
		[-1.75, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -2.25],
		[-2.25, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -2.75],
		[-1.5, 0, -1.5, 7, -1.5, 0, -1.5]]
	# Escape and three groups of four function keys along the back.
	var gaps := {1: 0.5, 5: 0.25, 9: 0.25}
	var x := x0
	for index in range(13):
		x += gaps.get(index, 0.0) * u
		caps.append([x + u * 0.5, -0.36, u, true])
		x += u
	for row in range(rows.size()):
		x = x0
		var z := -0.21 + row * u
		for width in rows[row]:
			# Negative widths are the grey modifier keys; zero is an empty space.
			var span: float = absf(width) if width != 0 else 1.0
			if width != 0: caps.append([x + span * u * 0.5, z, span * u, width < 0])
			x += span * u
	var pad := x0 + 15.0 * u + 0.12
	for row in range(5):
		for column in range(4):
			caps.append([pad + (column + 0.5) * u, -0.21 + row * u, u, column == 3 or row == 0])
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var cap := BoxMesh.new()
	cap.size = Vector3.ONE
	var plastic := StandardMaterial3D.new()
	plastic.vertex_color_use_as_albedo = true
	plastic.roughness = 0.6
	cap.material = plastic
	multimesh.mesh = cap
	multimesh.instance_count = caps.size()
	for index in range(caps.size()):
		var entry: Array = caps[index]
		var size := Vector3(entry[2] - 0.016, 0.055, u - 0.016)
		multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(size), Vector3(entry[0], 0.09, entry[1])))
		multimesh.set_instance_color(index, Color(0.58, 0.56, 0.51) if entry[3] else Color(0.86, 0.83, 0.74))
	var keys := MultiMeshInstance3D.new()
	keys.name = "Keycaps"
	keys.multimesh = multimesh
	$Keyboard.add_child(keys)

## A coiled-flat cord laid along the desk through the given points.
func add_cord(points: Array, material: Material) -> void:
	for index in range(points.size() - 1):
		var start: Vector3 = points[index]
		var finish: Vector3 = points[index + 1]
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.018
		mesh.bottom_radius = 0.018
		mesh.height = start.distance_to(finish)
		mesh.radial_segments = 8
		mesh.material = material
		var segment := MeshInstance3D.new()
		segment.mesh = mesh
		add_child(segment)
		segment.position = (start + finish) * 0.5
		segment.basis = Basis(Quaternion(Vector3.UP, (finish - start).normalized()))

func _process(delta: float) -> void:
	blink += delta
	if prompt_label != null:
		prompt_label.text = "http://bench-supply.local/shop" if tab == "shop" else "C:\\BENCH\\JOBS>" + ("_" if fmod(blink, 1.06) < 0.53 else " ")
	if jobs != null and clock_label != null:
		clock_label.text = jobs.clock_text(jobs.shop_minutes)
		var stamp := floori(jobs.shop_minutes / BILL_REFRESH)
		if in_use and tab == "bench" and stamp != bill_stamp:
			bill_stamp = stamp
			refresh()
	# The hard disk chatters, busier while someone is at the keyboard.
	disk_time -= delta
	if disk_time <= 0.0:
		disk_time = randf_range(0.04, 0.12)
		$DiskLight.material_override = led_on.amber if randf() < (0.35 if in_use else 0.05) else led_off
	if floppy_time > 0.0:
		floppy_time -= delta
		if floppy_time <= 0.0: $FloppyLED.material_override = led_off

# --- Portal page --------------------------------------------------------------------------

func text(value: String, size: int, color: Color = PHOSPHOR, bold: bool = false) -> Label:
	var item := UI.label(value, size, color)
	item.add_theme_font_override("font", mono_bold if bold else mono)
	return item

func frame(fill: Color, border: Color, h: int = 10, v: int = 6) -> StyleBoxFlat:
	var box := UI.flat(fill, 0, border)
	box.content_margin_left = h
	box.content_margin_right = h
	box.content_margin_top = v
	box.content_margin_bottom = v
	return box

## Inverse video on hover, the way terminal menus highlight.
func term_button(label: String, size: int = 17) -> Button:
	var item := Button.new()
	item.text = label
	item.focus_mode = Control.FOCUS_NONE
	item.add_theme_font_override("font", mono_bold)
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_stylebox_override("normal", frame(BG, PHOSPHOR))
	item.add_theme_stylebox_override("hover", frame(PHOSPHOR, PHOSPHOR))
	item.add_theme_stylebox_override("pressed", frame(BRIGHT, BRIGHT))
	item.add_theme_stylebox_override("disabled", frame(BG, FAINT))
	item.add_theme_color_override("font_color", PHOSPHOR)
	item.add_theme_color_override("font_hover_color", BG)
	item.add_theme_color_override("font_pressed_color", BG)
	item.add_theme_color_override("font_disabled_color", DIM)
	return item

func rule(parent: Control, color: Color = PHOSPHOR, double: bool = false) -> void:
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	parent.add_child(lines)
	for index in range(2 if double else 1):
		var line := ColorRect.new()
		line.color = color
		line.custom_minimum_size.y = 2
		lines.add_child(line)

func build_page() -> void:
	var root := Panel.new()
	root.size = PAGE_SIZE
	root.add_theme_stylebox_override("panel", UI.flat(BG))
	viewport.add_child(root)
	var margin := MarginContainer.new()
	margin.size = PAGE_SIZE
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 34)
	for side in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 26)
	root.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	header.add_child(text("BENCHWORKS", 23, BRIGHT, true))
	var version := text(" REPAIR-NET", 14, DIM)
	version.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	version.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(version)
	clock_label = text("", 16, PHOSPHOR)
	clock_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(clock_label)
	header.add_child(text("  ", 16))
	var credit := PanelContainer.new()
	credit.add_theme_stylebox_override("panel", frame(PHOSPHOR, PHOSPHOR, 10, 2))
	header.add_child(credit)
	credit_label = text("", 17, BG, true)
	credit.add_child(credit_label)
	rule(column, PHOSPHOR, true)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	column.add_child(tab_row)
	for entry in [["board", "F1 JOBS"], ["bench", "F2 BENCH"], ["ledger", "F3 LEDGER"], ["shop", "F4 SHOP"]]:
		var button := term_button(entry[1], 16)
		var id: String = entry[0]
		button.pressed.connect(func(): show_tab(id))
		tab_row.add_child(button)
		tab_buttons[id] = button
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	page_scroll = ScrollContainer.new()
	page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(page_scroll)
	page_scroll.add_child(content)
	job_notes = VBoxContainer.new()
	column.add_child(job_notes)
	rule(column, DIM)
	var footer := HBoxContainer.new()
	column.add_child(footer)
	prompt_label = text("C:\\BENCH\\JOBS>_", 16)
	prompt_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(prompt_label)
	footer.add_child(text("SCROLL   ESC LEAVE   F1-F4", 14, DIM))

func show_tab(id: String) -> void:
	tab = id
	page_scroll.scroll_vertical = 0
	floppy_time = 0.45
	$FloppyLED.material_override = led_on.green
	# Rebuild after the click finishes; the pressed button is replaced.
	refresh.call_deferred()

func refresh() -> void:
	if jobs == null or content == null: return
	credit_label.text = bench.shop.money_text() if bench.shop != null else "$%d" % jobs.balance
	tab_buttons.bench.text = "F2 BENCH %d/%d" % [jobs.slots_used(), jobs.MAX_QUEUE]
	for id in tab_buttons:
		var selected: bool = id == tab
		tab_buttons[id].add_theme_stylebox_override("normal", frame(PHOSPHOR if selected else BG, PHOSPHOR if selected else DIM))
		tab_buttons[id].add_theme_color_override("font_color", BG if selected else PHOSPHOR)
	selected_row = null
	UI.clear(job_notes)
	job_notes.visible = tab == "board"
	prompt_label.get_parent().visible = tab != "board"
	UI.clear(content)
	match tab:
		"board": build_board()
		"bench": build_bench()
		"ledger": build_ledger()
		"shop": build_shop()

func card(border: Color = DIM, parent: Control = null) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", frame(BG, border, 12, 8))
	(parent if parent != null else content).add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 4)
	panel.add_child(inner)
	return inner

func wrapped(value: String, size: int, width: float, color: Color = PHOSPHOR) -> Label:
	var item := text(value, size, color)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.custom_minimum_size.x = width
	return item

func build_board() -> void:
	for offer in jobs.offers:
		var tech: bool = jobs.is_tech(offer)
		var locked: bool = not jobs.missing_equipment(offer).is_empty()
		var panel := PanelContainer.new()
		panel.custom_minimum_size.y = 100
		panel.add_theme_stylebox_override("panel", frame(BG, DIM, 16, 10))
		content.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		panel.add_child(row)
		row.add_child(Face.new(Face.job_icon(offer), 46, PHOSPHOR))
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		details.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(details)
		var title := "Diagnose"
		if offer.get("exterior_clean", false): title = "Fan clean"
		elif jobs.is_respray(offer): title = Paint.paint_label(offer.paint, offer.get("finish", "gloss")).capitalize()
		elif tech and not offer.faults.is_empty():
			title = jobs.fault_labels(offer.faults)[0]
			if offer.faults.size() > 1: title += " +%d" % (offer.faults.size() - 1)
		details.add_child(text(title, 24, BRIGHT, true))
		details.add_child(text(offer.customer, 17, PHOSPHOR))
		row.add_child(text("$%d" % offer.pay if tech else "~$%d" % offer.quote, 26, BRIGHT, true))
		var accept := term_button("" if locked else "FULL" if jobs.bench_full() else "Accept", 19)
		accept.custom_minimum_size = Vector2(116, 46)
		accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		accept.disabled = jobs.bench_full() or locked
		if locked:
			accept.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
			var lock := Face.new("lock", 36, PHOSPHOR)
			accept.add_child(lock)
			lock.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
			lock.grow_horizontal = Control.GROW_DIRECTION_BOTH
			lock.grow_vertical = Control.GROW_DIRECTION_BOTH
		else:
			accept.add_theme_stylebox_override("normal", frame(PHOSPHOR, PHOSPHOR))
			accept.add_theme_color_override("font_color", BG)
		accept.name = "Accept%d" % offer.id
		var id: int = offer.id
		accept.pressed.connect(func():
			if jobs.accept(id): tab = "bench")
		row.add_child(accept)
		# Buttons stop GUI propagation, including the disabled lock.
		accept.mouse_entered.connect(select_offer.bind(panel, offer))
		panel.mouse_entered.connect(select_offer.bind(panel, offer))
		panel.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				select_offer(panel, offer))
		if selected_row == null: select_offer(panel, offer)

## Keep the note below the scroll area so later requests are readable too.
func select_offer(panel: PanelContainer, offer: Dictionary) -> void:
	if selected_row == panel: return
	if selected_row != null: selected_row.add_theme_stylebox_override("panel", frame(BG, DIM, 16, 10))
	selected_row = panel
	panel.add_theme_stylebox_override("panel", frame(Color("#092616"), PHOSPHOR, 16, 10))
	UI.clear(job_notes)
	var missing: Array = jobs.missing_equipment(offer)
	var need := "Fixed pay" if jobs.is_tech(offer) else "Customer quote"
	if offer.get("exterior_clean", false): need = "Blower only"
	elif jobs.is_tech(offer) and offer.faults.size() > 1: need = " + ".join(jobs.fault_labels(offer.faults))
	if not missing.is_empty(): need = "Needs " + ", ".join(missing)
	var line := HBoxContainer.new()
	job_notes.add_child(line)
	var gear := wrapped(need, 18, 485, BRIGHT)
	gear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(gear)
	line.add_child(text(jobs.due_text(offer).replace("by end of ", "Due "), 18))
	var place: String = jobs.home_text(offer)
	var detail := "#%d  %s" % [offer.id, offer.model]
	if place != "": detail += "  /  " + place
	if not offer.get("glued", []).is_empty(): detail += "  /  Warranty glue"
	job_notes.add_child(wrapped(detail, 14, 690, Color("#69bd89")))
	if not offer.get("exterior_clean", false):
		job_notes.add_child(wrapped(offer.complaint, 16, 690))
	var regular: String = "" if jobs.is_tech(offer) else jobs.regular_text(offer)
	if regular != "": job_notes.add_child(wrapped("REGULAR: " + regular.to_upper(), 13, 690, BRIGHT))

func build_bench() -> void:
	if not jobs.checkout.is_empty():
		content.add_child(text("PAYMENT DUE   $%d" % jobs.checkout.result.amount, 24, BRIGHT))
		content.add_child(text("MEET THE CUSTOMER AT THE REGISTER LEFT OF THE HATCH.", 16))
		return
	content.add_child(text("MY BENCH", 20, BRIGHT, true))
	if not jobs.last_result.is_empty():
		var result: Dictionary = jobs.last_result
		var banner := card(BRIGHT if result.paid else PHOSPHOR)
		banner.add_child(text(("** JOB #%d RETURNED TO %s - PAID $%d%s **" if result.paid else "!! JOB #%d RETURNED TO %s - NO PAYMENT !!") %
			([result.id, result.customer.to_upper(), result.amount, " INCL. $%d TIP" % result.tip if result.get("tip", 0) > 0 else ""] if result.paid else
			[result.id, result.customer.to_upper()]), 16, BRIGHT, true))
		banner.add_child(wrapped("> " + result.feedback + ("" if result.stars == 0 else "  [%s %s %d/5]" % [
			"TECH RATING" if result.source == "tech" else "SATISFACTION", jobs.stars_text(result.stars), result.stars]), 15, 700))
		if result.source == "tech":
			banner.add_child(wrapped(("GOOD REPAIR: +1 TECH REPUTATION." if result.quality.good else
				"NO TECH REPUTATION: " + ", ".join(Quality.failures(result.quality)).to_upper() + ".") +
				"  REPUTATION %d" % jobs.techs.points, 14, 700, BRIGHT if result.quality.good else DIM))
		for zone in result.get("opened", []):
			banner.add_child(wrapped("WORD GETS AROUND: %s NOW TRUSTS YOUR BENCH. NEW CUSTOMERS ON THE BOARD." % zone.to_upper(), 15, 700, BRIGHT))
		for tech in result.get("joined", []):
			banner.add_child(wrapped("WORD GETS AROUND THE TRADE: %s JOINS YOUR NETWORK. A NEW REFERRAL IS ON THE BOARD." % tech.to_upper(), 15, 700, BRIGHT))
	var job: Dictionary = jobs.active()
	if job.is_empty():
		content.add_child(text("BENCH EMPTY. ACCEPT A REQUEST ON THE JOB BOARD.", 16))
		var browse := term_button("F1 JOB BOARD", 16)
		browse.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		browse.pressed.connect(func(): show_tab("board"))
		content.add_child(browse)
		return
	var tech: bool = jobs.is_tech(job)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	content.add_child(columns)
	var info := card(DIM, columns)
	info.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var width := 700 if tech else 360
	info.add_child(text("#%d  %s" % [job.id, ("TECH " if tech else "") + job.customer.to_upper()], 14, DIM))
	info.add_child(wrapped("IN THE BOX - FETCH IT FROM THE HATCH, OPEN IT ON THE REPAIR DESK" if job.state == "boxed" else
		"ON THE BENCH - " + ("REPAIR THE TAGGED FAULTS" if tech else
		"TAKE THE FAN OFF AND SPRAY THE SHROUD %s" % Paint.paint_label(job.paint, job.get("finish", "gloss")).to_upper() if jobs.is_respray(job) else "DIAGNOSE AND REPAIR"), 16, width, BRIGHT))
	if tech:
		info.add_child(wrapped("TECH FOUND: " + ", ".join(jobs.fault_labels(job.faults)).to_upper(), 15, width))
		info.add_child(wrapped("SYMPTOMS: \"%s\"" % job.complaint, 15, width))
		info.add_child(text("PAYS $%d WHEN THE CARD COMES BACK WORKING" % job.pay, 14, DIM))
		info.add_child(text("WANTS IT BACK %s" % jobs.due_text(job).to_upper(), 14, DIM))
		info.add_child(wrapped("EVERY DAY LATE COSTS TWO POINTS. WORKING AND ON TIME IS A GOOD REPAIR: IT BUILDS TECH REPUTATION.", 13, width, DIM))
	else:
		info.add_child(wrapped("NOTE: \"%s\"" % job.complaint, 15, width))
		var place: String = jobs.home_text(job)
		if place != "": info.add_child(text("LIVES IN %s" % place.to_upper(), 14, DIM))
		info.add_child(text("QUOTE $%d - WANTS IT BACK %s" % [job.quote, jobs.due_text(job).to_upper()], 14, DIM))
		info.add_child(wrapped("EVERY 10% OVER THE QUOTE AND EVERY DAY LATE COSTS A POINT. SAME DAY MAY EARN A TIP.", 13, width, DIM))
		build_bill(job, columns)
	if not job.get("glued", []).is_empty(): info.add_child(wrapped(GLUE_WARNING, 14, width, BRIGHT))
	var send := term_button("RETURN CARD TO CUSTOMER", 17)
	send.name = "ReturnCard"
	send.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	send.disabled = job.state != "bench" or jobs.busy
	send.pressed.connect(func(): jobs.return_card())
	content.add_child(send)
	content.add_child(wrapped("!! " + jobs.last_refusal.to_upper() if jobs.last_refusal != "" else
		"REASSEMBLE IT, RECONNECT THE FAN CABLE AND SET IT DOWN FIRST. NOBODY PAYS UNTIL EVERY PROBLEM IS GONE.",
		14, 700, BRIGHT if jobs.last_refusal != "" else DIM))

## A customer's running bill: diagnosis, labour so far at the shop rate (with its controls) and
## each material on the card's bill of materials.
func build_bill(job: Dictionary, parent: Control) -> void:
	var invoice: Dictionary = jobs.bill(job)
	var sheet := card(DIM, parent)
	sheet.get_parent().custom_minimum_size.x = 340
	sheet.add_child(text("BILL SO FAR", 15, BRIGHT, true))
	for line in invoice.lines:
		sheet.add_child(bill_row(line.label.to_upper(), Materials.money(line.cents), PHOSPHOR))
	rule(sheet, FAINT)
	sheet.add_child(bill_row("TOTAL", "$%d" % invoice.dollars, BRIGHT))
	var rate := HBoxContainer.new()
	rate.add_theme_constant_override("separation", 6)
	sheet.add_child(rate)
	var label := text("RATE $%d/H" % jobs.labor_rate, 14, PHOSPHOR)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rate.add_child(label)
	for step in [-jobs.LABOR_STEP, jobs.LABOR_STEP]:
		var button := term_button("-" if step < 0 else "+", 14)
		button.name = "RateDown" if step < 0 else "RateUp"
		button.custom_minimum_size.x = 32
		var change: int = step
		button.pressed.connect(func(): jobs.set_labor_rate(jobs.labor_rate + change))
		rate.add_child(button)

func bill_row(label: String, amount: String, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_cell := text(label, 13, color)
	name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_cell.clip_text = true
	row.add_child(name_cell)
	row.add_child(text(amount, 13, color))
	return row

func build_ledger() -> void:
	content.add_child(text("LEDGER", 20, BRIGHT, true))
	var rating: Vector2 = jobs.shop_rating()
	content.add_child(text("BALANCE  %s     CUSTOMER RATING  %s" % [bench.shop.money_text() if bench.shop != null else "$%d" % jobs.balance,
		"NONE YET" if rating.y == 0 else "%.1f/5 FROM %d" % [rating.x, rating.y]], 20, BRIGHT, true))
	content.add_child(text("TECH REPUTATION  %d  -  %d GOOD OF %d TECH CARDS  -  %d TECHS SEND WORK" % [jobs.techs.points,
		jobs.techs.good, jobs.techs.returned, jobs.techs.joined()], 14, PHOSPHOR))
	if jobs.ledger.is_empty():
		content.add_child(text("NO RETURNED JOBS YET.", 16, DIM))
		return
	content.add_child(ledger_row(["JOB", "CLIENT", "RESULT", "AMOUNT", "RATING"], DIM))
	rule(content, FAINT)
	for entry in jobs.ledger.slice(0, 10):
		content.add_child(ledger_row(["#%d" % entry.id, ("TECH " if entry.source == "tech" else "") + entry.customer.to_upper(),
			"FIXED" if entry.paid else "UNFIXED", "+$%d" % entry.amount, "N/A" if entry.stars == 0 else jobs.stars_text(entry.stars)],
			PHOSPHOR if entry.paid else DIM))

func build_shop() -> void:
	prompt_label.text = "http://bench-supply.local/shop"
	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title := text("BENCH SUPPLY CO. / CATALOG", 20, BRIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	if bench.shop == null:
		content.add_child(text("The supply store is available in a new progression game.", 16))
		return
	var store: Node = bench.shop
	var funds := CheckButton.new()
	funds.name = "UnlimitedFunds"
	funds.text = "Unlimited funds"
	funds.focus_mode = Control.FOCUS_NONE
	funds.button_pressed = store.unlimited_funds
	funds.add_theme_font_override("font", mono)
	funds.add_theme_font_size_override("font_size", 14)
	funds.add_theme_color_override("font_color", PHOSPHOR)
	funds.add_theme_color_override("font_hover_color", BRIGHT)
	funds.add_theme_color_override("font_pressed_color", PHOSPHOR)
	funds.toggled.connect(store.set_unlimited)
	# Developer play only; player mode always pays.
	funds.visible = GameMode.dev()
	heading.add_child(funds)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 8)
	content.add_child(navigation)
	for section in ["Tools", "Equipment", "Workshop"]:
		var button := term_button(section.to_upper(), 15)
		button.disabled = section == shop_section
		button.pressed.connect(func():
			shop_section = section
			page_scroll.scroll_vertical = 0
			refresh.call_deferred())
		navigation.add_child(button)
	var note := text("  EQUIPMENT AND EXPANSIONS: BUILD VIEW (B)", 13, DIM)
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if shop_section == "Tools":
		note.text = "   BAG %d/%d" % [store.bag_tools().size(), store.bag_slots]
		note.add_theme_color_override("font_color", BRIGHT)
	navigation.add_child(note)
	if shop_section == "Tools" and store.BAG_PRICES.has(store.bag_slots):
		var cost: int = store.BAG_PRICES[store.bag_slots]
		var expand := term_button("+5 SLOTS  $%d" % cost, 15)
		expand.name = "ExpandBag"
		expand.disabled = not store.unlimited_funds and jobs.balance < cost
		expand.pressed.connect(store.expand_bag)
		navigation.add_child(expand)
	var grid := GridContainer.new()
	grid.name = "Catalog"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for id in store.catalog_ids(shop_section): grid.add_child(product_card(store, id))

## A catalog card: the item's turntable shot, name, price and status, a short blurb and its
## button. Hovering the card turns the shot.
func product_card(store: Node, id: String) -> PanelContainer:
	var item: Dictionary = store.CATALOG[id]
	var panel := PanelContainer.new()
	panel.name = "Card_" + id
	panel.custom_minimum_size.x = CARD_WIDTH
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", frame(BG, DIM, 8, 8))
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 4)
	panel.add_child(inner)
	var window := PanelContainer.new()
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_theme_stylebox_override("panel", frame(Previews.BACKDROP, FAINT, 1, 1))
	inner.add_child(window)
	var shot := TextureRect.new()
	shot.name = "Preview_" + id
	shot.texture = previews.texture(id) if previews != null else null
	shot.custom_minimum_size = SHOT_SIZE
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(shot)
	var title := text(item.name.to_upper(), 14, BRIGHT, true)
	title.clip_text = true
	title.custom_minimum_size.x = SHOT_SIZE.x
	inner.add_child(title)
	var owned: bool = store.owns(id)
	var piece: String = store.piece_of(id)
	# The bought station has replaced the budget rig.
	var upgraded: bool = id == store.RIG and store.owns(store.BENCH)
	var status: String = store.stock_text(id)
	if upgraded: status = "UPGRADED"
	elif store.equipment.has(piece) and owned: status = "IN THE SHOP" if store.is_available(id) else "IN STORAGE"
	elif owned and status == "": status = "OWNED"
	inner.add_child(text("$%d%s" % [store.price(id), "  /  " + status if status != "" else ""], 14, PHOSPHOR, true))
	var blurb := wrapped(item.description, 12, SHOT_SIZE.x, DIM)
	blurb.custom_minimum_size.y = 50
	blurb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_child(blurb)
	var button: Button
	if id == store.EXPANSION:
		button = term_button("BUILT" if owned else "BUILD", 15)
		button.name = ("Owned_" if owned else "Build_") + id
		button.disabled = owned or not store.can_afford(id)
		button.pressed.connect(func(): open_build_view("expansion"))
	elif upgraded:
		button = term_button("UPGRADED", 15)
		button.name = "Owned_" + id
		button.disabled = true
	elif not owned:
		button = term_button("UPGRADE" if id == store.BENCH and store.owns(store.RIG) else "BUY", 15)
		button.name = "Buy_" + id
		var full: bool = store.bag_full_for(id)
		if full: button.text = "BAG FULL"
		button.disabled = full or not store.can_afford(id)
		button.pressed.connect(func(): store.purchase(id))
	elif store.equipment.has(piece):
		button = term_button("MOVE" if store.is_available(id) else "PLACE", 15)
		button.name = "Place_" + id
		button.pressed.connect(func(): open_build_view("", piece))
	else:
		button = term_button("OWNED", 15)
		button.name = "Owned_" + id
		button.disabled = true
	inner.add_child(button)
	if previews != null:
		panel.mouse_entered.connect(func(): previews.spin(id, true))
		panel.mouse_exited.connect(func(): previews.spin(id, false))
	return panel

## Steps away from the desk into build view, offering a square or holding equipment `id`.
func open_build_view(mode: String, id := "") -> void:
	if bench.build_view != null: bench.build_view.open.call_deferred(mode, id)

func ledger_row(cells: Array, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	for index in range(cells.size()):
		var cell := text(cells[index], 15, color)
		cell.custom_minimum_size.x = [80, 280, 120, 110, 100][index]
		cell.clip_text = index == 1
		row.add_child(cell)
	return row

# --- Sitting at the computer ---------------------------------------------------------------

## Sits down at the screen: the camera eases square onto it and the cursor is freed.
func use() -> void:
	if in_use: return
	in_use = true
	var rig: Node = bench.camera_rig
	rig.set_captured(false)
	var normal := screen.global_basis.y.normalized()
	var size: Vector2 = (screen.mesh as PlaneMesh).size
	var distance := size.y * 0.5 / tan(deg_to_rad(rig.camera.fov * 0.5)) / SCREEN_FILL
	rig.anchor = Transform3D(Basis.looking_at(-normal, Vector3.UP), screen.global_position + normal * distance)
	# A held tool would sit across the screen; it is put out of view until stepping away.
	var tool: String = bench.tools.equipped_tool
	hidden_tool = bench.tools.tool_node(tool) if tool != "" else null
	if hidden_tool != null: hidden_tool.visible = false
	blend_to(1.0)
	refresh()
	type_burst(LOGIN_KEYS)
	used.emit(true)

func leave() -> void:
	if not in_use: return
	in_use = false
	if typing != null: typing.kill()
	clack()
	push_pointer(Vector2(-1, -1), InputEventMouseMotion.new())
	if hidden_tool != null: hidden_tool.visible = true
	hidden_tool = null
	if previews != null: previews.spin(previews.spinning, false)
	bench.camera_rig.set_captured(true)
	blend_to(0.0)
	used.emit(false)

func blend_to(weight: float) -> void:
	if motion != null: motion.kill()
	motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(bench.camera_rig, "anchor_weight", weight, USE_TIME)

## Routes input while in use. Mouse events land on the page where the ray meets the tube.
func handle_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_ESCAPE, KEY_TAB]: leave()
		elif PAGE_KEYS.has(event.physical_keycode):
			clack()
			show_tab(PAGE_KEYS[event.physical_keycode])
	elif event is InputEventMouse:
		if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			mouse_button(event.pressed)
		push_pointer(page_point(event.position), event)

## Screen UV to page UV through the glass bulge; identical to crt_screen.gdshader.
static func tube_to_page(uv: Vector2) -> Vector2:
	var p := uv * 2.0 - Vector2.ONE
	p *= (1.0 + CURVATURE * p.length_squared()) / (1.0 + CURVATURE)
	return p * 0.5 + Vector2(0.5, 0.5)

## Inverse of tube_to_page: solves the radial cubic with a few Newton steps.
static func page_to_tube(uv: Vector2) -> Vector2:
	var target := uv * 2.0 - Vector2.ONE
	var length := target.length()
	if length < 0.000001: return uv
	var goal := length * (1.0 + CURVATURE)
	var r := length
	for step in range(8):
		r -= (CURVATURE * r * r * r + r - goal) / (3.0 * CURVATURE * r * r + 1.0)
	return target / length * r * 0.5 + Vector2(0.5, 0.5)

## Page pixel under a viewport position, or (-1, -1) off the visible page.
func page_point(pointer: Vector2) -> Vector2:
	var camera: Camera3D = bench.camera_rig.camera
	var inverse := screen.global_transform.affine_inverse()
	var origin := inverse * camera.project_ray_origin(pointer)
	var direction := inverse.basis * camera.project_ray_normal(pointer)
	if absf(direction.y) < 0.00001: return Vector2(-1, -1)
	var t := -origin.y / direction.y
	if t < 0.0: return Vector2(-1, -1)
	var hit := origin + direction * t
	var size: Vector2 = (screen.mesh as PlaneMesh).size
	var uv := tube_to_page(Vector2(hit.x / size.x + 0.5, hit.z / size.y + 0.5))
	if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0: return Vector2(-1, -1)
	return uv * Vector2(PAGE_SIZE)

## The world point where a page pixel appears on the tube, for aiming at the page from the room.
func world_point(page: Vector2) -> Vector3:
	var size: Vector2 = (screen.mesh as PlaneMesh).size
	var uv := page_to_tube(page / Vector2(PAGE_SIZE))
	return screen.to_global(Vector3((uv.x - 0.5) * size.x, 0, (uv.y - 0.5) * size.y))

func push_pointer(point: Vector2, event: InputEvent) -> void:
	var local: InputEventMouse = event.duplicate()
	local.position = point
	local.global_position = point
	viewport.push_input(local, true)
