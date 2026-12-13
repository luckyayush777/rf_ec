extends Node3D
const GameMode = preload("res://scripts/game_mode.gd")

const Contract = preload("res://scripts/asset_contract.gd")
const Rules = preload("res://scripts/service_rules.gd")
const Picker = preload("res://scripts/interaction_picker.gd")
const Paste = preload("res://scripts/gpu_paste.gd")
const Bearing = preload("res://scripts/gpu_bearing.gd")
const AudioMix = preload("res://scripts/audio_mix.gd")
const RepairStatus = preload("res://scripts/repair_status.gd")
const RepairJobs = preload("res://scripts/repair_jobs.gd")
const Connector = preload("res://scripts/gpu_connector.gd")
const GpuStyle = preload("res://scripts/gpu_style.gd")
const DeliveryWindow = preload("res://scripts/delivery_window.gd")
const DayCycle = preload("res://scripts/day_cycle.gd")
const OutdoorScenery = preload("res://scripts/outdoor_scenery.gd")
const ShopInventory = preload("res://scripts/shop_inventory.gd")
const StarterShop = preload("res://scripts/starter_shop.gd")
const BuildView = preload("res://scripts/build_view.gd")
const Glue = preload("res://scripts/gpu_glue.gd")
const Paint = preload("res://scripts/gpu_paint.gd")
const NeighbourhoodMap = preload("res://scripts/neighbourhood_map.gd")
const MapDisplay = preload("res://scripts/map_display.gd")
const RefitFeedback = preload("res://scripts/refit_feedback.gd")
const SaveGame = preload("res://scripts/save_game.gd")
## The parcel rides low in both hands, tilted so its lid (and paperwork) faces the player.
## Drawn a little smaller and close, so it neither fills the view nor sinks into the desk.
## (0.8 scale, tilted 0.45 rad about X.)
const PARCEL_POSE := Transform3D(Basis(Vector3(0.8, 0, 0), Vector3(0, 0.72036, 0.34798), Vector3(0, -0.34798, 0.72036)), Vector3(0.0, -1.8, -3.6))
## Rendered acceptance runs (`-- --capture`) keep the base viewport size so PNGs stay comparable; play opens at the project's 1920x1080 window.
const CAPTURE_SIZE := Vector2i(1280, 800)
@onready var camera_rig = $CameraRig
@onready var inspection = $Inspection
@onready var tools = $Tools
@onready var service = $Service
@onready var cleaning = $Cleaning
@onready var gpu: Node3D = $GPUAsset
@onready var testing_desk: Node3D = $TestingDesk
@onready var test_monitor: Node3D = $TestMonitor
@onready var testing_station: Node = $TestingStation
@onready var hud: CanvasLayer = $HUD
@onready var thermal: Node = $Thermal
@onready var thermal_viewer: Node = $ThermalViewer
@onready var computer: Node3D = $ShopComputer
@onready var queue_monitor: Node3D = $JobQueueMonitor
@onready var delivery_box: Node3D = $DeliveryBox
## Product play opens an empty starter shop with the job loop and supply store.
## Fixtures get the original three-fault walk-in card unless they opt into the job loop
## or progression before adding the scene.
var job_flow := false
## Normal play uses progression; fixtures can opt in before adding the scene to the tree.
var progression_enabled := false
var shop: Node
## Progression play only: the top-down floor plan for expansions and equipment (B).
var build_view: Node
var jobs: Node
var asset_contract: Dictionary
var service_rules: RefCounted
var picker: RefCounted
var dragging_button := 0
var press_position := Vector2.ZERO
var dragged := false
var service_press := false
var jaws: Array[Node3D] = []
var hover_elapsed := 0.0
var tool_menu_open := false
var tool_selection_busy := false
var closeup: CanvasLayer
var paste: Node
var bearing: Node
var refit_feedback: Node
var connector: Node
## Megacorp warranty glue over the screws (gpu_glue.gd).
var glue: Node
## A customer's respray of the fan shroud (gpu_paint.gd).
var paint: Node
## The neighbourhood map: N shows it over the view; the bought wall screen shows it too.
var map_overlay: Control
var map_display: Node3D
var gpu_style: Node
var placement_marker: MeshInstance3D
var placement_material: StandardMaterial3D
var status_elapsed := 0.0
## The close-up to reopen after the tool bag closes, when T was pressed inside one.
var focus_return: Node3D
## First-person play only: the parcel hatch, the mountain view and the time of day.
var delivery_window: Node3D
var register: Control
var scenery: Node3D
var day_cycle: Node
## The authored desk spot of the delivery box: the reference for parking empty packaging.
var parcel_spot: Vector3

func _ready() -> void:
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		get_window().size = CAPTURE_SIZE
	AudioMix.ensure_buses()
	progression_enabled = progression_enabled or get_tree().current_scene == self
	job_flow = job_flow or progression_enabled
	gpu.name = "gpu"
	asset_contract = Contract.bind_parts(gpu)
	gpu_style = GpuStyle.new()
	gpu_style.name = "GpuStyle"
	add_child(gpu_style)
	gpu_style.configure(gpu)
	service_rules = Rules.new(asset_contract.service_parts,
		[{"assembly": "cooler-assembly", "fastenersRequire": ["fan-plug"]}], Paste.SURFACES + Bearing.SURFACES, Bearing.OPENINGS)
	if not asset_contract.errors.is_empty() or not service_rules.errors.is_empty():
		var message := "Asset setup failed: " + str(asset_contract.errors + service_rules.errors)
		push_error(message)
		hud.set_status(message)
		set_process(false)
		set_process_unhandled_input(false)
		return
	var floor_node := testing_desk.find_child("floor", true, false)
	if floor_node:
		floor_node.get_parent().remove_child(floor_node)
		floor_node.queue_free()
	var tabletop := testing_desk.find_child("desk-top", true, false) as MeshInstance3D
	if tabletop == null:
		push_error("Testing desk is missing desk-top")
		return
	var table_bounds: AABB = tabletop.global_transform * tabletop.get_aabb()
	testing_desk.position += Vector3(14.5 - table_bounds.position.x, -table_bounds.end.y, -table_bounds.get_center().z)
	table_bounds = tabletop.global_transform * tabletop.get_aabb()
	var board: Node3D = testing_desk.find_child("gpu-testing-board", true, false)
	board.scale *= Vector3(0.67, 0.5, 0.67)
	if progression_enabled: StarterShop.prepare(self)
	# Scale the holder around its authored card center, keeping it on the mat.
	var card_center: Vector3 = $RepairDesk.to_local(gpu.global_transform * Contract.bounds_in(gpu).get_center())
	var holder_shift := Vector3(card_center.x + 2.3, 0, card_center.z - 0.7)
	for holder in $RepairDesk.get_children():
		if String(holder.name).begins_with("Jaw") or String(holder.name).begins_with("HolderRail"):
			holder.position = Vector3(-2.3, 0.08, 0.7) + (holder.position - Vector3(-2.3, 0.08, 0.7)) * 0.25
			holder.position += holder_shift
			holder.scale *= 0.25
	camera_rig.testing_target = table_bounds.get_center() + Vector3(0, 1.2, 0)
	if camera_rig.legacy_test_mode: camera_rig.select_view("repair")
	else:
		$ShopInterior.enclose_room()
		if progression_enabled: StarterShop.enclose(self)
		camera_rig.build_collisions(self)
	inspection.configure(gpu, camera_rig.camera, Contract.bounds_in(gpu))
	inspection.can_interact = func(): return gpu.visible and not service.busy and service.held_part == "" and not tools.busy and not testing_station.installed and not testing_station.moving and (inspection.held or near_node(gpu))
	tools.configure($RepairDesk/Toolbox, camera_rig.camera, self,
		func(id: String): return not service.busy and not inspection.moving and (tool_menu_open or tools.equipped_tool != "" or near_node(tools.tool_node(id) if id != "toolbox" else $RepairDesk/Toolbox)))
	service.configure(asset_contract, service_rules, self, camera_rig.camera,
		func(): return not tools.busy and not inspection.moving and not testing_station.installed and not testing_station.moving and (inspection.held or service.held_part != "" or near_node(gpu)),
		func(): return tools.equipped_tool)
	for node in $RepairDesk.find_children("Jaw*", "Node3D", true, false):
		jaws.append(node)
		node.set_meta("home_z", node.position.z)
		node.set_meta("opening_direction", signf(node.position.z - card_center.z))
	$RepairDesk/Tabletop.set_meta("action", "desk")
	$RepairDesk/Mat.set_meta("action", "desk")
	for node in $RepairDesk.get_children():
		if String(node.name).begins_with("Grid") or String(node.name).begins_with("MatPocket"):
			node.set_meta("action", "desk")
	testing_station.configure(gpu, testing_desk.find_child("gpu-testing-board", true, false), test_monitor,
		inspection, service, tools, cleaning)
	if progression_enabled: tools.place_stands($RepairDesk, true)
	# Before the picker and thermal viewer cache the card's meshes, so the glue is pickable.
	glue = Glue.new()
	glue.name = "Glue"
	add_child(glue)
	glue.configure(self)
	service.screw_block = glue.screw_block
	picker = Picker.new()
	picker.configure(self, gpu, camera_rig.camera, service)
	cleaning.configure(gpu, picker, tools)
	cleaning.fan_blown.connect(testing_station.blow_fan)
	paste = Paste.new()
	paste.name = "Paste"
	add_child(paste)
	paste.configure(self)
	paste.chipped.connect(cleaning.puffs.chip)
	paste.shed.connect(cleaning.puffs.debris)
	service.assembly_seated.connect(func(id: String): if id == "cooler-assembly": paste.seat())
	service.assembly_detached.connect(func(id: String): if id == "cooler-assembly": paste.lift())
	bearing = Bearing.new()
	bearing.name = "Bearing"
	add_child(bearing)
	bearing.configure(self)
	service.refit_block = bearing.refit_block
	testing_station.bearing = bearing
	paint = Paint.new()
	paint.name = "Paint"
	add_child(paint)
	paint.configure(self)
	# After the paste and bearing: it judges their state as an assembly goes back on.
	refit_feedback = RefitFeedback.new()
	refit_feedback.name = "RefitFeedback"
	add_child(refit_feedback)
	refit_feedback.configure(self)
	connector = Connector.new()
	connector.name = "Connector"
	add_child(connector)
	connector.configure(self)
	thermal.configure(self)
	thermal_viewer.configure(self)
	job_flow = job_flow or get_tree().current_scene == self
	parcel_spot = delivery_box.global_position
	jobs = RepairJobs.new()
	jobs.name = "Jobs"
	add_child(jobs)
	jobs.configure(self, delivery_box, job_flow)
	if progression_enabled:
		shop = ShopInventory.new()
		shop.name = "ShopInventory"
		add_child(shop)
		shop.configure(self, jobs)
		shop.notice.connect(hud.set_status)
		if not camera_rig.legacy_test_mode:
			build_view = BuildView.new()
			build_view.name = "BuildView"
			add_child(build_view)
			build_view.configure(self)
			hud.build_hint = true
	# After the picker: none of the outdoor view takes clicks.
	if not camera_rig.legacy_test_mode:
		scenery = OutdoorScenery.new()
		scenery.name = "OutdoorScenery"
		add_child(scenery)
		delivery_window = DeliveryWindow.new()
		delivery_window.name = "DeliveryWindow"
		add_child(delivery_window)
		delivery_window.configure(self, delivery_box)
		var counter_layer := CanvasLayer.new()
		counter_layer.layer = 30
		add_child(counter_layer)
		register = preload("res://scripts/register.gd").new()
		counter_layer.add_child(register)
		register.configure(self)
		delivery_window.arrived.connect(refresh_ui)
		day_cycle = DayCycle.new()
		day_cycle.name = "DayCycle"
		add_child(day_cycle)
		day_cycle.configure(self, jobs, scenery)
		day_cycle.notice.connect(hud.set_status)
		hud.debug_light_changed.connect(day_cycle.set_light_scale)
		hud.show_light_level(day_cycle.light_scale)
		# Like repair speeds, a saved light level applies to play, not to fixtures.
		if get_tree().current_scene == self: hud.load_light_level()
	# Before the computer, whose catalog photographs the wall screen.
	if progression_enabled:
		map_display = MapDisplay.new()
		map_display.name = "MapDisplay"
		add_child(map_display)
		map_display.configure(jobs)
	computer.configure(self, jobs)
	queue_monitor.configure(jobs)
	map_overlay = NeighbourhoodMap.new()
	map_overlay.name = "NeighbourhoodMap"
	hud.add_map_overlay(map_overlay)
	map_overlay.configure(jobs)
	hud.debug_turf_opacity_changed.connect(func(ours: float, war: float):
		NeighbourhoodMap.our_alpha = ours
		NeighbourhoodMap.war_alpha = war
		map_overlay.queue_redraw()
		if map_display != null: map_display.map.queue_redraw())
	# Like the light level, saved turf opacities apply to play, not to fixtures.
	if get_tree().current_scene == self: hud.load_turf_opacity()
	if job_flow and not progression_enabled: tools.set_locked("thermal-camera", true)
	else: $ThermalCameraBox.visible = false
	jobs.notice.connect(hud.set_status)
	jobs.changed.connect(refresh_ui)
	computer.used.connect(hud.set_computer_mode)
	hud.view_requested.connect(select_view)
	hud.test_requested.connect(toggle_test_gpu)
	hud.inspect_requested.connect(toggle_inspection)
	hud.flip_requested.connect(inspection.flip)
	hud.toolbox_requested.connect(open_tool_menu)
	hud.tool_selected.connect(select_tool)
	hud.tool_menu_closed.connect(close_tool_menu)
	hud.equip_requested.connect(tools.equip)
	hud.dev_blower_requested.connect(func(): tools.equip("dev-blower"))
	hud.highlight_dust_requested.connect(cleaning.toggle_highlight)
	hud.debug_clean_requested.connect(debug_clean_gpu)
	hud.debug_disassemble_requested.connect(debug_disassemble_gpu)
	hud.debug_reassemble_requested.connect(debug_reassemble_gpu)
	hud.debug_dry_paste_requested.connect(paste.debug_dry)
	hud.debug_repaste_requested.connect(paste.debug_repaste)
	hud.debug_dry_bearing_requested.connect(bearing.debug_dry)
	hud.debug_oil_bearing_requested.connect(bearing.debug_oil)
	hud.debug_connector_requested.connect(connector.debug_cycle)
	hud.debug_glue_requested.connect(glue.debug_seal)
	hud.debug_fix_return_requested.connect(debug_fix_and_return)
	hud.debug_kit_out_requested.connect(func():
		if shop != null: shop.debug_kit_out()
		else: hud.set_status("Kit-out needs the progression shop (play from the main scene)."))
	hud.debug_ladder_requested.connect(func():
		if not GameMode.dev(): return
		hud.set_status("Debug: the board is the job ladder (seed %d)." % jobs.LADDER_SEED if jobs.reseed(jobs.LADDER_SEED, true)
			else "Debug: return the card on the bench before posting the job ladder."))
	hud.debug_repair_speed_changed.connect(set_debug_repair_speed)
	hud.debug_glue_soft_time_changed.connect(func(seconds: float): glue.soft_time = seconds)
	hud.debug_advance_clock_requested.connect(func(): if GameMode.dev(): jobs.shop_minutes += 60.0)
	# Play in either mode uses the project's tuning (`tuning/`); fixtures start at authored rates.
	if get_tree().current_scene == self: hud.load_repair_speeds()
	hud.return_requested.connect(tools.return_tool)
	hud.cable_requested.connect(service.toggle_cable)
	hud.assembly_requested.connect(lift_assembly)
	hud.assembly_refit_requested.connect(refit_assembly)
	hud.assembly_store_requested.connect(service.store_assembly)
	hud.refit_started.connect(begin_refit)
	hud.refit_ended.connect(func():
		service.end_screw()
		hud.refresh(inspection.held, inspection.moving, tools, service, cleaning, testing_station))
	hud.mute_requested.connect(func():
		service.set_muted(not service.muted)
		cleaning.set_muted(service.muted)
		paste.set_muted(service.muted)
		bearing.set_muted(service.muted)
		refit_feedback.set_muted(service.muted)
		glue.set_muted(service.muted)
		paint.set_muted(service.muted)
		jobs.set_muted(service.muted)
		testing_station.set_muted(service.muted)
		test_monitor.set_muted(service.muted)
		inspection.set_muted(service.muted)
		delivery_box.set_muted(service.muted)
		if delivery_window != null: delivery_window.set_muted(service.muted)
		if shop != null: shop.set_muted(service.muted)
		computer.set_muted(service.muted))
	inspection.changed.connect(refresh_ui)
	tools.changed.connect(refresh_ui)
	service.changed.connect(refresh_ui)
	cleaning.changed.connect(func(): hud.refresh_cleaning(cleaning))
	paste.changed.connect(func(): hud.refresh_paste(paste))
	bearing.changed.connect(func(): hud.refresh_bearing(bearing))
	testing_station.changed.connect(refresh_ui)
	test_monitor.changed.connect(refresh_ui)
	tools.notice.connect(hud.set_status)
	service.notice.connect(hud.set_status)
	cleaning.notice.connect(hud.set_status)
	# The first customer's card: once it is spotless, say how it goes back.
	cleaning.notice.connect(func(_text: String):
		var hint := first_return_hint()
		if hint != "": hud.set_status(hint))
	testing_station.notice.connect(hud.set_status)
	test_monitor.notice.connect(hud.set_status)
	paste.notice.connect(hud.set_status)
	bearing.notice.connect(hud.set_status)
	glue.notice.connect(hud.set_status)
	paint.notice.connect(hud.set_status)
	connector.notice.connect(hud.set_status)
	refresh_ui()
	hud.refresh_paste(paste)
	hud.refresh_bearing(bearing)
	if not camera_rig.legacy_test_mode:
		hud.enable_first_person()
		hud.overlay.configure(self)
	closeup =preload("res://scripts/bench_closeup.gd").new()
	add_child(closeup)
	closeup.configure(self)
	placement_marker = MeshInstance3D.new()
	placement_marker.name = "PlacementMarker"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.22
	ring.outer_radius = 0.27
	placement_marker.mesh = ring
	placement_material = StandardMaterial3D.new()
	placement_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	placement_marker.material_override = placement_material
	placement_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(placement_marker)
	placement_marker.hide()
	hud.save_requested.connect(func(): quicksave())
	hud.load_requested.connect(load_game)
	hud.player_mode_requested.connect(func(player: bool):
		if not saves_enabled(): return
		GameMode.remember(player)
		load_game(""))
	if get_tree().current_scene == self and progression_enabled:
		hud.show_saves(true)
		boot_save.call_deferred()

## Product play: a load carried across the scene reload, or one asked for on the command line.
## Without one it is a new game, which opens on the first customer.
func boot_save() -> void:
	var status := SaveGame.boot(self)
	if status != "": hud.set_status(status)
	else: welcome()
	hud.refresh_saves()

## A new game's first minute: the first customer is already on the garden path with their card,
## and the player starts facing the delivery hatch they are walking up to.
func welcome() -> void:
	if delivery_window == null: return
	jobs.welcome()
	var body: Node3D = camera_rig.body
	if body == null: return
	var to_hatch: Vector3 = delivery_window.sill_transform().origin - body.global_position
	camera_rig.look_yaw = atan2(-to_hatch.x, -to_hatch.z)
	camera_rig.update_camera()

## Once the first customer's card is clean and back together, how it goes back: they have not
## used the computer's bench page yet. Empty for any other job, or before then.
func first_return_hint() -> String:
	var job: Dictionary = jobs.active()
	if not job.get("first", false) or job.state != "bench" or jobs.return_block() != "" or not jobs.problems().is_empty(): return ""
	return "%s's card is spotless. Hand it back: click the shop computer by the front wall, open My bench (F2) and press Return." % job.customer

## F5 and the Saves menu.
func quicksave() -> void:
	if not saves_enabled(): return
	var problem := SaveGame.save_slot(self, SaveGame.QUICKSAVE, "Quicksave")
	hud.set_status(problem if problem != "" else "Saved: %s. F9 loads it." % RepairJobs.clock_text(jobs.shop_minutes))
	hud.refresh_saves()

## F9 and the Saves menu: restarts the scene with `path` loaded (empty: a new game).
func load_game(path: String) -> void:
	if not saves_enabled(): return
	var problem := SaveGame.request_load(self, path)
	if problem != "": hud.set_status(problem)

## Saving and loading reload the running scene, so they belong to product play only.
func saves_enabled() -> bool:
	return progression_enabled and get_tree().current_scene == self

func near_node(node: Node3D) -> bool:
	return camera_rig.legacy_test_mode or camera_rig.camera.global_position.distance_to(node.global_position) <= camera_rig.REACH

func interaction_hit(point: Vector2) -> Dictionary:
	var hit: Dictionary = picker.hit_at(point)
	if not camera_rig.legacy_test_mode and hit.has("point") and camera_rig.camera.global_position.distance_to(hit.point) > camera_rig.REACH:
		return {}
	return hit

func ready_for_action() -> bool:
	return (build_view == null or not build_view.active) and settled()

## Nothing on the bench is mid-motion: no lift, tool, screw, test-board slide, job step or day change.
func settled() -> bool:
	return not inspection.moving and not tools.busy and not service.busy and not testing_station.moving and (jobs == null or not jobs.busy) and (day_cycle == null or not day_cycle.busy)

func select_view(view: String) -> void:
	if not camera_rig.legacy_test_mode: return
	if inspection.held or service.held_part != "" or not ready_for_action(): return
	camera_rig.select_view(view)
	hud.set_testing_mode(view == "testing")
	refresh_ui()

func toggle_test_gpu() -> void:
	if not ready_for_action(): return
	if not near_node(testing_station.board): return
	if tools.equipped_tool != "":
		hud.set_status("Return the tool before handling the GPU on the test board.")
		return
	var was_installed: bool = testing_station.installed
	if testing_station.toggle_gpu():
		if camera_rig.legacy_test_mode: camera_rig.select_view("repair" if was_installed else "testing")
		hud.set_testing_mode(not was_installed)

func set_debug_repair_speed(id: String, multiplier: float) -> void:
	match id:
		"dust": cleaning.debug_clear_speed = multiplier
		"scrape": paste.debug_scrape_speed = multiplier
		"wipe":
			paste.debug_wipe_speed = multiplier
			bearing.debug_wipe_speed = multiplier
		"suction": glue.debug_suck_speed = multiplier

func debug_clean_gpu() -> void:
	if not GameMode.dev() or not gpu.visible: return
	cleaning.debug_clean()

func debug_disassemble_gpu() -> void:
	if not GameMode.dev() or not gpu.visible or not ready_for_action() or inspection.held or testing_station.installed: return
	cleaning.end()
	# The shortcut skips the glue along with the screwdriver work.
	glue.set_sealed([])
	if service.debug_disassemble():
		if camera_rig.legacy_test_mode: camera_rig.select_view("repair")
		hud.set_testing_mode(false)
		refresh_ui()

func debug_reassemble_gpu() -> void:
	if not GameMode.dev() or not gpu.visible or not ready_for_action() or inspection.held or testing_station.installed or bearing.moving: return
	cleaning.end()
	# A pulled rotor or peeled sticker goes back first; the fan cannot mount open.
	if not bearing.opened.is_empty(): bearing.close_all()
	if service.debug_reassemble(): refresh_ui()

## Debug: the card on the bench is repaired at once (glue off, reassembled, every fault fixed)
## and goes back to its client through the normal return, so it is paid and scored as usual.
func debug_fix_and_return() -> void:
	if not GameMode.dev(): return
	var job: Dictionary = jobs.active()
	if job.is_empty() or job.state != "bench":
		hud.set_status("Debug: no unboxed card on the bench to fix and return.")
		return
	if not ready_for_action() or inspection.held or testing_station.installed:
		hud.set_status("Debug: set the card down and take it off the test board first.")
		return
	cancel_press()
	if closeup.mode != "": closeup.close()
	if tools.equipped_tool != "": await tools.return_tool()
	glue.set_sealed([])
	if not bearing.opened.is_empty(): bearing.close_all()
	if not service.removed.is_empty() or not service.cable_connected or not service.turns.is_empty() or service.held_part != "":
		service.debug_reassemble(true)
	cleaning.debug_clean()
	paste.set_fresh()
	bearing.set_oiled()
	connector.set_state("ok")
	paint.debug_finish()
	var result: Dictionary = jobs.return_card()
	if result.is_empty(): hud.set_status("Debug: the card could not go back: " + jobs.last_refusal)

func toggle_inspection() -> void:
	if service.held_part != "": return
	if inspection.held: inspection.put_down()
	else: inspection.lift()

func lift_assembly(id: String) -> void:
	if not ready_for_action() or service.held_part != "": return
	if inspection.held:
		inspection.put_down()
		if inspection.moving: await inspection.motion.finished
	service.lift_assembly(id)

func refit_assembly() -> void:
	if not ready_for_action(): return
	if inspection.held:
		inspection.put_down()
		if inspection.moving: await inspection.motion.finished
	service.refit_assembly()

func refresh_ui() -> void:
	hud.refresh(inspection.held, inspection.moving, tools, service, cleaning, testing_station)
	hud.refresh_tool_menu(tools, service, tool_selection_busy)
	# Build view keeps the status line for its own notices; leaving it refreshes the room's.
	if service.busy or tools.busy or (build_view != null and build_view.active): return
	if not camera_rig.legacy_test_mode and not gpu.visible:
		if not jobs.checkout.is_empty():
			hud.set_status("Finish payment at the register left of the hatch." if jobs.checkout_ready() else "Meet the customer at the hatch to take payment.")
			return
		var customer: String = jobs.active().get("customer", "")
		hud.set_status("Unboxing the card..." if jobs.busy else
			("Start with a blower-only cleaning job on the shop computer; F4 there opens the tool and equipment shop." if progression_enabled else "No card on the bench. Take a repair job on the shop computer by the front wall.") if jobs.active().is_empty() else
			"%s is walking the card up the garden path to the delivery hatch under the window." % customer if delivery_box.location == "outside" and delivery_window.visitor_coming() else
			"%s's parcel is on its way by courier. It comes in through the trade slot beside the delivery hatch." % customer if delivery_box.location == "outside" else
			"%s's parcel is on the counter by the %s under the window. Click it to carry it to the repair desk." % [customer,
				"trade slot" if jobs.is_tech(jobs.active()) else "delivery hatch"] if delivery_box.location == "sill" else
			"Carry the parcel to the repair desk, aim at a clear spot and press E or click to set it down. Q puts it back on the hatch." if delivery_box.location == "held" else
			"%s's card has arrived. Click the box on the repair desk to open it; %s." % [customer,
				"the tech's tag on the lid lists the faults they found" if jobs.is_tech(jobs.active()) else "the customer left a note on the lid"])
		return
	if not camera_rig.legacy_test_mode:
		var return_hint := first_return_hint()
		hud.set_status("Carrying the empty box. Aim at a clear patch of floor or desk and press E or click to set it down; Q puts it back." if carrying_empty_box() else
			return_hint if return_hint != "" else
			"GPU powered on the test board. Watch the monitor; hold LMB on the card and move the mouse to rock it in its slot. E removes it." if testing_station.installed else
			"Part in left hand. E on the mat places it and keeps your tool; R opens focus, T the tool bag. RMB rotates and F flips." if inspection.held or service.held_part != "" else
			"Thermal camera: hold RMB to scan visible surfaces. Q returns it to the stand." if tools.equipped_tool == "thermal-camera" else
			"E picks up a part with the blower equipped. Click a part to rotate and clean it in focus." if tools.blower_equipped() else
			"Click the board or a screw to work in focus. E picks up a part with the %s equipped." % tools.NAMES[tools.equipped_tool] if tools.driver_equipped() else
			"Click the GPU. Click the fan shroud, or place the plate on the back and drag either end outward." if tools.equipped_tool == "screw-plate" else
			"Click the GPU or the detached heatsink to scrape old paste in focus." if tools.equipped_tool == "spudger" else
			"Click the scraped die, heatsink base or detached fan to wipe in focus." if tools.equipped_tool == "ipa-wipe" else
			"Click the detached fan, pull its rotor, then hold on the bearing to oil it." if tools.equipped_tool == "fan-oiler" else
			"Click the clean GPU die, then hold to squeeze fresh paste." if tools.equipped_tool == "paste-syringe" else
			"Click the GPU to look over its gold fingers through the loupe." if tools.equipped_tool == "loupe" else
			"Click the GPU, then hold LMB to heat every glue blob facing you until they go soft. Q returns the gun to its stand." if tools.equipped_tool == "heat-gun" else
			"Click the GPU, then hold on softened glue to suck it off. Q returns the pen to the tool roll." if tools.equipped_tool == "suction-pen" else
			"Spray gun loaded with %s. Click the detached fan assembly, then hold LMB and sweep the spray over the shroud. Q returns the gun to its stand." % paint.paint_label(paint.gun_colour, paint.gun_finish) if tools.equipped_tool == "spray-gun" else
			"RMB + mouse rotates the held part. Aim at a clear table spot and press E to place it; Q refits it." if service.held_part != "" else
			"GPU in left hand. E places it at the green marker; RMB rotates, F flips, Q returns it to the holder." if inspection.held else
			"Aim at the GPU or a tool and press E." + ("" if "thermal-camera" in tools.locked else " The orange instrument is the thermal camera."))
		return
	hud.set_status("Setting the GPU down..." if inspection.moving and not inspection.held else
		"Lifting the GPU..." if inspection.moving else
		"Moving GPU between benches..." if testing_station.moving else
		"GPU on test board. Press the monitor power button to run the racing test, or remove the card to service it." if testing_station.installed else
		"Hold and sweep over dusty surfaces with the %s. Return it before servicing parts." % tools.NAMES[tools.equipped_tool] if tools.blower_equipped() else
		"Hold a screw to turn it. Release to pause. Return the %s before handling the cable." % tools.NAMES[tools.equipped_tool] if tools.driver_equipped() else
		"Drag to rotate the assembly. Click a clear table spot to place it, or use Refit." if service.held_part != "" else
		"Drag to rotate. Click the fan cable to unplug/reconnect. Escape sets the GPU down." if inspection.held else
		"Click the GPU to inspect. Open the toolbox to get the screwdriver.")

func begin_refit() -> void:
	if service.held_part != "": return
	for id in service.cooler_screws + service.fan_screws:
		if id in service.removed and service.decision("refit", id).allowed:
			service.begin_screw(id)
			return

func cancel_press() -> void:
	service.end_screw()
	cleaning.end()
	if paste != null: paste.end()
	if bearing != null: bearing.end()
	if glue != null: glue.end()
	if paint != null: paint.end()
	testing_station.end_wiggle()
	dragging_button = 0
	service_press = false

func _unhandled_input(event: InputEvent) -> void:
	# Quicksave and quickload work from anywhere: build view, focus, the computer.
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F5, KEY_F9] and saves_enabled():
		# Handled first: a load takes this scene out of the tree straight away.
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_F5: quicksave()
		else: load_game(SaveGame.slot_path(SaveGame.QUICKSAVE))
		return
	if register != null and register.visible:
		register.handle_key(event)
		get_viewport().set_input_as_handled()
		return
	if build_view != null and build_view.active:
		build_view.handle_input(event)
		get_viewport().set_input_as_handled()
		return
	if closeup != null and closeup.mode != "": return
	if computer.in_use:
		computer.handle_input(event)
		get_viewport().set_input_as_handled()
		return
	if not camera_rig.legacy_test_mode:
		first_person_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if not service.active_screw.is_empty(): cancel_press()
		elif service.held_part != "": refit_assembly()
		elif tools.equipped_tool != "": tools.return_tool()
		else: inspection.put_down()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed and ready_for_action():
				var factor := 0.90 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.90
				if service.held_part != "": service.zoom_held(factor)
				elif inspection.held: inspection.zoom(factor)
				else: camera_rig.zoom(factor)
			return
		if event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if not ready_for_action(): return
			dragging_button = event.button_index
			press_position = event.position
			dragged = false
			service_press = false
			var hit: Dictionary = picker.hit_at(event.position)
			if event.button_index == MOUSE_BUTTON_LEFT and tools.blower_equipped() and not testing_station.installed and hit.get("action", "") not in ["desk", "toolbox", "test_board", "monitor_power"] + tools.BLOWERS:
				service_press = true
				cleaning.begin()
			elif event.button_index == MOUSE_BUTTON_LEFT and hit.get("action", "") in ["screw", "screw_hole"]:
				# A denied screw action owns the press, so it cannot rotate/lift the GPU.
				service_press = true
				service.begin_screw(hit.target.get_meta("part_id"))
		elif event.button_index == dragging_button:
			if not dragged and not service_press and event.button_index == MOUSE_BUTTON_LEFT:
				activate(event.position)
			cancel_press()
	elif event is InputEventMouseMotion and dragging_button != 0 and ready_for_action() and not service_press:
		dragged = dragged or event.position.distance_to(press_position) > 6.0
		if not dragged: return
		if service.held_part != "": service.rotate_held(event.relative)
		elif inspection.held: inspection.rotate_item(event.relative)
		elif dragging_button == MOUSE_BUTTON_MIDDLE: camera_rig.pan(event.relative)
		else: camera_rig.orbit(event.relative)

func activate(screen_position: Vector2, pickup_with_tool: bool = false) -> void:
	if not ready_for_action(): return
	var hit: Dictionary = interaction_hit(screen_position)
	var target: Node = hit.get("target")
	if pickup_with_tool and hit.get("action") == "assembly" and target.get_meta("part_id") in service.removed:
		lift_assembly(target.get_meta("part_id"))
		return
	if pickup_with_tool and tools.equipped_tool != "" and not inspection.held and not testing_station.installed and target != null and (target == gpu or gpu.is_ancestor_of(target)):
		inspection.lift()
		return
	if open_service_view(hit): return
	if not camera_rig.legacy_test_mode and testing_station.installed and target != null and (target == gpu or gpu.is_ancestor_of(target)):
		toggle_test_gpu()
		return
	match hit.get("action", ""):
		"register", "cash", "card": register.open(hit.action != "register")
		"computer": use_computer()
		"delivery_box": jobs.unbox()
		"parcel": pick_up_parcel()
		"empty_box": pick_up_empty_box()
		"exit_door": end_day()
		"sealed_box": hud.set_status("The thermal camera is still sealed in its box. It stays packed for now.")
		"monitor_power": test_monitor.toggle_power()
		"test_board": toggle_test_gpu()
		"screwdriver", "air-blower", "dev-blower", "thermal-camera", "spudger", "ipa-wipe", "paste-syringe", "fan-oiler", "loupe", "heat-gun", "suction-pen", "spray-gun", "electric-screwdriver", "screw-plate": tools.grab(hit.action)
		# The spray gun on its stand is loaded by clicking it: the cup for colour, the knob for finish.
		"paint_colour": paint.cycle_colour()
		"paint_finish": paint.toggle_finish()
		"toolbox":
			open_tool_menu()
		"cable": service.toggle_cable()
		"assembly":
			var id: String = hit.target.get_meta("part_id")
			if not camera_rig.legacy_test_mode and not inspection.held and id not in service.removed and not service.decision("remove", id).allowed:
				inspection.lift()
			else: lift_assembly(id)
		"screw":
			if not camera_rig.legacy_test_mode and tools.equipped_tool == "" and not inspection.held: inspection.lift()
		"gpu":
			if testing_station.installed: toggle_test_gpu()
			elif not inspection.held: inspection.lift()
		"desk":
			if service.held_part != "": service.place_assembly(hit.point, placement_obstacles(service.held_part))
			elif inspection.held: inspection.place(hit.point, placement_obstacles("gpu"))
			elif tools.equipped_tool != "": tools.place(hit.point, placement_obstacles())

## Parts must be set down first; an equipped tool waits out of view.
func use_computer() -> void:
	if camera_rig.legacy_test_mode or computer.in_use or not ready_for_action(): return
	if inspection.held or service.held_part != "":
		hud.set_status("Set the part down before using the computer.")
		return
	cancel_press()
	thermal_viewer.aiming = false
	computer.use()

func carrying_parcel() -> bool:
	return delivery_box.location == "held"

## Lifts the parcel off the hatch counter into both hands. Hands must be empty.
func pick_up_parcel() -> bool:
	if delivery_box.location != "sill" or delivery_box.moving or not ready_for_action(): return false
	if inspection.held or service.held_part != "":
		hud.set_status("Set the part down before carrying the parcel.")
		return false
	if tools.equipped_tool != "":
		hud.set_status("Return the tool (Q) before carrying the parcel.")
		return false
	cancel_press()
	thermal_viewer.aiming = false
	delivery_box.carry(camera_rig.camera, PARCEL_POSE)
	refresh_ui()
	return true

## Where the parcel would sit with its centre at `point`: on the repair desk, clear of the
## card holder, tools, parts and other cartons.
func parcel_placement(point: Vector3) -> Dictionary:
	var table := $RepairDesk/Tabletop as MeshInstance3D
	var at := Transform3D(Basis.IDENTITY, Vector3(point.x, parcel_spot.y, point.z))
	var footprint: AABB = at * Contract.bounds_in(delivery_box)
	var allowed := Contract.fits_table(footprint, table)
	for obstacle in placement_obstacles("delivery_box"):
		if allowed and footprint.intersects(obstacle): allowed = false
	return {"allowed": allowed, "transform": at}

func set_down_parcel(point: Vector3) -> bool:
	if not carrying_parcel() or delivery_box.moving: return false
	var placement := parcel_placement(point)
	if not placement.allowed:
		hud.set_status("No room for the parcel there. Aim at a clear spot on the repair desk.")
		return false
	delivery_box.set_down(self, placement.transform, "desk").connect(func():
		inspection.play_set_down()
		refresh_ui())
	return true

## Q while carrying: a parcel goes back onto the counter where it was lifted (by the hatch or the
## trade slot), the empty box where it was lifted.
func return_parcel() -> void:
	if not carrying_parcel() or delivery_box.moving: return
	if delivery_box.parked:
		delivery_box.set_down(self, delivery_box.pickup_pose, "aside").connect(refresh_ui)
		return
	if delivery_window == null: return
	delivery_box.set_down(self, delivery_box.pickup_pose, "sill").connect(refresh_ui)

func set_down_parcel_at_aim(center: Vector2) -> void:
	if carrying_empty_box():
		set_down_empty_box(center)
		return
	var hit := interaction_hit(center)
	if hit.get("action", "") == "desk": set_down_parcel(hit.point)
	else: hud.set_status("Set the parcel down on the repair desk.")

## Build view moved the repair desk by `delta` (world space): the card, the thermal camera's
## stand and a box on the desk ride along, and the spots kept relative to the desk follow.
func carry_with_desk(delta: Transform3D) -> void:
	for node in [gpu, $ThermalCameraStand, $ThermalCameraBox]:
		node.global_transform = delta * node.global_transform
	if delivery_box.location == "desk":
		delivery_box.global_transform = delta * delivery_box.global_transform
		delivery_box.rest = delivery_box.transform
	var holder: Transform3D = (gpu.get_parent() as Node3D).global_transform
	inspection.home = holder.affine_inverse() * delta * holder * inspection.home
	testing_station.home = delta * testing_station.home
	parcel_spot = delta * parcel_spot
	camera_rig.spawn_position = delta * camera_rig.spawn_position

func carrying_empty_box() -> bool:
	return carrying_parcel() and delivery_box.parked

## Once the card is out, the empty box can be lifted off the desk and put to one side.
func pick_up_empty_box() -> bool:
	if not delivery_box.parked or delivery_box.location not in ["desk", "aside"] or delivery_box.moving or not ready_for_action(): return false
	if inspection.held or service.held_part != "":
		hud.set_status("Set the part down before moving the box.")
		return false
	if tools.equipped_tool != "":
		hud.set_status("Return the tool (Q) before moving the box.")
		return false
	cancel_press()
	thermal_viewer.aiming = false
	delivery_box.carry(camera_rig.camera, PARCEL_POSE)
	refresh_ui()
	return true

## Where the carried empty box would land for the aim at `center`: a clear spot on the repair
## desk, or on the floor clear of walls and furniture. Empty when aiming at neither.
func aside_placement(center: Vector2) -> Dictionary:
	var hit := interaction_hit(center)
	if hit.get("action", "") == "desk": return parcel_placement(hit.point)
	var camera: Camera3D = camera_rig.camera
	var origin := camera.project_ray_origin(center)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(center) * camera_rig.REACH, 1)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.9 or absf(floor_hit.position.y - StarterShop.FLOOR_Y) > 0.3: return {}
	var at := Transform3D(Basis.IDENTITY, floor_hit.position + Vector3(0, 0.005, 0))
	# Lifted just clear of the floor, so only walls and furniture count.
	var footprint: AABB = at * Contract.bounds_in(delivery_box)
	var shape := BoxShape3D.new()
	shape.size = footprint.size - Vector3(0, 0.06, 0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, footprint.get_center() + Vector3(0, 0.03, 0))
	return {"allowed": get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty(), "transform": at}

func set_down_empty_box(center: Vector2) -> bool:
	if not carrying_empty_box() or delivery_box.moving: return false
	var placement := aside_placement(center)
	if placement.is_empty() or not placement.allowed:
		hud.set_status("No room for the box there. Aim at a clear patch of floor or desk.")
		return false
	delivery_box.set_down(self, placement.transform, "aside").connect(func():
		inspection.play_set_down()
		refresh_ui())
	return true

## The front door: close up and skip to the next morning. Parts must be set down first.
func end_day() -> void:
	if day_cycle == null or day_cycle.busy or not ready_for_action(): return
	if inspection.held or service.held_part != "":
		hud.set_status("Set the part down before leaving for the night.")
		return
	cancel_press()
	thermal_viewer.aiming = false
	await day_cycle.end_day()
	refresh_ui()
	# Each morning is a restore point (Escape > Saves > Load autosave).
	var autosaved := saves_enabled() and SaveGame.save_slot(self, SaveGame.AUTOSAVE, "Start of day %d" % jobs.day()) == ""
	if autosaved: hud.refresh_saves()
	hud.set_status("Day %d, 09:00. The shop is open.%s" % [jobs.day(), " Autosaved." if autosaved else ""])

func pick_gpu(screen_position: Vector2) -> void:
	var hit: Dictionary = picker.hit_at(screen_position)
	if hit.get("action", "") in ["gpu", "screw", "cable"]: inspection.lift()

func park_delivery_box() -> void:
	var table := $RepairDesk/Tabletop as MeshInstance3D
	var mat := $RepairDesk/Mat as MeshInstance3D
	var mat_bounds := mat.global_transform * mat.get_aabb()
	var box_bounds := Contract.bounds_in(delivery_box)
	var obstacles := placement_obstacles("delivery_box")
	for x in [mat_bounds.end.x - box_bounds.position.x + 0.18, mat_bounds.position.x - box_bounds.end.x - 0.18]:
		for z_offset in [0.0, -1.4, -2.8, -4.2, -5.6, -7.0, -8.4, 1.0]:
			var destination := Vector3(x, parcel_spot.y, parcel_spot.z + z_offset)
			var footprint := Transform3D(delivery_box.global_basis, destination) * box_bounds
			if not Contract.fits_table(footprint, table): continue
			var clear := true
			for obstacle in obstacles:
				if footprint.intersects(obstacle):
					clear = false
					break
			if clear:
				await delivery_box.park_at(destination)
				return
	# An occupied desk still retains the packaging until the card is returned.
	await delivery_box.park_at(delivery_box.global_position)

func placement_obstacles(exclude_id: String = "") -> Array:
	var boxes: Array = [] if exclude_id == "gpu" else [gpu.global_transform * Contract.bounds_in(gpu)]
	for node in $RepairDesk.get_children():
		if node is MeshInstance3D and node.is_visible_in_tree() and node.get_meta("action", "") != "desk" and node.name != "Floor":
			boxes.append(node.global_transform * node.get_aabb())
	boxes.append($RepairDesk/Toolbox.global_transform * Contract.bounds_in($RepairDesk/Toolbox))
	for id in service.removed:
		if id == exclude_id: continue
		var node: Node3D = asset_contract.objects[id]
		if not node.visible: continue
		boxes.append(node.global_transform * Contract.bounds_in(node))
	for id in tools.ROLL_NODES:
		if tools.tool_location(id) == "desk":
			boxes.append(tools.tool_node(id).global_transform * Contract.bounds_in(tools.tool_node(id)))
	for carton in [delivery_box, $ThermalCameraBox]:
		if carton == delivery_box and exclude_id == "delivery_box": continue
		if carton.visible: boxes.append(carton.global_transform * Contract.bounds_in(carton))
	if tools.thermal_location != "held" and tools.thermal_camera.is_visible_in_tree():
		boxes.append(tools.thermal_camera.global_transform * Contract.bounds_in(tools.thermal_camera))
	# The glue tools' cradles (and a tool resting in or beside one) keep their spots.
	for id in tools.STAND_SCENES:
		if tools.stands[id].is_visible_in_tree(): boxes.append(tools.stands[id].global_transform * Contract.bounds_in(tools.stands[id]))
		if tools.tool_location(id) == "desk": boxes.append(tools.tool_node(id).global_transform * Contract.bounds_in(tools.tool_node(id)))
	return boxes

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		thermal_viewer.aiming = false
	# Release is global: holds end even over UI or off the canvas.
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		service.end_screw()
		cleaning.end()
		if paste != null: paste.end()
		if bearing != null: bearing.end()
		if glue != null: glue.end()
		testing_station.end_wiggle()
		if get_viewport().gui_get_hovered_control() != null: cancel_press()
	if event is InputEventScreenTouch and (event.canceled or (event.pressed and event.index > 0)):
		cancel_press()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_instance_valid(service): cancel_press()

func _process(delta: float) -> void:
	if register != null and register.visible:
		camera_rig.walking_enabled = false
		return
	if build_view != null and build_view.active:
		camera_rig.walking_enabled = false
		if placement_marker != null: placement_marker.hide()
		return
	update_placement_marker()
	status_elapsed += delta
	if hud.repair_panel.visible and status_elapsed >= 0.25:
		status_elapsed = 0.0
		hud.refresh_repair_status(RepairStatus.rows(self))
	if not camera_rig.legacy_test_mode:
		camera_rig.walking_enabled = ready_for_action() and service.active_screw == "" and (closeup == null or closeup.mode == "") and not computer.in_use and not testing_station.wiggling
	if cleaning.blowing and (not tools.blower_equipped() or not ready_for_action()):
		cleaning.end()
	if tools.blower_equipped() and (closeup == null or closeup.mode == ""):
		var pointer: Vector2 = get_viewport().get_mouse_position() if camera_rig.legacy_test_mode else get_viewport().get_visible_rect().size * 0.5
		var surface: Dictionary = {} if (camera_rig.legacy_test_mode and get_viewport().gui_get_hovered_control() != null) else picker.surface_hit_at(pointer, true)
		if not camera_rig.legacy_test_mode and surface.has("point") and camera_rig.camera.global_position.distance_to(surface.point) > camera_rig.REACH: surface = {}
		tools.aim_blower(pointer, surface)
		if cleaning.blowing and not testing_station.installed and ready_for_action() and not surface.is_empty():
			cleaning.blow_at(pointer, delta, surface)
		hud.refresh_cleaning(cleaning)
	for jaw in jaws:
		var home_z: float = jaw.get_meta("home_z")
		var target_z: float = home_z + float(jaw.get_meta("opening_direction")) * (0.26 if inspection.held or inspection.moving else 0.0)
		jaw.position.z = lerpf(jaw.position.z, target_z, 1.0 - exp(-13.0 * delta))
	hover_elapsed += delta
	if picker != null and dragging_button == 0 and ready_for_action() and hover_elapsed > 0.08 and not computer.in_use:
		hover_elapsed = 0.0
		if not camera_rig.legacy_test_mode:
			var aimed := interaction_hit(get_viewport().get_visible_rect().size * 0.5)
			hud.update_reticle(aimed, tools, inspection, service, camera_rig.captured, seated_card(aimed), "empty" if carrying_empty_box() else delivery_box.location)
			if camera_rig.captured: paint.hover(aimed.get("target"))
			return
		var over_ui: bool = get_viewport().gui_get_hovered_control() != null
		var hit: Dictionary = {} if over_ui else picker.hit_at(get_viewport().get_mouse_position())
		var action: String = hit.get("action", "")
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if action in ["gpu", "cable", "screw", "screw_hole", "assembly", "toolbox", "test_board", "monitor_power"] or action in tools.TOOLS else Input.CURSOR_ARROW)

func update_placement_marker() -> void:
	if placement_marker == null: return
	placement_marker.hide()
	if carrying_parcel():
		if not camera_rig.captured or delivery_box.moving: return
		var center := get_viewport().get_visible_rect().size * 0.5
		if carrying_empty_box():
			var spot := aside_placement(center)
			if spot.is_empty(): return
			placement_marker.global_position = spot.transform.origin + Vector3(0, 0.035, 0)
			placement_material.albedo_color = Color("#71e6b0") if spot.allowed else Color("#e57c63")
			placement_marker.show()
			return
		var aim := interaction_hit(center)
		if aim.get("action") != "desk": return
		placement_marker.global_position = aim.point + Vector3(0, 0.035, 0)
		placement_material.albedo_color = Color("#71e6b0") if parcel_placement(aim.point).allowed else Color("#e57c63")
		placement_marker.show()
		return
	if not ready_for_action() or (not inspection.held and service.held_part == ""): return
	if closeup.mode != "" or (not camera_rig.legacy_test_mode and not camera_rig.captured): return
	var point: Vector2 = get_viewport().get_mouse_position() if camera_rig.legacy_test_mode else get_viewport().get_visible_rect().size * 0.5
	var hit := interaction_hit(point)
	if hit.get("action") != "desk": return
	var placement: Dictionary = inspection.placement_for(hit.point, placement_obstacles("gpu")) if inspection.held else service.placement_for(hit.point, placement_obstacles(service.held_part))
	if placement.is_empty(): return
	placement_marker.global_position = hit.point + Vector3(0, 0.035, 0)
	placement_material.albedo_color = Color("#71e6b0") if placement.allowed else Color("#e57c63")
	placement_marker.show()

func first_person_input(event: InputEvent) -> void:
	var center := get_viewport().get_visible_rect().size * 0.5
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_ESCAPE, KEY_TAB]:
			if tool_menu_open:
				close_tool_menu()
				return
			cancel_press()
			thermal_viewer.aiming = false
			camera_rig.set_captured(not camera_rig.captured)
			hud.set_menu_open(not camera_rig.captured)
			return
		if not camera_rig.captured: return
		# The neighbourhood map overlays the view; walking and carrying carry on beneath it.
		if event.physical_keycode == KEY_N:
			hud.toggle_map()
			return
		# Both hands are on the parcel: it can only be set down or put back.
		if carrying_parcel():
			match event.physical_keycode:
				KEY_E: set_down_parcel_at_aim(center)
				KEY_Q: return_parcel()
				KEY_M: hud.mute_requested.emit()
			return
		match event.physical_keycode:
			KEY_B:
				if build_view != null:
					cancel_press()
					thermal_viewer.aiming = false
					hud.show_map(false)
					build_view.open()
			KEY_E:
				if (inspection.held or service.held_part != "") and interaction_hit(center).get("action") == "desk": activate(center, true)
				elif (inspection.held or service.held_part != "") and tools.equipped_tool != "" and ready_for_action(): closeup.show_view("service", focused_held_part())
				else: activate(center, true)
			KEY_R:
				if (inspection.held or service.held_part != "") and ready_for_action(): closeup.show_view("service", focused_held_part())
			KEY_M: hud.mute_requested.emit()
			KEY_T: open_tool_menu(true)
			KEY_Q:
				cancel_press()
				if tools.equipped_tool != "": tools.return_tool()
				elif service.held_part != "": refit_assembly()
				else: inspection.put_down()
			KEY_F:
				if service.held_part != "": service.rotate_held(Vector2(0, PI / 0.009))
				else: inspection.flip()
	if not camera_rig.captured: return
	if event is InputEventMouseMotion:
		if service.busy or inspection.moving or tools.busy: return
		if testing_station.wiggling:
			# Holding the seated card: sideways mouse travel rocks it instead of looking.
			testing_station.rock(event.relative.x)
			return
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and ready_for_action():
			if service.held_part != "": service.rotate_held(event.relative)
			elif inspection.held: inspection.rotate_item(event.relative)
			else: camera_rig.look(event.relative)
		else: camera_rig.look(event.relative)
	elif event is InputEventMouseButton:
		if carrying_parcel():
			if event.pressed and event.button_index == MOUSE_BUTTON_LEFT: set_down_parcel_at_aim(center)
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and tools.equipped_tool == "thermal-camera":
			thermal_viewer.aiming = event.pressed
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed: cancel_press()
			elif ready_for_action():
				var hit := interaction_hit(center)
				if hit.get("action", "") in ["cash", "card", "register"]: activate(center)
				elif tools.blower_equipped() and hit.get("action", "") == "toolbox": open_tool_menu()
				elif seated_card(hit): testing_station.begin_wiggle()
				elif tools.blower_equipped() and (inspection.held or service.held_part != ""): closeup.show_view("service", focused_held_part())
				elif open_service_view(hit): pass
				elif tools.blower_equipped() and not testing_station.installed: cleaning.begin()
				elif hit.get("action", "") in ["screw", "screw_hole"]: service.begin_screw(hit.target.get_meta("part_id"))
				else: activate(center)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.9
			if service.held_part != "": service.zoom_held(factor)
			elif inspection.held: inspection.zoom(factor)

## Clicking the roll needs reach; T opens the bag from anywhere, even holding a part or in a close-up.
func open_tool_menu(anywhere: bool = false) -> void:
	if tool_menu_open or not ready_for_action() or (not anywhere and not near_node($RepairDesk/Toolbox)): return
	cancel_press()
	thermal_viewer.aiming = false
	focus_return = closeup.subject if closeup.mode == "service" else null
	if focus_return != null: closeup.close()
	tool_menu_open = true
	closeup.show_view("bag")
	if not tools.open: tools.toggle_box()

func close_tool_menu() -> void:
	if tool_selection_busy or tools.busy: return
	tool_selection_busy = true
	hud.refresh_tool_menu(tools, service, true)
	if tools.open: await tools.toggle_box()
	tool_menu_open = false
	tool_selection_busy = false
	# Re-enable Close while the overlay is still visible; the service view reuses it.
	hud.refresh_tool_menu(tools, service, false)
	closeup.close()
	# Back to the part being worked on, framed for whichever tool is now in hand.
	var part := focus_return
	focus_return = null
	if part != null and is_instance_valid(part) and not testing_station.installed:
		closeup.show_view("service", part)

## The aimed surface belongs to the card seated on the test board.
func seated_card(hit: Dictionary) -> bool:
	var target: Node = hit.get("target")
	return testing_station.installed and not testing_station.moving and target != null and (target == gpu or gpu.is_ancestor_of(target))

func focused_held_part() -> Node3D:
	return asset_contract.objects[service.held_part] if service.held_part != "" else gpu

func service_subject(target: Node) -> Node3D:
	if target == gpu or gpu.is_ancestor_of(target): return gpu
	# Detached parts are discovered from the service metadata, not a fan/cooler list.
	for definition in asset_contract.service_parts:
		if definition.kind != "assembly" or definition.id not in service.removed: continue
		var part: Node3D = asset_contract.objects[definition.id]
		if target == part or part.is_ancestor_of(target): return part
	return null

func open_service_view(hit: Dictionary) -> bool:
	if camera_rig.legacy_test_mode or not tools.focus_tool() or testing_station.installed or not ready_for_action(): return false
	if hit.get("action", "") not in ["gpu", "assembly", "screw", "screw_hole"]: return false
	var target: Node = hit.get("target")
	if target == null: return false
	var part := service_subject(target)
	if part == null: return false
	closeup.show_view("service", part)
	if hit.get("action") == "screw_hole" and tools.driver_equipped():
		service.begin_screw(target.get_meta("part_id"))
		service.end_screw()
		closeup.sync_proxies()
	return true

func select_tool(id: String) -> void:
	if not tool_menu_open or tool_selection_busy or not ready_for_action(): return
	if id != "" and id not in tools.TOOLS: return
	if id in tools.locked:
		hud.set_status("Buy this tool from the PC shop first.")
		return
	tool_selection_busy = true
	hud.refresh_tool_menu(tools, service, true)
	if tools.equipped_tool != id:
		if tools.equipped_tool != "": await tools.return_tool()
		if tools.equipped_tool == "" and id != "": await tools.equip(id)
	tool_selection_busy = false
	close_tool_menu()
	refresh_ui()
