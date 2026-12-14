extends SceneTree
## Saved games and scenarios (save_game.gd): a played shop with a half-serviced card saved,
## written as text, read back and applied to a fresh shop matches what was saved, and the
## card can still be finished and paid; empty, partial and unknown data load as a new game's
## values; newer and object-bearing files are refused; every scenario loads as described; and
## in product play F5 writes the quicksave and F9 reloads the scene into it.
const SaveGame = preload("res://scripts/save_game.gd")
const Jobs = preload("res://scripts/repair_jobs.gd")
const TEST_DIR := "user://test_saves/"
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
func make_bench() -> Node3D:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.progression_enabled = true
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	bench.hud.audio_save_timer.stop()
	return bench
func free_bench(bench: Node3D) -> void:
	bench.queue_free()
	for frame in range(10): await process_frame
func stand(bench: Node3D, at: Vector3, target: Vector3) -> void:
	bench.camera_rig.body.global_position = at
	bench.camera_rig.update_camera()
	bench.camera_rig.camera.look_at(target)
	bench.camera_rig.look_pitch = bench.camera_rig.camera.rotation.x
	bench.camera_rig.look_yaw = bench.camera_rig.camera.rotation.y
	bench.camera_rig.update_camera()
	await process_frame
## In reach of the card, looking at it.
func stand_at_card(bench: Node3D) -> void:
	var card: Vector3 = bench.gpu.global_position
	await stand(bench, Vector3(card.x, -4.35, card.z + 6.0), card)
func fetch_parcel(bench: Node3D) -> void:
	bench.delivery_window.arrival_delay = 0.1
	for frame in range(1200):
		if bench.delivery_box.location == "sill": break
		await process_frame
	expect(bench.delivery_box.location == "sill", "The parcel never reached the hatch")
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
func settle(bench: Node3D) -> void:
	for step in range(80):
		await create_timer(0.05).timeout
		if bench.settled(): return
## Encoded to text and parsed back, as a file on disk would be.
func through_text(config: ConfigFile) -> ConfigFile:
	var back := ConfigFile.new()
	expect(back.parse(config.encode_to_text()) == OK, "A saved game did not parse back from its text")
	return back
func near(a: Transform3D, b: Transform3D) -> bool:
	return a.origin.distance_to(b.origin) < 0.001 and a.basis.x.distance_to(b.basis.x) < 0.001 and a.basis.y.distance_to(b.basis.y) < 0.001 and a.basis.z.distance_to(b.basis.z) < 0.001
func key(bench: Node3D, code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	bench._unhandled_input(event)

func run() -> void:
	SaveGame.save_dir = TEST_DIR
	await round_trip()
	await partial_and_unknown()
	await refused_files()
	await scenarios()
	await product_play()
	for file in DirAccess.get_files_at(TEST_DIR): DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	if failures.is_empty(): print("PASS: save flow (round trip, partial data, refused files, scenarios, F5/F9 reload)")
	else: print("FAIL: %d save flow check(s)" % failures.size())
	quit(1 if not failures.is_empty() else 0)

## A played shop, mid-repair, saved and applied to a fresh one.
func round_trip() -> void:
	var a := await make_bench()
	var jobs: Node = a.jobs
	var shop: Node = a.shop
	jobs.reseed(4242)
	expect(shop.expand_bag(), "Could not expand the starter bag")
	for id in ["wide-scraper", "veil-drop", "screwdriver", "spudger", "ipa-wipe", "paste-syringe", "fan-oiler", "test-station", "thermal-camera", "lighting", "map-display"]:
		expect(shop.purchase(id), "Could not buy " + id)
	expect(shop.build_expansion(shop.KIT_SQUARES[0]), "Could not build an expansion square")
	await stand(a, Vector3(21, -4.35, 6), Vector3(18, 0, -5))
	# The desk moved and turned, so loading has to carry the card's holder with it.
	var desk_at: Vector2 = shop.room_rect(shop.equipment["repair-desk"]).get_center()
	var moved := false
	for offset in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(-3, -3), Vector2(3, -3), Vector2(-6, 0)]:
		for turns in [0, 2]:
			if not moved: moved = shop.place_at("repair-desk", desk_at + offset, turns)
	expect(moved, "Could not move the repair desk")
	expect(shop.place_near("test-station", shop.equipment["repair-desk"].global_position), "Could not place the test station")
	jobs.neighbourhood.record("lakeside-1", 5, {"day": 1, "name": "Ann", "faults": ["dust"], "fixed": true, "stars": 5})
	jobs.techs.points = 3
	jobs.set_labor_rate(35)
	jobs.balance = 777
	shop.set_unlimited(false)
	var offer: Dictionary = jobs.make_job(["dust", "paste", "bearing"], "customer")
	jobs.offers.append(offer)
	expect(jobs.accept(offer.id), "The three-fault customer card was refused: %s" % [jobs.missing_equipment(offer)])
	await fetch_parcel(a)
	await jobs.unbox()
	await settle(a)
	expect(a.gpu.visible and jobs.active().get("state") == "bench", "The card was not unboxed")
	# The dust lies on two of the card's three parts, picked for this card.
	var dirty_parts := func(bench: Node3D) -> Array:
		var owners: Array = []
		for part in bench.cleaning.PARTS:
			if bench.cleaning.surfaces.any(func(entry: Dictionary): return entry.owner == part and entry.remaining > 0.0): owners.append(part)
		return owners
	var dusty: Array = jobs.active().get("dusty", [])
	expect(dusty.size() == 2 and dirty_parts.call(a) == dusty and a.cleaning.completed_parts.keys().size() == 1,
		"The dust fault did not coat two of the three parts: picked %s, dusty %s" % [dusty, dirty_parts.call(a)])
	# Halfway through: the board dusted, the card apart, a scraped cell and a wiped gunk row.
	a.cleaning.clean_part("board")
	a.cleaning.finish_if_ready(false)
	await stand_at_card(a)
	a.debug_disassemble_gpu()
	await settle(a)
	expect(a.service.removed.size() == 10 and not a.service.cable_connected, "The card did not come apart: %s" % [a.service.removed])
	var die: Dictionary = a.paste.faces.die
	var glaze: PackedFloat32Array = die.glaze
	glaze[300] = 0.777
	die.glaze = glaze
	a.paste.refresh("die")
	var gunk: PackedFloat32Array = a.bearing.gunk
	gunk[2] = 0.05
	a.bearing.gunk = gunk
	await stand(a, Vector3(22, -4.35, 3), Vector3(18, 0, -5))
	var saved := through_text(SaveGame.capture(a, "Round trip"))
	var expected := {"balance": jobs.balance, "minutes": jobs.shop_minutes, "rate": jobs.labor_rate, "offers": jobs.offers.map(func(job): return [job.id, job.faults]),
		"queue": jobs.active().id, "faults": jobs.active().faults, "person": jobs.active().person, "problems": jobs.problems(), "owned": shop.owned.keys(),
		"squares": shop.expansion_squares.duplicate(), "desk": shop.equipment["repair-desk"].global_transform,
		"station": shop.equipment["test-station"].global_transform, "home": a.inspection.home, "gpu": a.gpu.global_transform,
		"removed": a.service.removed.duplicate(), "parts": {}, "glaze": glaze, "gunk": gunk, "quality": a.paste.quality,
		"dust_done": a.cleaning.completed_parts.keys(), "player": a.camera_rig.body.global_position, "neighbourhood": jobs.neighbourhood.save_state(),
		"parcel_spot": a.parcel_spot}
	for id in a.service.removed: expected.parts[id] = a.asset_contract.objects[id].global_transform
	var next_faults: Array = [jobs.make_job().faults, jobs.make_job().faults]
	await free_bench(a)

	var b := await make_bench()
	SaveGame.apply(b, saved)
	await create_timer(0.6).timeout
	jobs = b.jobs
	shop = b.shop
	expect(shop.bag_slots == 10 and b.tools.toolbox.capacity == 10, "Purchased pockets did not persist")
	# The shop clock keeps running between loading and checking.
	expect(jobs.balance == expected.balance and absf(jobs.shop_minutes - expected.minutes) < 2.0 and jobs.labor_rate == expected.rate,
		"Money, clock or labour rate changed: %d %f %d" % [jobs.balance, jobs.shop_minutes, jobs.labor_rate])
	expect(jobs.offers.map(func(job): return [job.id, job.faults]) == expected.offers, "The board changed: %s" % [jobs.offers.map(func(job): return job.id)])
	expect(jobs.active().get("id") == expected.queue and jobs.active().faults == expected.faults and jobs.active().person == expected.person, "The bench card changed")
	expect(jobs.problems() == expected.problems, "The card's problems changed: %s, not %s" % [jobs.problems(), expected.problems])
	expect([jobs.make_job().faults, jobs.make_job().faults] == next_faults, "The job RNG did not carry on where it was saved")
	expect(jobs.neighbourhood.save_state() == expected.neighbourhood and jobs.techs.points == 3, "Households or tech reputation changed")
	expect(shop.owned.keys() == expected.owned and not shop.unlimited_funds and shop.expansion_squares == expected.squares, "Ownership, wallet setting or floor changed")
	expect(near(shop.equipment["repair-desk"].global_transform, expected.desk) and near(shop.equipment["test-station"].global_transform, expected.station),
		"The repair desk or test station moved")
	expect(b.testing_station.available and shop.placed.get("test-station", false), "The placed test station was not usable")
	expect(near(b.inspection.home, expected.home) and near(b.gpu.global_transform, expected.gpu) and b.gpu.visible, "The card was not in its holder on the moved desk")
	expect(b.parcel_spot.distance_to(expected.parcel_spot) < 0.001, "The parcel spot did not follow the desk")
	expect(b.service.removed.size() == expected.removed.size() and b.service.removed.all(func(id): return id in expected.removed) and not b.service.cable_connected,
		"Parts off the card changed: %s" % [b.service.removed])
	for id in expected.parts:
		expect(near(b.asset_contract.objects[id].global_transform, expected.parts[id]), "%s did not load where it lay" % id)
	expect(b.paste.faces.die.glaze == expected.glaze and is_equal_approx(b.paste.quality, expected.quality) and not b.paste.seated, "The paste cells changed")
	expect(b.bearing.gunk == expected.gunk and b.bearing.dry, "The bearing changed")
	expect(b.cleaning.completed_parts.keys() == expected.dust_done and not b.cleaning.celebrated, "Dust progress changed: %s" % [b.cleaning.completed_parts.keys()])
	expect(jobs.active().get("dusty", []) == dusty and dirty_parts.call(b) == dusty.filter(func(part): return part not in expected.dust_done),
		"The loaded card dusted other parts: picked %s, dusty %s" % [jobs.active().get("dusty", []), dirty_parts.call(b)])
	expect(b.camera_rig.body.global_position.distance_to(expected.player) < 0.001, "The player was not where they saved")
	expect(b.delivery_box.visible and b.delivery_box.parked and b.delivery_box.location == "desk", "The opened box was not parked on the desk")
	await stand_at_card(b)
	await capture("save-loaded-disassembled")
	# The loaded card is a working repair: put right, it goes back and is paid.
	await b.debug_fix_and_return()
	b.delivery_window.arrival_delay = 0.1
	await preload("res://tests/pay_customer.gd").settle(jobs, {})
	expect(jobs.last_result.get("paid", false) and jobs.queue.is_empty(), "The loaded card could not be finished and paid: %s" % [jobs.last_result.get("left")])
	await free_bench(b)

## Missing sections keep a new game; unknown items, homes, faults and brands are dropped.
func partial_and_unknown() -> void:
	var fresh := await make_bench()
	SaveGame.apply(fresh, ConfigFile.new())
	expect(fresh.jobs.balance == Jobs.STARTING_BALANCE and fresh.jobs.queue.is_empty() and fresh.jobs.offers.size() == fresh.jobs.offer_count(),
		"An empty save did not load as a new game")
	expect(fresh.shop.owned.keys() == ["air-blower"] and fresh.shop.unlimited_funds and not fresh.gpu.visible, "An empty save changed the starter shop")
	await free_bench(fresh)
	var odd := ConfigFile.new()
	odd.set_value("shop", "owned", ["laser-cannon", "screwdriver"])
	odd.set_value("shop", "expansions", [Rect2(500, 500, 3, 3)])
	odd.set_value("neighbourhood", "homes", {"nowhere-9": {"stars": 5}, "lakeside-2": {"stars": 4}})
	odd.set_value("jobs", "queue", [{"id": 9, "faults": ["warp", "dust"], "source": "tech", "state": "boxed", "brand": "Nope",
		"bom": {"unobtainium": 3, "ipa-pad": 2}, "glued": ["no-such-screw"]}])
	var bench := await make_bench()
	SaveGame.apply(bench, through_text(odd))
	var job: Dictionary = bench.jobs.active()
	expect(bench.shop.owns("screwdriver") and not bench.shop.owned.has("laser-cannon") and bench.shop.expansions == 0, "Unknown items or bad squares were kept")
	expect(bench.jobs.neighbourhood.home("lakeside-2").state == "green", "A household given only stars did not take their colour")
	expect(job.get("faults") == ["dust"] and job.brand in bench.gpu_style.BRANDS and job.glued.is_empty() and job.bom.quantity("ipa-pad") == 2.0
		and job.has("accepted_at") and job.has("complaint"), "A saved job was not made whole: %s" % [job])
	expect(bench.delivery_box.visible and bench.delivery_box.location == "desk" and not bench.delivery_box.parked, "A boxed card did not wait in its box on the desk")
	await bench.jobs.unbox()
	await settle(bench)
	expect(bench.gpu.visible and bench.jobs.problems() == ["dust"], "The loaded boxed card did not unbox with its fault")
	# Recreate the old schema from a real save, keeping all other service state intact.
	var legacy := SaveGame.capture(bench)
	var queue: Array = legacy.get_value("jobs", "queue")
	queue[0].erase("dusty")
	legacy.set_value("jobs", "queue", queue)
	legacy.set_value("bench", "dust", {"done": ["board", "fan-assembly"]})
	await free_bench(bench)
	var loaded := await make_bench()
	SaveGame.apply(loaded, through_text(legacy))
	expect(loaded.jobs.active().dusty == loaded.cleaning.PARTS and loaded.cleaning.part_progress("cooler-assembly") < 0.01
		and loaded.cleaning.part_progress("board") == 1.0 and loaded.cleaning.part_progress("fan-assembly") == 1.0
		and loaded.jobs.problems() == ["dust"], "Old save lost the unfinished heatsink clean")
	await free_bench(loaded)

func refused_files() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var newer := ConfigFile.new()
	newer.set_value("meta", "version", SaveGame.VERSION + 1)
	newer.save(TEST_DIR.path_join("newer.cfg"))
	expect("newer build" in SaveGame.read(TEST_DIR.path_join("newer.cfg")).get("error", ""), "A save from a newer build was not refused")
	var file := FileAccess.open(TEST_DIR.path_join("object.cfg"), FileAccess.WRITE)
	file.store_string("[jobs]\nbalance=Object(Node,\"script\":null)\n")
	file.close()
	expect(SaveGame.read(TEST_DIR.path_join("object.cfg")).has("error"), "A save holding an object was read")
	expect(SaveGame.read(TEST_DIR.path_join("missing.cfg")).has("error"), "A missing save was read")
	var older := ConfigFile.new()
	older.set_value("jobs", "balance", 5)
	expect(SaveGame.migrate(older) == "" and older.get_value("meta", "version") == SaveGame.VERSION, "A save without a version was not taken as current")

## Each scenario loads as its recipe says, and saves again as a whole game.
func scenarios() -> void:
	var found := SaveGame.scenarios()
	expect(found.size() >= 7, "Expected the scenario set, found %d" % found.size())
	for scenario in found:
		expect(scenario.label != "" and scenario.description != "", "%s has no label or description" % scenario.path)
		var result := SaveGame.read(scenario.path)
		expect(not result.has("error"), "%s did not read: %s" % [scenario.path, result.get("error")])
		if result.has("error"): continue
		var config: ConfigFile = result.config
		var bench := await make_bench()
		SaveGame.apply(bench, config)
		await create_timer(0.6).timeout
		var jobs: Node = bench.jobs
		var name: String = scenario.path.get_file()
		var card: Dictionary = config.get_value("jobs", "card", {})
		if not card.is_empty():
			var job: Dictionary = jobs.active()
			var stage: String = card.get("stage", "boxed")
			expect(job.get("faults", []) == card.get("faults", []) and job.get("state") == stage and jobs.is_tech(job) == (card.source == "tech"),
				"%s did not set up its card: %s %s" % [name, job.get("faults"), job.get("state")])
			if card.has("brand"): expect(job.brand == card.brand, "%s card was %s" % [name, job.brand])
			if card.get("glued", "") == "fan": expect(job.glued == bench.service.fan_screws, "%s card was not glued over the fan screws" % name)
			# A respray card carries its paint and has nothing broken: only the paint is left to do.
			if card.get("mod", "") == "repaint": expect(jobs.is_respray(job) and job.paint == card.paint and job.finish == card.get("finish", job.finish) and
				bench.paint.wanted_colour == card.paint, "%s was not a %s respray: %s" % [name, card.paint, job.get("paint")])
			if stage == "bench":
				var faults: Array[String] = []
				faults.assign(card.get("faults", []))
				if card.get("mod", "") == "repaint": faults.append("paint")
				expect(bench.gpu.visible and jobs.problems() == faults, "%s card was not in the holder with %s: %s" % [name, faults, jobs.problems()])
			else:
				expect(not bench.gpu.visible and bench.delivery_box.location == "desk", "%s card was not boxed on the desk" % name)
			expect(jobs.missing_equipment(job).is_empty(), "%s card needs %s" % [name, jobs.missing_equipment(job)])
		if config.get_value("shop", "kit_out", false):
			expect(bench.shop.CATALOG.keys().all(func(id): return bench.shop.owns(id)), "%s did not kit out the shop" % name)
		for id in config.get_value("shop", "owned", []):
			expect(bench.shop.is_available(id), "%s owns %s but it is not ready to use" % [name, id])
		if config.has_section_key("jobs", "shop_minutes"):
			expect(absf(jobs.shop_minutes - config.get_value("jobs", "shop_minutes")) < 2.0, "%s did not set the clock" % name)
		if config.has_section_key("techs", "points"): expect(jobs.techs.points == config.get_value("techs", "points"), "%s did not set tech points" % name)
		if config.has_section_key("shop", "unlimited_funds"): expect(bench.shop.unlimited_funds == config.get_value("shop", "unlimited_funds"), "%s wallet setting" % name)
		# Saved again, it is a whole game with the same card.
		var again := through_text(SaveGame.capture(bench))
		expect(again.get_value("jobs", "queue", []).map(func(job): return job.id) == jobs.queue.map(func(job): return job.id), "%s did not save its card again" % name)
		if name == "02_paste_job.cfg":
			await stand_at_card(bench)
			await capture("save-scenario-paste-job")
		if name == "08_respray_job.cfg":
			await stand_at_card(bench)
			await capture("save-scenario-respray-job")
		await free_bench(bench)
	# The Old Town scenario is one good return from opening the next zone.
	var old_town := await make_bench()
	SaveGame.apply(old_town, SaveGame.read(SaveGame.SCENARIO_DIR.path_join("05_old_town_next.cfg")).config)
	await create_timer(0.6).timeout
	expect(old_town.jobs.neighbourhood.unlocked == 1, "Old Town was open before the return")
	await stand_at_card(old_town)
	await old_town.debug_fix_and_return()
	old_town.delivery_window.arrival_delay = 0.1
	await preload("res://tests/pay_customer.gd").settle(old_town.jobs, {})
	expect(old_town.jobs.last_result.get("stars", 0) >= 3 and old_town.jobs.neighbourhood.unlocked == 2, "A good return did not open Old Town: %s stars" % old_town.jobs.last_result.get("stars"))
	await free_bench(old_town)

## The real thing: product play (the workbench as the current scene) writes the quicksave on F5
## and reloads the scene into it on F9.
func product_play() -> void:
	change_scene_to_file("res://scenes/workbench.tscn")
	for frame in range(5): await process_frame
	var play: Node3D = current_scene
	expect(play != null and play.saves_enabled() and play.hud.menu_section_buttons.saves.get_parent().visible, "Product play had no Saves section")
	if play == null: return
	play.hud.audio_save_timer.stop()
	expect(play.hud.quickload_button.disabled, "Quickload was offered with no quicksave")
	play.jobs.balance = 4321
	play.shop.set_unlimited(false)
	play.jobs.shop_minutes = 900.0
	key(play, KEY_F5)
	expect(FileAccess.file_exists(SaveGame.slot_path(SaveGame.QUICKSAVE)) and not play.hud.quickload_button.disabled, "F5 did not write the quicksave")
	key(play, KEY_F9)
	for frame in range(30):
		await process_frame
		if current_scene != null and current_scene != play: break
	for frame in range(5): await process_frame
	var loaded: Node3D = current_scene
	expect(loaded != null and loaded != play, "F9 did not reload the scene")
	if loaded == null or loaded == play: return
	loaded.hud.audio_save_timer.stop()
	expect(loaded.progression_enabled and loaded.jobs.balance == 4321 and not loaded.shop.unlimited_funds and absf(loaded.jobs.shop_minutes - 900.0) < 1.0,
		"The reloaded scene did not hold the quicksave: $%d at %s" % [loaded.jobs.balance, Jobs.clock_text(loaded.jobs.shop_minutes)])
	expect("Loaded Quicksave" in loaded.hud.status_label.text, "No load notice: " + loaded.hud.status_label.text)
	loaded.camera_rig.set_captured(false)
	loaded.hud.set_menu_open(true)
	loaded.hud.menu_section_buttons.saves.button_pressed = true
	for frame in range(3): await process_frame
	await capture("save-menu")
	loaded.queue_free()
	for frame in range(10): await process_frame
