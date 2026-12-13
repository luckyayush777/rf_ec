extends SceneTree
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
## Stands the player at a floor spot and looks at a world point.
func stand(bench: Node3D, at: Vector3, look_at: Vector3) -> void:
	var player = bench.camera_rig
	player.body.global_position = at
	player.update_camera()
	player.camera.look_at(look_at)
	player.look_pitch = player.camera.rotation.x
	player.look_yaw = player.camera.rotation.y
	player.update_camera()
	await physics_frame
func key(bench: Node3D, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	bench._unhandled_input(event)
## A real click at a viewport position, routed the way play routes it.
func click_at(bench: Node3D, at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		bench._unhandled_input(event)
		await process_frame
## Clicks a portal control on the in-world screen through the camera.
func click_page(bench: Node3D, control: Control) -> void:
	var computer: Node3D = bench.computer
	var middle := control.get_global_rect().get_center()
	await click_at(bench, bench.camera_rig.camera.unproject_position(computer.world_point(middle)))
## Read fresh each time: a capture run resizes the window after startup.
func centre() -> Vector2:
	return root.get_visible_rect().size * 0.5
func page_control(bench: Node3D, control_name: String) -> Control:
	return bench.computer.viewport.find_child(control_name, true, false)
## The emptied box is lifted off the desk, set down on the floor and lifted again; Q puts it back.
func move_empty_box(bench: Node3D) -> void:
	var box: Node3D = bench.delivery_box
	var Starter = preload("res://scripts/starter_shop.gd")
	# In front of the desk, in reach of the parked box.
	var player := Vector3(box.global_position.x, -4.43, 6.3)
	await stand(bench, player, box.global_position + Vector3(0, 0.3, 0))
	var aimed: Dictionary = bench.interaction_hit(centre())
	expect(aimed.get("action") == "empty_box", "The empty box could not be aimed at (hit %s at %s, box at %s)" % [aimed.get("target"), aimed.get("point"), box.global_position])
	await click_at(bench, centre())
	expect(bench.carrying_empty_box(), "Clicking the empty box did not pick it up")
	await create_timer(0.35).timeout
	# The first clear patch of floor in reach beside the player.
	var spot := {}
	for offset in [Vector3(3, 0, 0), Vector3(-4, 0, 1), Vector3(0, 0, 4), Vector3(3, 0, 3), Vector3(-3, 0, 3)]:
		await stand(bench, player, Vector3(player.x, Starter.FLOOR_Y, player.z) + offset)
		spot = bench.aside_placement(centre())
		if spot.get("allowed", false): break
	expect(spot.get("allowed", false), "No clear floor spot beside the desk accepted the empty box")
	await capture("jobs-empty-box-carried")
	key(bench, KEY_E)
	await create_timer(0.45).timeout
	expect(box.location == "aside" and not box.moving and box.get_meta("action") == "empty_box", "The empty box was not set down aside")
	var down := PhysicsRayQueryParameters3D.create(box.global_position + Vector3(0, 1, 0), box.global_position + Vector3(0, -2, 0), 1)
	var floor_hit := bench.get_world_3d().direct_space_state.intersect_ray(down)
	expect(not floor_hit.is_empty() and absf(box.global_position.y - floor_hit.position.y) < 0.02 and absf(floor_hit.position.y - Starter.FLOOR_Y) < 0.3,
		"The empty box did not land on the floor (y %.2f)" % box.global_position.y)
	await stand(bench, player, box.global_position + Vector3(0, 0.3, 0))
	await capture("jobs-empty-box-aside")
	expect(bench.interaction_hit(centre()).get("action") == "empty_box", "The empty box on the floor could not be aimed at")
	key(bench, KEY_E)
	await create_timer(0.35).timeout
	var lifted: Transform3D = box.pickup_pose
	expect(bench.carrying_empty_box(), "E did not lift the empty box off the floor")
	key(bench, KEY_Q)
	await create_timer(0.45).timeout
	expect(box.location == "aside" and box.global_transform.origin.is_equal_approx(lifted.origin), "Q did not put the empty box back")

func settle(bench: Node3D) -> void:
	for step in range(80):
		await create_timer(0.05).timeout
		if not bench.jobs.busy and not bench.inspection.moving: return
func equip_from_bag(bench: Node3D, id: String) -> void:
	bench.open_tool_menu(true)
	await create_timer(0.65).timeout
	await bench.select_tool(id)
	await create_timer(0.65).timeout
## Parcels come in through the window hatch; carry this one to the box's authored desk spot.
func fetch_parcel(bench: Node3D) -> void:
	bench.delivery_window.arrival_delay = 0.1
	while bench.delivery_box.location != "sill": await process_frame
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
func run() -> void:
	# Fault counts: geometric odds with 3 of 3 faults at exactly 10%.
	var Jobs = preload("res://scripts/repair_jobs.gd")
	var odds: Array[float] = Jobs.fault_odds(3)
	expect(absf(odds[2] - 0.1) < 0.0005 and absf(odds[0] + odds[1] + odds[2] - 1.0) < 0.0001, "Three-fault odds were %s" % [odds])
	expect(odds[0] > odds[1] and odds[1] > odds[2] and odds[0] + odds[1] > 0.8999,"One or two faults were not the common case: %s" % [odds])
	var four: Array[float] = Jobs.fault_odds(4)
	expect(four[3] < four[2] and four[2] < odds[2], "Adding a fault type did not make many-fault cards rarer: %s" % [four])
	var roller = Jobs.new()
	roller.rng.seed = 2610
	var counts := [0, 0, 0, 0]
	var kinds := {}
	for index in range(20000):
		var faults: Array[String] = roller.roll_faults()
		counts[faults.size()] += 1
		for fault in faults: kinds[fault] = kinds.get(fault, 0) + 1
	expect(counts[0] == 0 and absf(counts[3] / 20000.0 - 0.1) < 0.01, "Rolled fault counts were %s" % [counts])
	expect(counts[1] > counts[2] and counts[2] > counts[3], "Rolled fault counts did not fall with k: %s" % [counts])
	expect(kinds.size() == 3 and kinds.values().max() < kinds.values().min() * 1.06, "Fault kinds were not uniform: %s" % [kinds])
	roller.free()

	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.job_flow = true
	root.add_child(bench)
	await process_frame
	var jobs: Node = bench.jobs
	jobs.rng.seed = 77
	expect(not bench.gpu.visible and jobs.queue.is_empty() and jobs.offers.size() == jobs.OFFER_COUNT, "Product play did not open on an empty bench with offers")
	expect(jobs.balance == jobs.STARTING_BALANCE, "Starting balance was %d" % jobs.balance)
	var brands := {}
	for posted in jobs.offers:
		brands[posted.brand] = true
		expect(posted.brand in preload("res://scripts/gpu_style.gd").BRANDS and posted.brand in posted.model, "The job listing lost its brand")
	expect(brands.size() == 3, "The first job board did not offer all three brands")
	expect(bench.get_node("ThermalCameraBox").visible and not bench.tools.thermal_camera.visible and "thermal-camera" in bench.tools.locked,
		"Thermal camera was not boxed")
	await bench.tools.equip("thermal-camera")
	expect(bench.tools.equipped_tool == "", "A boxed thermal camera could be equipped")
	expect(not bench.testing_station.attach(), "An empty bench put a card on the test board")
	bench.inspection.lift()
	expect(not bench.inspection.held, "An empty bench let the hidden card be picked up")
	expect(preload("res://scripts/repair_status.gd").rows(bench).size() == 1, "The debug status listed a card that is not on the bench")
	await capture("jobs-empty-bench")

	# Walk up to the computer and use it with a real click on its screen.
	var computer: Node3D = bench.computer
	await stand(bench, Vector3(computer.global_position.x - 1.2, -4.43, computer.global_position.z - 5.5), computer.global_position + Vector3(-0.4, 5.2, 0))
	await capture("jobs-retro-pc")
	await stand(bench, Vector3(computer.global_position.x, -4.43, computer.global_position.z - 3.6), computer.screen.global_position)
	expect(bench.interaction_hit(centre()).get("action") == "computer", "The computer screen was not the aimed target")
	bench.camera_rig.set_captured(true)
	await click_at(bench, centre())
	expect(computer.in_use and not bench.camera_rig.captured, "Clicking the screen did not sit down at the computer")
	await create_timer(0.45).timeout
	# Sitting down types a burst of recorded keys; the click that sat down was not a page click.
	expect(computer.keystrokes == computer.LOGIN_KEYS, "Sitting down did not type a burst of keys (%d)" % computer.keystrokes)
	for player in [computer.keys_audio, computer.mouse_down_audio, computer.mouse_up_audio]:
		expect(player.stream != null and player.bus == &"PcInput", "%s has no sound or is not on the PC channel" % player.name)
	var clicks_before: int = computer.mouse_clicks
	expect(is_equal_approx(bench.camera_rig.anchor_weight, 1.0), "The camera did not settle on the screen")
	expect(bench.camera_rig.camera.global_transform.origin.distance_to(computer.screen.global_position) < 4.0, "The camera was not in front of the screen")
	bench.camera_rig.movement_override = Vector2(0, -1)
	var parked: Vector3 = bench.camera_rig.body.global_position
	for step in range(10): await physics_frame
	bench.camera_rig.movement_override = Vector2.ZERO
	expect(bench.camera_rig.body.global_position.distance_to(parked) < 0.01, "The player walked away while using the computer")
	await capture("jobs-portal-board")

	# Accept the first offer through the page.
	var offer: Dictionary = jobs.offers[0]
	var accept := page_control(bench, "Accept%d" % offer.id)
	expect(accept != null and not accept.disabled, "The job board had no live Accept button")
	if accept != null: await click_page(bench, accept)
	await process_frame
	expect(jobs.queue.size() == 1 and jobs.active().id == offer.id and jobs.active().state == "boxed", "Clicking Accept did not take the job")
	expect(computer.mouse_clicks == clicks_before + 1, "Clicking on the page made no mouse click sound")
	expect(bench.delivery_box.location == "sill" and not bench.delivery_window.busy() and jobs.offers.size() == jobs.OFFER_COUNT,
		"The parcel was not sent to the hatch or the board was not refilled")
	expect(not jobs.accept(jobs.offers[0].id) and jobs.queue.size() == jobs.MAX_QUEUE, "A second job fit on a one-card bench")
	computer.tab = "board"
	computer.refresh()
	var full := page_control(bench, "Accept%d" % jobs.offers[0].id)
	expect(full != null and full.disabled and "FULL" in full.text.to_upper(), "The board did not show the bench as full")
	# The tube's glass bulge: the page-to-tube inverse round-trips, and F-keys switch pages.
	var Computer = preload("res://scripts/shop_computer.gd")
	for probe in [Vector2(0.5, 0.5), Vector2(0.1, 0.2), Vector2(0.93, 0.88), Vector2(0.02, 0.6)]:
		expect(Computer.tube_to_page(Computer.page_to_tube(probe)).distance_to(probe) < 0.0001, "Tube mapping did not round-trip at %s" % probe)
	var keys_before: int = computer.keystrokes
	key(bench, KEY_F3)
	await process_frame
	expect(computer.tab == "ledger" and computer.keystrokes == keys_before + 1, "F3 did not open the ledger page with a keystroke")
	computer.tab = "bench"
	computer.refresh()
	await process_frame
	await capture("jobs-portal-bench-boxed")
	expect(bench.queue_monitor.slots.get_child_count() == jobs.MAX_QUEUE, "The queue display did not show one slot")
	key(bench, KEY_ESCAPE)
	expect(not computer.in_use and bench.camera_rig.captured, "Esc did not step away from the computer")
	await create_timer(0.45).timeout
	expect(is_equal_approx(bench.camera_rig.anchor_weight, 0.0), "The camera did not return to the player")

	# The parcel comes through the hatch; carried to the desk, one click opens it and the card
	# lands in the holder with its rolled faults.
	await fetch_parcel(bench)
	await stand(bench, Vector3(-0.3, -4.43, 9.0), bench.delivery_box.global_position + Vector3(0, 0.4, 0))
	await capture("jobs-delivery-box")
	expect(bench.interaction_hit(centre()).get("action") == "delivery_box", "The delivery box was not the aimed target")
	await click_at(bench, centre())
	expect(jobs.busy, "Clicking the box did not start unboxing")
	expect(bench.delivery_box.unbox_audio.playing, "Opening the box made no unboxing sound")
	await create_timer(0.5).timeout
	await capture("jobs-box-open")
	await settle(bench)
	var job: Dictionary = jobs.active()
	expect(bench.gpu.visible and job.state == "bench", "The card was not unboxed")
	await create_timer(0.4).timeout
	expect(bench.delivery_box.visible and bench.delivery_box.parked, "The opened packaging was not left on the desk")
	expect(bench.delivery_box.brand == job.brand and bench.gpu_style.brand == job.brand, "The card and packaging did not match the job's brand")
	var Contract = preload("res://scripts/asset_contract.gd")
	var packaging: AABB = bench.delivery_box.global_transform * Contract.bounds_in(bench.delivery_box)
	var mat: MeshInstance3D = bench.get_node("RepairDesk/Mat")
	expect(not packaging.intersects(mat.global_transform * mat.get_aabb()), "The packaging was left on the repair mat")
	expect(Contract.fits_table(packaging, bench.get_node("RepairDesk/Tabletop")), "The opened packaging overhung the desk")
	expect(bench.delivery_box.get_node_or_null("AntiStaticSleeve") != null, "The packaging had no anti-static material")
	await move_empty_box(bench)
	expect(bench.gpu.transform.is_equal_approx(bench.inspection.home), "The unboxed card did not land in its holder")
	expect(bench.cleaning.celebrated == ("dust" not in job.faults), "Dust did not match the rolled faults %s" % [job.faults])
	expect(bench.paste.dried == ("paste" in job.faults) and bench.paste.seated, "Paste did not match the rolled faults %s" % [job.faults])
	expect(bench.bearing.dry == ("bearing" in job.faults), "Bearing did not match the rolled faults %s" % [job.faults])
	expect(jobs.problems() == job.faults, "Problems %s did not match the rolled faults %s" % [jobs.problems(), job.faults])
	var status: Array[Dictionary] = preload("res://scripts/repair_status.gd").rows(bench)
	expect(status[0].label == "Job" and ", ".join(job.faults) in status[0].detail and status.size() == 8,"The debug status did not show the rolled faults")
	await capture("jobs-queue-monitor")

	# Returning needs the card assembled and set down; a held card is refused.
	await stand(bench, Vector3(-3.0, -4.43, 9.0), bench.gpu.global_position)
	bench.inspection.lift()
	await settle(bench)
	expect(jobs.return_card().is_empty() and jobs.last_refusal != "", "A card in hand was returned")
	bench.inspection.put_down()
	await settle(bench)

	# Fix everything (the debug fixes stand in for the service flows tested elsewhere), then return it from the page.
	bench.debug_clean_gpu()
	if bench.paste.dried: bench.paste.debug_repaste()
	if bench.bearing.dry: bench.bearing.debug_oil()
	expect(jobs.problems().is_empty(), "Debug fixes left problems: %s" % [jobs.problems()])
	# A paused removal is still unfinished service, even before a screw reaches the tray.
	await equip_from_bag(bench, "screwdriver")
	var screw_id: String = bench.service.fan_screws[0]
	expect(bench.service.begin_screw(screw_id), "Could not start partial screw removal")
	bench.service.advance_turn(0.3)
	bench.service.end_screw()
	await bench.tools.return_tool()
	var balance_before: int = jobs.balance
	expect(jobs.return_card().is_empty() and jobs.balance == balance_before and jobs.active().id == job.id,
		"Paused screw removal allowed a customer return")
	# Finish removing and refitting it through normal service before returning the card.
	await equip_from_bag(bench, "screwdriver")
	bench.service.begin_screw(screw_id)
	bench.service.advance_turn(1.5)
	await bench.service.motion.finished
	bench.service.begin_screw(screw_id)
	bench.service.advance_turn(1.5)
	await bench.tools.return_tool()
	expect(bench.service.turns.is_empty() and jobs.return_block() == "", "Completed screw service still blocked return")
	await stand(bench, Vector3(computer.global_position.x, -4.43, computer.global_position.z - 3.6), computer.screen.global_position)
	await click_at(bench, centre())
	await create_timer(0.45).timeout
	computer.tab = "bench"
	computer.refresh()
	await process_frame
	await process_frame
	var send := page_control(bench, "ReturnCard")
	expect(send != null and not send.disabled, "The bench page had no live return button")
	var before: int = jobs.balance
	if send != null: await click_page(bench, send)
	await process_frame
	expect(jobs.queue.is_empty() and not bench.gpu.visible, "Returning did not send the card away")
	expect(jobs.last_result.get("paid", false) and jobs.balance == before + job.pay, "A fixed card did not pay %d (balance %d -> %d)" % [job.pay, before, jobs.balance])
	expect(jobs.ledger.size() == 1, "The ledger did not record the job")
	await capture("jobs-portal-paid")
	key(bench, KEY_ESCAPE)
	await create_timer(0.45).timeout

	# An unfixed card goes back without payment, and says what is still wrong.
	expect(jobs.accept(jobs.offers[1].id), "A second job could not be taken after returning the first")
	await fetch_parcel(bench)
	await jobs.unbox()
	await settle(bench)
	var second: Dictionary = jobs.active()
	expect(bench.gpu_style.brand == second.brand and bench.delivery_box.brand == second.brand and bench.delivery_box.parked,
		"The next job inherited the previous card's appearance or discarded its packaging")
	expect(bench.service.turns.is_empty(), "The next job inherited screw progress")
	var screw: Node3D = bench.asset_contract.objects[screw_id]
	expect(screw.transform.is_equal_approx(bench.asset_contract.homes[screw_id].transform), "The next job inherited a displaced screw")
	before = jobs.balance
	var result: Dictionary = jobs.return_card()
	expect(not result.is_empty() and not result.paid and jobs.balance == before, "An unfixed card was paid")
	expect(result.left == second.faults and result.feedback != "", "The customer did not report the remaining faults")
	bench.queue_free()
	await process_frame

	# Fixtures keep the original three-fault card as a walk-in job, with the thermal camera out.
	var fixture = load("res://scenes/workbench.tscn").instantiate()
	root.add_child(fixture)
	await process_frame
	var walk_in: Dictionary = fixture.jobs.active()
	expect(fixture.gpu.visible and walk_in.get("state", "") == "bench" and walk_in.faults == ["dust", "paste", "bearing"],
		"The fixture bench lost its three-fault walk-in card")
	expect(fixture.jobs.problems() == walk_in.faults, "The walk-in card's problems were %s" % [fixture.jobs.problems()])
	expect(fixture.tools.locked.is_empty() and not fixture.get_node("ThermalCameraBox").visible, "Fixtures boxed the thermal camera")
	fixture.queue_free()
	await process_frame
	print("PASS: fault-count odds, portal job accept/return by clicks, one-card queue, delivery box unboxing with rolled faults, payment and fixtures" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
