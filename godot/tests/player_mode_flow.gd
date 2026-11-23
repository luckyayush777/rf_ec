extends SceneTree
## Player mode (game_mode.gd), what the playtest build ships: a real wallet, and none of the debug
## menu sections, dev blower, kit-out, scenarios or FPS readout, but the project's tuning from
## them (repair speeds, light, turf). In a debug build the Saves section keeps a switch back to
## developer mode. Scripted runs ignore the remembered mode. `-- --capture` writes the player's
## starting view (wallet, no FPS readout).
const GameMode = preload("res://scripts/game_mode.gd")
const RepairJobs = preload("res://scripts/repair_jobs.gd")
const NeighbourhoodMap = preload("res://scripts/neighbourhood_map.gd")
const DEBUG_SECTIONS := ["diagnostics", "assembly", "faults", "speeds", "lighting", "map"]
var failures: Array[String] = []
func expect(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)
func _initialize() -> void: call_deferred("run")
func capture(name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/" + name + ".png")
func run() -> void:
	expect(not GameMode.resolve(), "A scripted run followed the remembered mode instead of keeping the developer tools")
	GameMode.player_mode = true
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.progression_enabled = true
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	var hud: CanvasLayer = bench.hud
	var shop: Node = bench.shop
	for id in DEBUG_SECTIONS:
		expect(not hud.menu_sections[id].get_parent().visible, "Debug menu section %s is shown to players" % id)
	expect(hud.menu_sections.sound.get_parent().visible, "The Sound section is hidden from players")
	expect(not hud.get_node("FpsCounter").visible, "The FPS readout is shown to players")
	var saves: Control = hud.menu_sections.saves
	var scenario_titles := saves.find_children("*", "Label", true, false).filter(func(label: Label): return label.text.begins_with("SCENARIOS"))
	expect(scenario_titles.is_empty(), "Scenarios are offered to players")
	var switch: Button = saves.find_child("PlayerModeSwitch", true, false)
	expect((switch != null) == OS.is_debug_build(), "The mode switch is not limited to debug builds")
	if switch != null: expect(switch.text.begins_with("Back to developer mode"), "The switch does not lead back to developer mode")
	# A real wallet that cannot be switched to unlimited, even by a developer's save.
	expect(shop != null and not shop.unlimited_funds and bench.jobs.balance == RepairJobs.STARTING_BALANCE, "Player mode did not start with the real wallet")
	shop.set_unlimited(true)
	expect(not shop.unlimited_funds, "Players could switch on unlimited funds")
	shop.load_state({"unlimited_funds": true, "owned": ["air-blower", "dev-blower"]})
	expect(not shop.unlimited_funds and not shop.owns("dev-blower"), "A developer save gave players unlimited funds or the dev blower")
	expect(not shop.debug_kit_out() and shop.owned.keys() == ["air-blower"], "Players could kit out the shop")
	expect(not bench.tools.dev_blower.visible, "The dev blower is on the desk for players")
	bench.computer.show_tab("shop")
	await process_frame
	var funds: Control = bench.computer.viewport.find_child("UnlimitedFunds", true, false)
	expect(funds != null and not funds.visible, "The shop shows players the unlimited funds switch")
	# The project's tuning (tuning/) ships: players get it, but cannot change or save over it.
	hud.repair_speed_settings_path = "res://build/player-tuning-speeds.cfg"
	hud.light_settings_path = "res://build/player-tuning-light.cfg"
	hud.map_settings_path = "res://build/player-tuning-map.cfg"
	var speeds := ConfigFile.new()
	speeds.set_value("speeds", "scrape", 6.0)
	speeds.set_value("speeds", "wipe", 3.5)
	speeds.save(hud.repair_speed_settings_path)
	var light := ConfigFile.new()
	light.set_value("lighting", "scene", 0.5)
	light.save(hud.light_settings_path)
	var map := ConfigFile.new()
	map.set_value("turf", "ours", 0.3)
	map.save(hud.map_settings_path)
	hud.load_repair_speeds()
	hud.load_light_level()
	hud.load_turf_opacity()
	expect(bench.paste.debug_scrape_speed == 6.0 and bench.paste.debug_wipe_speed == 3.5 and bench.bearing.debug_wipe_speed == 3.5,
		"Player mode ignored the project's repair speeds")
	expect(is_equal_approx(bench.day_cycle.light_scale, 0.5), "Player mode ignored the project's light level")
	expect(is_equal_approx(NeighbourhoodMap.our_alpha, 0.3), "Player mode ignored the project's turf opacity")
	hud.repair_speed_sliders.scrape.value = 2.0
	hud.save_repair_speeds()
	hud.light_slider.value = 1.2
	var saved_speeds := ConfigFile.new()
	saved_speeds.load(hud.repair_speed_settings_path)
	var saved_light := ConfigFile.new()
	saved_light.load(hud.light_settings_path)
	expect(bench.paste.debug_scrape_speed == 6.0 and is_equal_approx(bench.day_cycle.light_scale, 0.5) and
		saved_speeds.get_value("speeds", "scrape") == 6.0 and saved_light.get_value("lighting", "scene") == 0.5,
		"Players changed or saved over the project's tuning")
	for path in [hud.repair_speed_settings_path, hud.light_settings_path, hud.map_settings_path]: DirAccess.remove_absolute(path)
	bench.day_cycle.set_light_scale(bench.day_cycle.DEFAULT_LIGHT)
	NeighbourhoodMap.our_alpha = NeighbourhoodMap.OUR_TURF.a
	await capture("player-mode-start")
	bench.queue_free()
	await process_frame
	print("PASS: player mode's wallet, menu, shop page, dev blower, kit-out and shipped tuning" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
