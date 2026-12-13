extends CanvasLayer
const GameMode = preload("res://scripts/game_mode.gd")
const AudioMix = preload("res://scripts/audio_mix.gd")
const RepairStatus = preload("res://scripts/repair_status.gd")
const DEBUG_SETTINGS := "user://bench_debug.cfg"
## The debug Repair speeds, Lighting and Map tuning: saved into the project by developer play
## from the editor, committed, and loaded by play in both modes, so builds ship it.
const REPAIR_SPEED_SETTINGS := "res://tuning/repair_speeds.cfg"
const LIGHT_SETTINGS := "res://tuning/lighting.cfg"
const MAP_SETTINGS := "res://tuning/map.cfg"
const NeighbourhoodMap = preload("res://scripts/neighbourhood_map.gd")
## The debug Lighting slider's range; `day_cycle.gd` clamps to the same.
const LIGHT_RANGE := Vector2(0.2, 1.6)
## Frames-per-second readout, top right, refreshed this often (seconds).
const FPS_REFRESH := 0.25
const REPAIR_SPEEDS := [["dust", "Dust clearing"], ["wipe", "IPA wiping"], ["scrape", "Paste scraping"], ["suction", "Glue suction"]]
const Glue = preload("res://scripts/gpu_glue.gd")
## Seconds heated glue stays soft, set in the Repair speeds section (debug).
const GLUE_SOFT_RANGE := Vector2(10.0, 180.0)
const MIN_REPAIR_SPEED := 0.1
const MAX_REPAIR_SPEED := 20.0
const SaveGame = preload("res://scripts/save_game.gd")
## The Saves section: write the quicksave, or load a save or scenario (empty path: a new game).
signal save_requested
signal load_requested(path: String)
## Debug builds: switch to player mode (true) or back (game_mode.gd), starting a new game.
signal player_mode_requested(player: bool)
signal tool_selected(id: String)
signal tool_menu_closed
signal view_requested(view: String)
signal inspect_requested
signal flip_requested
signal toolbox_requested
signal equip_requested
signal dev_blower_requested
signal return_requested
signal cable_requested
signal assembly_requested(id: String)
signal assembly_refit_requested
signal assembly_store_requested
signal refit_started
signal refit_ended
signal mute_requested
signal highlight_dust_requested
signal test_requested
signal debug_clean_requested
signal debug_disassemble_requested
signal debug_reassemble_requested
signal debug_dry_paste_requested
signal debug_repaste_requested
signal debug_dry_bearing_requested
signal debug_oil_bearing_requested
signal debug_connector_requested
signal debug_glue_requested
signal debug_fix_return_requested
signal debug_kit_out_requested
signal debug_ladder_requested
signal debug_advance_clock_requested
signal debug_repair_speed_changed(id: String, multiplier: float)
signal debug_glue_soft_time_changed(seconds: float)
signal debug_light_changed(level: float)
## The map's green turf and contested red opacities (0 to 1) changed in the Map section.
signal debug_turf_opacity_changed(ours: float, war: float)

var inspect_button: Button
var flip_button: Button
var status_label: Label
var view_buttons: Array[Button] = []
var toolbox_button: Button
var equip_button: Button
var dev_blower_button: Button
var return_button: Button
var cable_button: Button
var fan_button: Button
var cooler_button: Button
var assembly_refit_button: Button
var assembly_store_button: Button
var refit_button: Button
var mute_button: Button
var service_label: Label
var turn_progress: ProgressBar
var clean_label: Label
var part_clean_label: Label
var remaining_label: Label
var highlight_dust_button: Button
var debug_clean_button: Button
var debug_disassemble_button: Button
var debug_reassemble_button: Button
var debug_dry_paste_button: Button
var debug_repaste_button: Button
var debug_dry_bearing_button: Button
var debug_oil_bearing_button: Button
var test_button: Button
var service_controls: HFlowContainer
var assembly_controls: HFlowContainer
var main_panel: PanelContainer
var cleaning_panel: PanelContainer
var reticle: Label
var interaction_hint: Label
var notice_label: Label
var fps_mode := false
## Progression play: the first-person hint mentions build view (B).
var build_hint := false
var light_slider: HSlider
var light_value: Label
var light_settings_path := LIGHT_SETTINGS
var turf_sliders: Dictionary = {}
var turf_values: Dictionary = {}
var map_settings_path := MAP_SETTINGS
var fps_label: Label
var fps_elapsed := 0.0
var tool_overlay: ColorRect
var tool_buttons: Dictionary = {}
var tool_close_button: Button
var audio_panel: PanelContainer
var audio_sliders: Dictionary = {}
var audio_values: Dictionary = {}
var audio_saved_label: Label
var audio_save_timer: Timer
var repair_toggle: CheckButton
var repair_layer: CanvasLayer
var repair_panel: PanelContainer
var repair_summary: Label
var repair_rows: VBoxContainer
var repair_speed_panel: VBoxContainer
var repair_speed_sliders: Dictionary = {}
var repair_speed_values: Dictionary = {}
var repair_speed_reset: Button
var glue_soft_slider: HSlider
var glue_soft_value: Label
var repair_speed_settings_path := REPAIR_SPEED_SETTINGS
var menu_sections: Dictionary = {}
var menu_section_buttons: Dictionary = {}
var save_info: Label
var quickload_button: Button
var autoload_button: Button
var menu_column: VBoxContainer
var menu_scroll: ScrollContainer
## N toggles the neighbourhood map over the view.
const MAP_MARGIN := 40.0
var map_backdrop: ColorRect
var map_overlay: Control
## First-person play: the shop bar, hands, action prompt and receipts (hud_overlay.gd).
const Overlay = preload("res://scenes/hud_overlay.tscn")
var overlay: Control
## The Escape menu's key reference, filled in for first-person play.
var controls_label: Label

func _ready() -> void:
	var panel := PanelContainer.new()
	main_panel = panel
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 18
	panel.offset_top = 18
	panel.offset_right = -18
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var title := Label.new()
	title.text = "BENCH  /  GPU REPAIR"
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)
	var controls := HFlowContainer.new()
	column.add_child(controls)
	for entry in [["Both desks", "both"], ["Repair", "repair"], ["Testing", "testing"], ["Top", "top"]]:
		var button := make_button(entry[0], controls)
		button.pressed.connect(func(): view_requested.emit(entry[1]))
		view_buttons.append(button)
	test_button = make_button("Connect GPU to test board", controls)
	test_button.pressed.connect(func(): test_requested.emit())
	inspect_button = make_button("Inspect GPU", controls)
	inspect_button.pressed.connect(func(): inspect_requested.emit())
	flip_button = make_button("Flip GPU", controls)
	flip_button.pressed.connect(func(): flip_requested.emit())
	service_controls = HFlowContainer.new()
	column.add_child(service_controls)
	toolbox_button = make_button("Open toolbox", service_controls)
	toolbox_button.pressed.connect(func(): toolbox_requested.emit())
	equip_button = make_button("Equip screwdriver", service_controls)
	equip_button.pressed.connect(func(): equip_requested.emit())
	dev_blower_button = make_button("Equip Dev blower", service_controls)
	dev_blower_button.pressed.connect(func(): dev_blower_requested.emit())
	return_button = make_button("Return screwdriver", service_controls)
	return_button.pressed.connect(func(): return_requested.emit())
	cable_button = make_button("Unplug cable", service_controls)
	cable_button.pressed.connect(func(): cable_requested.emit())
	refit_button = make_button("Hold to refit screw", service_controls)
	refit_button.button_down.connect(func(): refit_started.emit())
	refit_button.button_up.connect(func(): refit_ended.emit())
	assembly_controls = HFlowContainer.new()
	column.add_child(assembly_controls)
	fan_button = make_button("Lift fan", assembly_controls)
	fan_button.pressed.connect(func(): assembly_requested.emit("fan-assembly"))
	cooler_button = make_button("Lift heatsink", assembly_controls)
	cooler_button.pressed.connect(func(): assembly_requested.emit("cooler-assembly"))
	assembly_refit_button = make_button("Refit assembly", assembly_controls)
	assembly_refit_button.pressed.connect(func(): assembly_refit_requested.emit())
	assembly_store_button = make_button("Store assembly", assembly_controls)
	assembly_store_button.pressed.connect(func(): assembly_store_requested.emit())
	mute_button = make_button("Sound on", service_controls)
	mute_button.pressed.connect(func(): mute_requested.emit())
	service_label = Label.new()
	service_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(service_label)
	turn_progress = ProgressBar.new()
	turn_progress.custom_minimum_size.y = 12
	turn_progress.show_percentage = false
	column.add_child(turn_progress)
	cleaning_panel = PanelContainer.new()
	cleaning_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	cleaning_panel.offset_left = 18
	cleaning_panel.offset_right = 550
	cleaning_panel.offset_top = 64
	cleaning_panel.offset_bottom = 64
	var menu_style := StyleBoxFlat.new()
	menu_style.bg_color = Color("#253139f5")
	menu_style.set_corner_radius_all(8)
	cleaning_panel.add_theme_stylebox_override("panel", menu_style)
	add_child(cleaning_panel)
	var cleaning_margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		cleaning_margin.add_theme_constant_override("margin_" + side, 8)
	cleaning_panel.add_child(cleaning_margin)
	var menu_layout := VBoxContainer.new()
	menu_layout.add_theme_constant_override("separation", 10)
	cleaning_margin.add_child(menu_layout)
	var menu_title := Label.new()
	menu_title.text = "DEBUG MENU" if GameMode.dev() else "MENU"
	menu_title.add_theme_font_size_override("font_size", 20)
	menu_layout.add_child(menu_title)
	menu_scroll = ScrollContainer.new()
	menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_layout.add_child(menu_scroll)
	menu_column = VBoxContainer.new()
	menu_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_column.add_theme_constant_override("separation", 8)
	menu_scroll.add_child(menu_column)
	build_save_controls(build_menu_section("saves", "Saves"))
	var controls_section := build_menu_section("controls", "Controls")
	controls_label = Label.new()
	controls_label.add_theme_font_size_override("font_size", 14)
	controls_section.add_child(controls_label)
	# First-person play only (enable_first_person).
	menu_section_buttons.controls.get_parent().hide()
	var cleaning_column := build_menu_section("diagnostics", "Dust & diagnostics", true)
	clean_label = Label.new()
	cleaning_column.add_child(clean_label)
	part_clean_label = Label.new()
	part_clean_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cleaning_column.add_child(part_clean_label)
	remaining_label = Label.new()
	remaining_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cleaning_column.add_child(remaining_label)
	highlight_dust_button = make_button("highlight dust", cleaning_column)
	highlight_dust_button.toggle_mode = true
	highlight_dust_button.visible = GameMode.dev()
	highlight_dust_button.pressed.connect(func(): highlight_dust_requested.emit())
	debug_clean_button = make_button("Clean GPU", cleaning_column)
	debug_clean_button.visible = GameMode.dev()
	debug_clean_button.pressed.connect(func(): debug_clean_requested.emit())
	# The section is debug-only, so this is too: a quick look at the evening and night sky.
	make_button("Advance clock 1 h", cleaning_column).pressed.connect(func(): debug_advance_clock_requested.emit())
	# Skips the repair: the card on the bench is fixed and returned through the normal payment.
	make_button("Fix card and return it (paid)", cleaning_column).pressed.connect(func(): debug_fix_return_requested.emit())
	# Buys every tool, upgrade and expansion and sets the equipment down by the repair desk.
	make_button("Kit out shop (buy and place everything)", cleaning_column).pressed.connect(func(): debug_kit_out_requested.emit())
	# Reposts the board as the seeded job ladder: one fault, two, three, then glued shut.
	make_button("Post job ladder (seeded board)", cleaning_column).pressed.connect(func(): debug_ladder_requested.emit())
	var assembly_section := build_menu_section("assembly", "Assembly", true)
	debug_disassemble_button = make_button("Disassemble GPU", assembly_section)
	debug_disassemble_button.visible = GameMode.dev()
	debug_disassemble_button.pressed.connect(func(): debug_disassemble_requested.emit())
	debug_reassemble_button = make_button("Reassemble GPU", assembly_section)
	debug_reassemble_button.visible = GameMode.dev()
	debug_reassemble_button.pressed.connect(func(): debug_reassemble_requested.emit())
	# Paste quality stays hidden from normal play; the thermal camera is the diagnosis.
	var faults_section := build_menu_section("faults", "Fault setup", true)
	debug_dry_paste_button = make_button("Dry paste", faults_section)
	debug_dry_paste_button.visible = GameMode.dev()
	debug_dry_paste_button.pressed.connect(func(): debug_dry_paste_requested.emit())
	debug_repaste_button = make_button("Fresh paste", faults_section)
	debug_repaste_button.visible = GameMode.dev()
	debug_repaste_button.pressed.connect(func(): debug_repaste_requested.emit())
	debug_dry_bearing_button = make_button("Dry bearing", faults_section)
	debug_dry_bearing_button.visible = GameMode.dev()
	debug_dry_bearing_button.pressed.connect(func(): debug_dry_bearing_requested.emit())
	debug_oil_bearing_button = make_button("Oil bearing", faults_section)
	debug_oil_bearing_button.visible = GameMode.dev()
	debug_oil_bearing_button.pressed.connect(func(): debug_oil_bearing_requested.emit())
	# Cycles the edge connector: clean, oxidised, lifted finger, torn finger.
	var debug_connector_button := make_button("Cycle edge connector damage", faults_section)
	debug_connector_button.visible = GameMode.dev()
	debug_connector_button.pressed.connect(func(): debug_connector_requested.emit())
	# Megacorp warranty glue over every seated screw, as at the biggest zone.
	var debug_glue_button := make_button("Glue screws shut (megacorp)", faults_section)
	debug_glue_button.visible = GameMode.dev()
	debug_glue_button.pressed.connect(func(): debug_glue_requested.emit())
	repair_toggle = CheckButton.new()
	repair_toggle.text = "Repair status overlay"
	repair_toggle.focus_mode = Control.FOCUS_NONE
	repair_toggle.visible = GameMode.dev()
	cleaning_column.add_child(repair_toggle)
	build_repair_speed_controls(build_menu_section("speeds", "Repair speeds", true))
	build_light_controls(build_menu_section("lighting", "Lighting", true))
	build_map_controls(build_menu_section("map", "Map", true))
	build_fps_counter()
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.text = "Loading workbench..."
	column.add_child(status_label)
	build_audio_panel()
	build_repair_panel()
	menu_column.minimum_size_changed.connect(func(): call_deferred("fit_menu_height"))
	get_viewport().size_changed.connect(fit_menu_height)
	call_deferred("fit_menu_height")

func fit_menu_height() -> void:
	menu_scroll.custom_minimum_size.y = minf(menu_column.get_combined_minimum_size().y, maxf(100.0, get_viewport().get_visible_rect().size.y - 150.0))
	cleaning_panel.size.y = 0.0

## Each group has its own disclosure button and body. Keep the menu compact on first open;
## expanded groups scroll together without pushing controls outside the window.
func build_menu_section(id: String, title: String, debug_only: bool = false) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.visible = not debug_only or GameMode.dev()
	menu_column.add_child(section)
	var button := make_button("> " + title, section)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#34424b")
	style.set_corner_radius_all(4)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 10)
	panel.add_theme_stylebox_override("panel", style)
	section.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	panel.hide()
	menu_sections[id] = panel
	menu_section_buttons[id] = button
	button.toggled.connect(func(expanded: bool):
		panel.visible = expanded
		button.text = ("v " if expanded else "> ") + title
		if id == "sound" and expanded: refresh_audio_panel())
	return body

## Quicksave/quickload, this morning's autosave, a new game and the scenarios: saved moments to
## jump straight into for playtesting. Shown only in product play (`show_saves`), since loading
## reloads the running scene.
func build_save_controls(parent: Control) -> void:
	save_info = Label.new()
	save_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(save_info)
	var row := HFlowContainer.new()
	parent.add_child(row)
	make_button("Save now (F5)", row).pressed.connect(func(): save_requested.emit())
	quickload_button = make_button("Load quicksave (F9)", row)
	quickload_button.pressed.connect(func(): load_requested.emit(SaveGame.slot_path(SaveGame.QUICKSAVE)))
	autoload_button = make_button("Load autosave", row)
	autoload_button.pressed.connect(func(): load_requested.emit(SaveGame.slot_path(SaveGame.AUTOSAVE)))
	make_button("New game", row).pressed.connect(func(): load_requested.emit(""))
	# Debug builds only, even in player mode: the way into and back out of it.
	if OS.is_debug_build():
		var mode := make_button("Back to developer mode (new game)" if GameMode.player() else "Play as a player (new game)", parent)
		mode.name = "PlayerModeSwitch"
		mode.tooltip_text = "Player mode is what the playtest build ships: a real wallet and no debug tools. Remembered between runs."
		mode.pressed.connect(func(): player_mode_requested.emit(GameMode.dev()))
	if GameMode.player():
		show_saves(false)
		return
	var title := Label.new()
	title.text = "SCENARIOS: start at a set moment"
	parent.add_child(title)
	for scenario in SaveGame.scenarios():
		var path: String = scenario.path
		var button := make_button(scenario.label, parent)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(func(): load_requested.emit(path))
		var about := Label.new()
		about.text = scenario.description
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.add_theme_font_size_override("font_size", 13)
		about.modulate = Color(1, 1, 1, 0.75)
		parent.add_child(about)
	show_saves(false)

func show_saves(value: bool) -> void:
	menu_section_buttons.saves.get_parent().visible = value

## What the two slots hold; called after anything writes them.
func refresh_saves() -> void:
	var quick := SaveGame.describe(SaveGame.slot_path(SaveGame.QUICKSAVE))
	var auto := SaveGame.describe(SaveGame.slot_path(SaveGame.AUTOSAVE))
	save_info.text = "Quicksave: %s\nAutosave (each morning): %s" % [quick if quick != "" else "none yet", auto if auto != "" else "none yet"]
	quickload_button.disabled = quick == ""
	autoload_button.disabled = auto == ""

## Rate multipliers over the original tool strengths, tuned in developer play; builds ship them.
func build_repair_speed_controls(parent: Control) -> void:
	repair_speed_panel = VBoxContainer.new()
	repair_speed_panel.visible = GameMode.dev()
	parent.add_child(repair_speed_panel)
	var title := Label.new()
	title.text = "REPAIR SPEEDS (debug)"
	repair_speed_panel.add_child(title)
	for entry in REPAIR_SPEEDS:
		var id: String = entry[0]
		var row := HBoxContainer.new()
		repair_speed_panel.add_child(row)
		var label := Label.new()
		label.text = entry[1]
		label.custom_minimum_size.x = 140
		row.add_child(label)
		var slider := HSlider.new()
		slider.min_value = MIN_REPAIR_SPEED
		slider.max_value = MAX_REPAIR_SPEED
		slider.step = 0.1
		slider.value = 1.0
		slider.focus_mode = Control.FOCUS_NONE
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size.x = 180
		row.add_child(slider)
		var value_label := Label.new()
		value_label.text = "1.0x"
		value_label.custom_minimum_size.x = 58
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)
		repair_speed_sliders[id] = slider
		repair_speed_values[id] = value_label
		slider.value_changed.connect(func(value: float):
			if not GameMode.dev(): return
			value_label.text = "%.1fx" % value
			debug_repair_speed_changed.emit(id, value)
			save_repair_speeds())
	# How long heated megacorp glue stays soft, in seconds rather than a multiplier.
	var soft_row := HBoxContainer.new()
	repair_speed_panel.add_child(soft_row)
	var soft_label := Label.new()
	soft_label.text = "Glue stays soft"
	soft_label.custom_minimum_size.x = 140
	soft_row.add_child(soft_label)
	glue_soft_slider = HSlider.new()
	glue_soft_slider.min_value = GLUE_SOFT_RANGE.x
	glue_soft_slider.max_value = GLUE_SOFT_RANGE.y
	glue_soft_slider.step = 5.0
	glue_soft_slider.value = Glue.DEFAULT_SOFT_TIME
	glue_soft_slider.focus_mode = Control.FOCUS_NONE
	glue_soft_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	glue_soft_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glue_soft_slider.custom_minimum_size.x = 180
	soft_row.add_child(glue_soft_slider)
	glue_soft_value = Label.new()
	glue_soft_value.text = "%d s" % Glue.DEFAULT_SOFT_TIME
	glue_soft_value.custom_minimum_size.x = 58
	glue_soft_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	soft_row.add_child(glue_soft_value)
	glue_soft_slider.value_changed.connect(func(value: float):
		if not GameMode.dev(): return
		glue_soft_value.text = "%d s" % value
		debug_glue_soft_time_changed.emit(value)
		save_repair_speeds())
	var hint := Label.new()
	hint.text = "1x = current speed. Higher = faster. Saved into the project (tuning/), so builds use it."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 13)
	repair_speed_panel.add_child(hint)
	repair_speed_reset = make_button("Reset repair speeds to 1x", repair_speed_panel)
	repair_speed_reset.pressed.connect(func():
		if not GameMode.dev(): return
		for entry in REPAIR_SPEEDS: set_repair_speed(entry[0], 1.0)
		set_glue_soft_time(Glue.DEFAULT_SOFT_TIME)
		save_repair_speeds())

func set_glue_soft_time(seconds: float) -> void:
	if glue_soft_slider == null: return
	if not is_finite(seconds): seconds = Glue.DEFAULT_SOFT_TIME
	glue_soft_slider.set_value_no_signal(clampf(seconds, GLUE_SOFT_RANGE.x, GLUE_SOFT_RANGE.y))
	glue_soft_value.text = "%d s" % glue_soft_slider.value
	debug_glue_soft_time_changed.emit(glue_soft_slider.value)

func set_repair_speed(id: String, value: float) -> void:
	if not repair_speed_sliders.has(id): return
	if not is_finite(value): value = 1.0
	value = clampf(value, MIN_REPAIR_SPEED, MAX_REPAIR_SPEED)
	repair_speed_sliders[id].set_value_no_signal(value)
	var applied: float = repair_speed_sliders[id].value
	repair_speed_values[id].text = "%.1fx" % applied
	debug_repair_speed_changed.emit(id, applied)

## Applies the project's repair speeds in either mode (play only; fixtures keep 1x).
func load_repair_speeds() -> void:
	var settings := ConfigFile.new()
	if settings.load(repair_speed_settings_path) != OK: return
	for entry in REPAIR_SPEEDS:
		var value: Variant = settings.get_value("speeds", entry[0], 1.0)
		set_repair_speed(entry[0], float(value) if value is float or value is int else 1.0)
	var soft: Variant = settings.get_value("glue", "soft_time", Glue.DEFAULT_SOFT_TIME)
	set_glue_soft_time(float(soft) if soft is float or soft is int else Glue.DEFAULT_SOFT_TIME)

## Developer play only: players never write the project's tuning.
func save_repair_speeds() -> void:
	if not GameMode.dev(): return
	var settings := ConfigFile.new()
	for entry in REPAIR_SPEEDS:
		settings.set_value("speeds", entry[0], repair_speed_sliders[entry[0]].value)
	settings.set_value("glue", "soft_time", glue_soft_slider.value)
	settings.save(repair_speed_settings_path)

## Debug whole-scene light level: room lights and the light on the outdoor view together.
func build_light_controls(parent: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = "Scene light"
	label.custom_minimum_size.x = 140
	row.add_child(label)
	light_slider = HSlider.new()
	light_slider.name = "SceneLight"
	light_slider.min_value = LIGHT_RANGE.x
	light_slider.max_value = LIGHT_RANGE.y
	light_slider.step = 0.05
	light_slider.value = 1.0
	light_slider.focus_mode = Control.FOCUS_NONE
	light_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	light_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	light_slider.custom_minimum_size.x = 180
	row.add_child(light_slider)
	light_value = Label.new()
	light_value.custom_minimum_size.x = 58
	light_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(light_value)
	light_slider.value_changed.connect(func(value: float):
		if not GameMode.dev(): return
		light_value.text = "%.2fx" % value
		debug_light_changed.emit(value)
		var settings := ConfigFile.new()
		settings.set_value("lighting", "scene", value)
		settings.save(light_settings_path))
	var hint := Label.new()
	hint.text = "Scales the room lights and the view outside. Saved into the project (tuning/), so builds use it."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 13)
	parent.add_child(hint)

## Shows the level in use without saving or re-applying it.
func show_light_level(value: float) -> void:
	light_slider.set_value_no_signal(value)
	light_value.text = "%.2fx" % light_slider.value

## Applies the project's level, if any, in either mode (play only; fixtures keep the default).
func load_light_level() -> void:
	var settings := ConfigFile.new()
	if settings.load(light_settings_path) != OK: return
	var value: Variant = settings.get_value("lighting", "scene", light_slider.value)
	if not (value is float or value is int): return
	show_light_level(clampf(float(value), LIGHT_RANGE.x, LIGHT_RANGE.y))
	debug_light_changed.emit(light_slider.value)

## Debug opacity of the neighbourhood map's turf tints: the shop's green (its zones and the
## influence circle) and the contested zone's red, on the N map and the wall screen alike.
func build_map_controls(parent: Control) -> void:
	for entry in [["ours", "Green turf", NeighbourhoodMap.our_alpha], ["war", "Red turf", NeighbourhoodMap.war_alpha]]:
		var id: String = entry[0]
		var row := HBoxContainer.new()
		parent.add_child(row)
		var label := Label.new()
		label.text = entry[1]
		label.custom_minimum_size.x = 140
		row.add_child(label)
		var slider := HSlider.new()
		slider.name = "TurfOpacity_" + id
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = entry[2]
		slider.focus_mode = Control.FOCUS_NONE
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size.x = 180
		row.add_child(slider)
		var value := Label.new()
		value.custom_minimum_size.x = 58
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.text = "%d%%" % roundi(slider.value * 100.0)
		row.add_child(value)
		turf_sliders[id] = slider
		turf_values[id] = value
		slider.value_changed.connect(func(_value: float):
			if not GameMode.dev(): return
			apply_turf_opacity()
			var settings := ConfigFile.new()
			for key in turf_sliders: settings.set_value("turf", key, turf_sliders[key].value)
			settings.save(map_settings_path))
	var hint := Label.new()
	hint.text = "Opacity of your green turf and influence, and of the contested red. Saved into the project (tuning/), so builds use it."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 13)
	parent.add_child(hint)

func apply_turf_opacity() -> void:
	for id in turf_sliders: turf_values[id].text = "%d%%" % roundi(turf_sliders[id].value * 100.0)
	debug_turf_opacity_changed.emit(turf_sliders.ours.value, turf_sliders.war.value)

## Applies the project's turf opacities, if any, in either mode (play only; fixtures keep the defaults).
func load_turf_opacity() -> void:
	var settings := ConfigFile.new()
	if settings.load(map_settings_path) != OK: return
	for id in turf_sliders:
		var value: Variant = settings.get_value("turf", id, turf_sliders[id].value)
		if value is float or value is int: turf_sliders[id].set_value_no_signal(clampf(float(value), 0.0, 1.0))
	apply_turf_opacity()

## Top-right frame-rate readout, above every other layer (build view, closeups, day fades).
## Developer play only.
func build_fps_counter() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FpsCounter"
	layer.layer = 60
	layer.visible = GameMode.dev()
	add_child(layer)
	fps_label = Label.new()
	fps_label.name = "Fps"
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.add_theme_font_size_override("font_size", 15)
	fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	fps_label.add_theme_constant_override("outline_size", 4)
	fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fps_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	fps_label.offset_right = -10
	fps_label.offset_top = 4
	layer.add_child(fps_label)
	fps_label.text = "-- FPS"

func _process(delta: float) -> void:
	fps_elapsed += delta
	if fps_label == null or fps_elapsed < FPS_REFRESH: return
	fps_elapsed = 0.0
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()

## Escape-menu mixer: one slider per sound channel plus Master. Changes apply live and save shortly after.
func build_audio_panel() -> void:
	var sound_section := build_menu_section("sound", "Sound")
	audio_panel = PanelContainer.new()
	audio_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	sound_section.add_child(audio_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 0)
	audio_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	var title := Label.new()
	title.text = "SOUND MIX"
	title.add_theme_font_size_override("font_size", 20)
	column.add_child(title)
	for channel in AudioMix.CHANNELS:
		var bus: StringName = channel[0]
		var row := HBoxContainer.new()
		column.add_child(row)
		var name_label := Label.new()
		name_label.text = channel[1]
		name_label.custom_minimum_size.x = 170
		row.add_child(name_label)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = AudioMix.MAX_LEVEL * 100
		slider.step = 5
		slider.custom_minimum_size.x = 150
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Mouse only: keyboard focus would swallow Tab/Escape and movement keys.
		slider.focus_mode = Control.FOCUS_NONE
		row.add_child(slider)
		var value_label := Label.new()
		value_label.custom_minimum_size.x = 56
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)
		audio_sliders[bus] = slider
		audio_values[bus] = value_label
		slider.value_changed.connect(func(value: float):
			AudioMix.set_level(bus, value / 100.0)
			value_label.text = "%d%%" % roundi(value)
			audio_save_timer.start())
	var actions := HFlowContainer.new()
	column.add_child(actions)
	make_button("Reset all to 100%", actions).pressed.connect(func():
		AudioMix.reset()
		refresh_audio_panel()
		save_audio_mix())
	audio_saved_label = Label.new()
	audio_saved_label.add_theme_font_size_override("font_size", 13)
	audio_saved_label.modulate = Color(1, 1, 1, 0.7)
	audio_saved_label.text = "Levels save to " + AudioMix.save_location()
	audio_saved_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(audio_saved_label)
	audio_save_timer = Timer.new()
	audio_save_timer.one_shot = true
	audio_save_timer.wait_time = 0.4
	audio_save_timer.timeout.connect(save_audio_mix)
	add_child(audio_save_timer)
	refresh_audio_panel()

## Developer overlay: what is wrong with the card and how far each fix has got. Debug builds only;
## toggled from the Escape menu and remembered between runs. Its own layer keeps it above focus views.
func build_repair_panel() -> void:
	repair_layer = CanvasLayer.new()
	repair_layer.layer = 20
	add_child(repair_layer)
	repair_panel = PanelContainer.new()
	repair_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	repair_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	repair_panel.offset_left = -560
	repair_panel.offset_right = -18
	repair_panel.offset_top = 420
	repair_layer.add_child(repair_panel)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	repair_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	var title := Label.new()
	title.text = "REPAIR STATUS  (debug)"
	title.add_theme_font_size_override("font_size", 16)
	column.add_child(title)
	repair_summary = Label.new()
	repair_summary.add_theme_font_size_override("font_size", 13)
	column.add_child(repair_summary)
	repair_rows = VBoxContainer.new()
	repair_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(repair_rows)
	var settings := ConfigFile.new()
	var enabled: bool = GameMode.dev() and settings.load(DEBUG_SETTINGS) == OK and settings.get_value("overlay", "repair_status", false)
	repair_toggle.set_pressed_no_signal(enabled)
	repair_panel.visible = enabled
	repair_toggle.toggled.connect(func(value: bool):
		repair_panel.visible = value
		settings.set_value("overlay", "repair_status", value)
		settings.save(DEBUG_SETTINGS))

func refresh_repair_status(rows: Array[Dictionary]) -> void:
	while repair_rows.get_child_count() < rows.size():
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(14, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(swatch)
		var name_label := Label.new()
		name_label.custom_minimum_size.x = 125
		line.add_child(name_label)
		var detail := Label.new()
		detail.add_theme_font_size_override("font_size", 13)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.custom_minimum_size.x = 380
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(detail)
		repair_rows.add_child(line)
	var counts := {RepairStatus.FAULT: 0, RepairStatus.PARTIAL: 0, RepairStatus.DONE: 0}
	for index in range(rows.size()):
		var entry: Dictionary = rows[index]
		var line: HBoxContainer = repair_rows.get_child(index)
		(line.get_child(0) as ColorRect).color = RepairStatus.color(entry.state)
		(line.get_child(1) as Label).text = entry.label
		(line.get_child(2) as Label).text = entry.detail
		if counts.has(entry.state): counts[entry.state] += 1
	repair_summary.text = "%d broken · %d in progress · %d done" % [counts[RepairStatus.FAULT], counts[RepairStatus.PARTIAL], counts[RepairStatus.DONE]]

func refresh_audio_panel() -> void:
	for bus in audio_sliders:
		var percent := AudioMix.level(bus) * 100.0
		audio_sliders[bus].set_value_no_signal(percent)
		audio_values[bus].text = "%d%%" % roundi(percent)

func save_audio_mix() -> void:
	var error := AudioMix.save()
	audio_saved_label.text = ("Saved to " + AudioMix.save_location()) if error == OK else "Could not save levels (error %d)" % error

func make_button(text: String, parent: Control) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	return button

func enable_first_person() -> void:
	fps_mode = true
	main_panel.hide()
	cleaning_panel.hide()
	reticle = Label.new()
	reticle.text = "+"
	reticle.add_theme_color_override("font_outline_color", Color.BLACK)
	reticle.add_theme_constant_override("outline_size", 4)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.offset_left = -6
	reticle.offset_top = -12
	# The overlay's prompt sits under the crosshair: only what works on the aimed thing.
	overlay = Overlay.instantiate()
	add_child(overlay)
	interaction_hint = overlay.prompt
	notice_label = Label.new()
	notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_label.add_theme_color_override("font_outline_color", Color.BLACK)
	notice_label.add_theme_constant_override("outline_size", 3)
	notice_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	notice_label.offset_left = 24
	notice_label.offset_top = 18
	# Clear of the shop bar on the right.
	notice_label.offset_right = overlay.shop_bar.offset_left - 24
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice_label.text = "BENCH / REPAIR SHOP"
	add_child(notice_label)
	controls_label.text = "\n".join(["WASD  move", "Mouse  look", "E  interact with what you aim at", "Click  focus on a part / use the tool",
		"Hold LMB  use the tool (blow, spray, heat)", "RMB + mouse  rotate the held part", "F  flip the held part", "R  focus on the held part",
		"T  tool bag", "Q  put the tool away, then the part back", "N  neighbourhood map"] + (["B  build view"] if build_hint else [])
		+ ["F1-F4  computer pages: board, bench, ledger, shop", "M  mute", "F5 / F9  quicksave / load", "Tab / Esc  release the mouse, this menu"])
	menu_section_buttons.controls.get_parent().show()

func set_menu_open(value: bool) -> void:
	if not fps_mode: return
	cleaning_panel.visible = value and (tool_overlay == null or not tool_overlay.visible)
	reticle.visible = not value

## `parcel` is the delivery box's location; "held" means it is being carried, "empty" that the
## emptied box is.
func update_reticle(hit: Dictionary, tools: Node, inspection: Node, service: Node, captured: bool, seated: bool = false, parcel := "") -> void:
	if not fps_mode: return
	set_menu_open(not captured)
	var action: String = hit.get("action", "")
	var prompt := ""
	if seated: action = "seated"
	# Only what works on the aimed thing; the hands panel shows the held items' keys and the
	# Escape menu's Controls section the rest.
	if parcel in ["held", "empty"]:
		prompt = "[E] set the parcel down here" if action == "desk" else "Carry the parcel to the repair desk"
		if parcel == "empty": prompt = "[E] set the empty box down on the floor or desk"
		interaction_hint.text = prompt if captured else "Mouse released — Tab/Esc to resume"
		return
	match action:
		"seated": prompt = "[Hold LMB + move] rock the card in its slot   [E] remove GPU"
		"computer": prompt = "[E] use the shop computer"
		"register": prompt = "[E] use the cash register"
		"cash": prompt = "[E] take cash and open the register"
		"card": prompt = "[E] take card and open the reader"
		"delivery_box": prompt = "[E] open the box"
		"parcel": prompt = "[E] pick up the parcel"
		"empty_box": prompt = "[E] pick up the empty box and move it aside"
		"exit_door": prompt = "[E] leave the shop and end the day"
		"sealed_box": prompt = "Thermal camera, still sealed"
		"screw", "screw_hole": prompt = "[E] pick up GPU   [Click] focus" if tools.equipped_tool != "" else "Screwdriver required"
		"gpu": prompt = "[E] pick up GPU   [Click] focus" if tools.focus_tool() else "[E] pick up / remove GPU"
		"test_board": prompt = "[E] connect / remove GPU"
		"monitor_power": prompt = "[E] monitor power"
		"toolbox": prompt = "[E] unroll tool bag"
		"screwdriver", "air-blower", "dev-blower", "thermal-camera", "spudger", "ipa-wipe", "paste-syringe", "fan-oiler", "loupe", "heat-gun", "suction-pen", "electric-screwdriver", "screw-plate": prompt = "[E] pick up " + action.replace("-", " ")
		# Its glowing cup and knob load it (gpu_paint.gd lights them while it is aimed at).
		"spray-gun": prompt = "[E] pick up spray gun   ·   glowing cup: colour   ·   back knob: finish"
		"paint_colour": prompt = "[E] next paint colour"
		"paint_finish": prompt = "[E] switch matte / gloss"
		"cable": prompt = "[E] connect / disconnect fan cable"
		"assembly": prompt = "[E] inspect GPU / lift loosened assembly"
		"desk":
			if tools.equipped_tool != "" or service.held_part != "" or inspection.held: prompt = "[E] place on desk"
	interaction_hint.text = prompt if captured else "Mouse released — Tab/Esc to resume"

## At the shop computer the cursor works the screen; the pause menu, reticle and hints stay
## away (the portal's own footer says how to step away).
func set_computer_mode(active: bool) -> void:
	if not fps_mode: return
	set_menu_open(false)
	reticle.visible = not active
	interaction_hint.text = ""
	if active: show_map(false)

## The neighbourhood map shown with N, centred over the view on a dimmed backdrop.
func add_map_overlay(map: Control) -> void:
	map_backdrop = ColorRect.new()
	map_backdrop.name = "MapBackdrop"
	map_backdrop.color = Color(0.02, 0.03, 0.04, 0.55)
	map_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(map_backdrop)
	map_overlay = map
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		map.set("offset_" + side, MAP_MARGIN * (1 if side in ["left", "top"] else -1))
	map_backdrop.add_child(map)
	map_backdrop.hide()

func toggle_map() -> void:
	show_map(map_backdrop != null and not map_backdrop.visible)

func show_map(value: bool) -> void:
	if map_backdrop == null: return
	map_backdrop.visible = value
	if value: map_overlay.queue_redraw()

func map_open() -> bool:
	return map_backdrop != null and map_backdrop.visible

func set_status(text: String) -> void:
	status_label.text = text
	if notice_label != null: notice_label.text = text

func set_testing_mode(value: bool) -> void:
	service_controls.visible = not value
	assembly_controls.visible = not value
	service_label.visible = not value
	turn_progress.visible = not value

func refresh(held: bool, moving: bool, tools: Node, service: Node, cleaning: Node, station: Node) -> void:
	var busy: bool = moving or tools.busy or service.busy or station.moving
	test_button.text = "Remove GPU from test board" if station.installed else "Connect GPU to test board"
	test_button.disabled = busy or held or service.held_part != "" or tools.equipped_tool != ""
	inspect_button.text = "Set GPU down" if held else "Inspect GPU"
	inspect_button.disabled = busy or station.installed
	flip_button.visible = held
	flip_button.disabled = busy or station.installed
	for button in view_buttons:
		button.disabled = held or busy
	toolbox_button.text = "Close toolbox" if tools.open else "Open toolbox"
	toolbox_button.disabled = busy or station.installed
	equip_button.visible = tools.equipped_tool == ""
	equip_button.disabled = busy or station.installed or "screwdriver" in tools.locked
	dev_blower_button.visible = GameMode.dev() and tools.equipped_tool == ""
	dev_blower_button.disabled = busy or station.installed or "dev-blower" in tools.locked
	return_button.visible = tools.equipped_tool != ""
	return_button.text = "Return " + tools.NAMES.get(tools.equipped_tool, "screwdriver")
	return_button.disabled = busy or station.installed
	cable_button.text = "Reconnect cable" if not service.cable_connected else "Unplug cable"
	cable_button.disabled = busy or station.installed or tools.equipped_tool != ""
	# A held refit button stays enabled until release so it still emits button_up.
	refit_button.visible = not service.removed.is_empty() or refit_button.button_pressed
	refit_button.disabled = station.installed or (busy and service.active_screw == "") or not tools.driver_equipped()
	fan_button.text = "Pick up fan" if "fan-assembly" in service.removed else "Lift fan"
	cooler_button.text = "Pick up heatsink" if "cooler-assembly" in service.removed else "Lift heatsink"
	fan_button.disabled = busy or station.installed or service.held_part != "" or tools.equipped_tool != ""
	cooler_button.disabled = fan_button.disabled
	assembly_refit_button.visible = service.held_part != "" or "fan-assembly" in service.removed or "cooler-assembly" in service.removed
	assembly_refit_button.disabled = busy or station.installed or tools.equipped_tool != ""
	assembly_store_button.visible = service.held_part != ""
	assembly_store_button.disabled = busy or station.installed
	debug_disassemble_button.disabled = busy or held or station.installed
	debug_reassemble_button.disabled = busy or held or station.installed or (service.removed.is_empty() and service.cable_connected and service.turns.is_empty())
	mute_button.text = "Sound off" if service.muted else "Sound on"
	var fan_count := 0
	var cooler_count := 0
	for id in service.removed:
		if id in service.fan_screws: fan_count += 1
		if id in service.cooler_screws: cooler_count += 1
	service_label.text = "Equipped: %s  |  Cable: %s  |  Fan screws: %d/%d out  |  Cooler screws: %d/%d out  |  Fan: %s  |  Heatsink: %s" % [
		tools.equipped_tool if tools.equipped_tool != "" else "empty hands", "connected" if service.cable_connected else "unplugged",
		fan_count, service.fan_screws.size(), cooler_count, service.cooler_screws.size(),
		"off" if "fan-assembly" in service.removed else "mounted", "off" if "cooler-assembly" in service.removed else "mounted"]
	turn_progress.visible = service.active_screw != ""
	if turn_progress.visible:
		turn_progress.value = service.turns[service.active_screw].progress * 100
	refresh_cleaning(cleaning)

func refresh_bearing(bearing: Node) -> void:
	debug_dry_bearing_button.disabled = bearing.dry and bearing.opened.is_empty() and not bearing.shaft_clean
	debug_oil_bearing_button.disabled = not bearing.dry

func refresh_paste(paste: Node) -> void:
	debug_dry_paste_button.disabled = paste.dried
	debug_repaste_button.disabled = paste.is_fresh() and not paste.dried

func refresh_cleaning(cleaning: Node) -> void:
	highlight_dust_button.set_pressed_no_signal(cleaning.highlighted)
	highlight_dust_button.disabled = cleaning.celebrated
	debug_clean_button.disabled = cleaning.celebrated
	var percent: int = floori(cleaning.progress * 100.0)
	clean_label.text = "Dust cleaning: %d%%" % percent
	part_clean_label.text = "PCB %d%%  |  Fan %d%%  |  Heatsink %d%%" % [
		floori(cleaning.part_progress("board") * 100.0),
		floori(cleaning.part_progress("fan-assembly") * 100.0),
		floori(cleaning.part_progress("cooler-assembly") * 100.0)]
	if cleaning.highlighted:
		remaining_label.text = "Remaining dust highlighted through parts. " + cleaning.remaining_hint()
	elif cleaning.target_part == "":
		remaining_label.text = cleaning.remaining_hint()
	else:
		remaining_label.text = "Cleaning %s: %d%%" % [String(cleaning.target_part).replace("-assembly", "").capitalize(),
			floori(cleaning.part_progress(cleaning.target_part) * 100.0)]

func refresh_tool_menu(tools: Node, service: Node, selecting: bool) -> void:
	if tool_overlay == null or not tool_overlay.visible: return
	for id in tool_buttons:
		var button: Button = tool_buttons[id]
		button.text = button.get_meta("label") + ("  [Equipped]" if tools.equipped_tool == id else "")
		button.disabled = selecting or tools.busy or service.busy or id in tools.locked
	tool_close_button.disabled = selecting

func hide_tool_menu() -> void:
	if tool_overlay != null: tool_overlay.hide()
	set_menu_open(false)
