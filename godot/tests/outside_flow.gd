extends SceneTree
## The right-wall window and mountain view, the day/night cycle from the shop clock, the hatch
## shutter's sounds, a tech's parcel rolling in through the trade slot beside the hatch and
## carried to the repair desk, and ending the day through the front door. `-- --capture`
## writes the views to build/.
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
func stand(bench: Node3D, at: Vector3, look_at: Vector3) -> void:
	var player = bench.camera_rig
	player.body.global_position = at
	player.update_camera()
	player.camera.look_at(look_at)
	player.look_pitch = player.camera.rotation.x
	player.look_yaw = player.camera.rotation.y
	player.update_camera()
	await physics_frame
	await process_frame
func key(bench: Node3D, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	bench._unhandled_input(event)
func click_at(bench: Node3D, at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		bench._unhandled_input(event)
		await process_frame
func centre() -> Vector2:
	return root.get_visible_rect().size * 0.5
## Sets the shop clock and lets the day cycle and renderer catch up.
func at_time(bench: Node3D, hours: float) -> void:
	bench.jobs.shop_minutes = floorf(bench.jobs.shop_minutes / 1440.0) * 1440.0 + hours * 60.0
	bench.day_cycle.update()
	for frame in range(3): await process_frame

## The Blender landscape: every part inside the sky dome, a terrain that never folds over
## itself (a fold renders dark seams), a flat lawn outside the window, snow on the range, and
## the village windows glowing after dark.
func check_landscape(scenery: Node3D) -> void:
	for name in ["Terrain", "Lake", "Forest", "Foliage", "YardBark", "Fence", "VillageWalls", "VillageRoofs", "WindowLights"]:
		expect(scenery.meshes.has(name), "The landscape has no " + name)
	for name in scenery.meshes:
		var outside := 0
		for vertex in scenery.meshes[name].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			# Includes space for the maximum foliage wind displacement.
			if vertex.distance_to(scenery.DOME_CENTRE) + 0.2 >= scenery.DOME_RADIUS: outside += 1
		expect(outside == 0, "%s had %d vertices outside the sky dome" % [name, outside])
	var arrays: Array = scenery.meshes["Terrain"].mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var up := 0
	var down := 0
	for index in range(0, indices.size(), 3):
		var a := vertices[indices[index]]
		var turn := (vertices[indices[index + 1]] - a).cross(vertices[indices[index + 2]] - a).y
		if turn > 0.0: up += 1
		elif turn < 0.0: down += 1
	expect(mini(up, down) == 0 and up + down == indices.size() / 3, "The terrain had %d folded or degenerate triangles" % (indices.size() / 3 - maxi(up, down)))
	var lawn := 0
	var bumps := 0
	var snow := 0
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for index in vertices.size():
		var vertex := vertices[index]
		if vertex.x > 36.0 and vertex.x < 75.0 and absf(vertex.z + 7.0) < 30.0:
			lawn += 1
			if absf(vertex.y - scenery.YARD_TOP) > 0.02: bumps += 1
		if vertex.y > 90.0 and colors[index].r > 0.8 and colors[index].b > 0.8: snow += 1
	expect(lawn > 0 and bumps == 0, "The lawn outside the window was not flat (%d of %d points off)" % [bumps, lawn])
	expect(snow > 0, "No snow on the mountains")

func run() -> void:
	var Jobs = preload("res://scripts/repair_jobs.gd")
	var DayCycle = preload("res://scripts/day_cycle.gd")
	var Room = preload("res://scripts/shop_interior.gd")
	# The sun rises in the east (-X), crosses the south and sets in the west, out of the window.
	expect(DayCycle.sun_direction(6.0).x < -0.9 and absf(DayCycle.sun_direction(6.0).y) < 0.05, "Sunrise was not on the eastern horizon")
	expect(DayCycle.sun_direction(12.75).y > 0.8, "The sun was not high at midday")
	expect(DayCycle.sun_direction(19.5).x > 0.9 and absf(DayCycle.sun_direction(19.5).y) < 0.05, "Sunset was not on the western horizon")
	expect(DayCycle.sun_direction(1.0).y < -0.5, "The sun was up at night")

	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.job_flow = true
	root.add_child(bench)
	await process_frame
	var jobs: Node = bench.jobs
	var day: Node = bench.day_cycle
	var box: Node3D = bench.delivery_box
	var hatch: Node3D = bench.delivery_window
	day.fade_time = 0.25
	day.dark_time = 0.3
	expect(day != null and hatch != null and bench.scenery != null, "First-person play had no day cycle, delivery hatch or scenery")
	check_landscape(bench.scenery)
	expect(is_equal_approx(Jobs.SHOP_MINUTES_PER_SECOND * 60.0 * 24.0, Jobs.CLOSING_MINUTE - Jobs.OPENING_MINUTE),
		"The 09:00-21:00 day did not last 24 real minutes")

	# The window: the solid wall is replaced around an opening, and the room still holds you in.
	var shell: Node3D = bench.get_node("ShopInterior")
	expect(not shell.find_child("right-plaster-wall", true, false).visible, "The solid right wall still covers the window")
	for piece in ["WallBelowWindow", "WallAboveWindow", "WallBackOfWindow", "WallFrontOfWindow", "WindowGlass", "HatchCounter", "Transom"]:
		expect(shell.find_child(piece, true, false) != null, "The window is missing " + piece)
	await stand(bench, Vector3(29.0, -4.43, -7.0), Vector3(40.0, 3.0, -7.0))
	bench.camera_rig.movement_override = Vector2(0, -1)
	for step in range(40): await physics_frame
	bench.camera_rig.movement_override = Vector2.ZERO
	expect(bench.camera_rig.body.global_position.x < Room.WALL_X.x - 0.5, "Walked out through the window (x %.2f)" % bench.camera_rig.body.global_position.x)

	# The room is lit evenly by its own lights at every hour; only the view outside changes.
	var environment: Environment = bench.get_node("Environment").environment
	var template = load("res://scenes/workbench.tscn").instantiate()
	var authored: Environment = template.get_node("Environment").environment
	template.free()
	var room_light := func() -> Vector3:
		return Vector3(environment.ambient_light_energy, bench.get_node("FillLight").light_energy, bench.get_node("KeyLight").light_energy)
	await at_time(bench, 9.0)
	var morning: Vector3 = room_light.call()
	expect(day.state.daylight > 0.99 and is_equal_approx(morning.x, authored.ambient_light_energy * day.DEFAULT_LIGHT * day.AMBIENT_TRIM), "The morning room light was not the toned-down authored rig")
	# The debug Lighting slider scales the room and the outdoor light together.
	var outdoor_light: Color = day.state.light_color
	day.set_light_scale(day.DEFAULT_LIGHT * 1.5)
	expect(room_light.call().is_equal_approx(morning * 1.5) and day.state.light_color.r > outdoor_light.r * 1.4, "The scene light level did not scale room and outdoor light")
	day.set_light_scale(day.DEFAULT_LIGHT)
	expect(bench.find_child("WindowSunbeam", true, false) == null and bench.find_children("*", "SpotLight3D", true, false).is_empty(),
		"Daylight was still simulated through the window")
	expect(bench.find_children("*", "OmniLight3D", true, false).all(func(lamp): return lamp.light_energy < 0.5), "A lamp lit the room unevenly")
	await stand(bench, Vector3(10.0, -4.43, -7.0), Vector3(Room.WALL_X.x, 4.6, -7.0))
	await capture("outside-morning")
	await stand(bench, Vector3(27.0, -4.43, -7.0), Vector3(Room.WALL_X.x + 20.0, 1.0, -7.0))
	await capture("outside-close")
	await at_time(bench, 17.5)
	expect(room_light.call().is_equal_approx(morning), "The room light changed in the afternoon")
	await stand(bench, Vector3(26.0, -4.43, 10.0), Vector3(9.0, -4.5, -12.0))
	await capture("outside-room-afternoon")
	await at_time(bench, 18.8)
	await stand(bench, Vector3(10.0, -4.43, -7.0), Vector3(Room.WALL_X.x, 4.6, -7.0))
	await capture("outside-sunset")
	# Night: the sky darkens and stars come out; the room stays as bright as by day.
	await at_time(bench, 22.5)
	expect(day.state.night > 0.9 and day.state.daylight < 0.01, "It was not night at 22:30")
	expect(room_light.call().is_equal_approx(morning), "The room light changed at night")
	var lights: ShaderMaterial = bench.scenery.meshes["WindowLights"].material_override
	expect(lights.get_shader_parameter("glow") == 1.0 and lights.get_shader_parameter("night") > 0.9, "The village windows did not light up at night")
	await capture("outside-night")
	await at_time(bench, 9.0)
	var fresh = load("res://scenes/workbench.tscn").instantiate()
	expect(is_equal_approx(fresh.get_node("Environment").environment.ambient_light_energy, authored.ambient_light_energy), "A later workbench inherited this one's room light")
	fresh.free()

	# Closing time is announced once, as the clock passes 21:00.
	bench.jobs.shop_minutes = Jobs.CLOSING_MINUTE - 0.02
	day.update()
	for frame in range(10): await process_frame
	expect("closing time" in bench.hud.status_label.text, "Closing time was not announced")
	# Opening tomorrow: from the evening, and from after midnight.
	jobs.shop_minutes = 22 * 60.0
	jobs.start_next_day()
	expect(is_equal_approx(jobs.shop_minutes, 1440.0 + Jobs.OPENING_MINUTE) and jobs.day() == 2, "The evening did not roll to 09:00 on day 2")
	jobs.shop_minutes = 1440.0 + 30.0
	jobs.start_next_day()
	expect(is_equal_approx(jobs.shop_minutes, 1440.0 + Jobs.OPENING_MINUTE), "After midnight the shop did not open that morning")
	jobs.shop_minutes = Jobs.OPENING_MINUTE + 60.0

	# The retro cash register stands on the counter's back bay, clear of the hatch and the glass,
	# keys toward the room.
	var till: Node3D = hatch.get_node("CashRegister")
	var till_box := AABB()
	var meshes: Array = till.find_children("*", "MeshInstance3D", true, false)
	for index in range(meshes.size()):
		var part: AABB = meshes[index].global_transform * meshes[index].get_aabb()
		till_box = part if index == 0 else till_box.merge(part)
	expect(meshes.size() > 20 and absf(till_box.position.y - Room.SILL_Y) < 0.02 and till_box.position.x > Room.WALL_X.x - Room.COUNTER_DEPTH and
		till_box.end.x < Room.WALL_X.x - 0.1 and till_box.end.z < Room.HATCH_Z.x - 0.2 and till_box.position.z > Room.WINDOW_Z.x,
		"The cash register was not on the counter's back bay: %s" % till_box)
	await stand(bench, Vector3(26.5, -4.43, -11.0), Vector3(31.5, -0.2, -12.9))
	await capture("outside-cash-register")
	# The roller shutter: distinct opening and closing recordings on its own channel, each fitting
	# the motion; muting silences both.
	await stand(bench, Vector3(26.0, -4.43, -7.0), Vector3(Room.WALL_X.x, 1.0, -7.0))
	var shutter_up := [false]
	hatch.open_shutter(func(): shutter_up[0] = true)
	expect(hatch.audio.playing and hatch.audio.bus == &"Shutter", "The shutter made no sound on its channel")
	expect(hatch.audio.stream == hatch.SHUTTER_OPEN and hatch.SHUTTER_OPEN != hatch.SHUTTER_CLOSE, "The shutter did not use a distinct opening recording")
	for stream in [hatch.SHUTTER_OPEN, hatch.SHUTTER_CLOSE]:
		expect(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED and stream.get_length() >= hatch.SHUTTER_TIME and stream.get_length() < hatch.SHUTTER_TIME + 0.5, "A shutter recording loops or does not fit the motion and its short decay")
	while not shutter_up[0]: await process_frame
	await capture("outside-hatch-open")
	var shutter_down := [false]
	hatch.close_shutter(func(): shutter_down[0] = true)
	expect(hatch.audio.playing and hatch.audio.stream == hatch.SHUTTER_CLOSE, "The shutter did not play its closing recording as it descended")
	hatch.set_muted(true)
	expect(not hatch.audio.playing, "Muting did not stop the shutter recording")
	hatch.play_shutter(hatch.SHUTTER_CLOSE)
	expect(not hatch.audio.playing, "A shutter recording played while muted")
	hatch.set_muted(false)
	while not shutter_down[0]: await process_frame

	# Accepting a tech's job sends the parcel by courier to the trade slot beside the hatch:
	# nothing on the desk, nothing to open yet, nobody walking it up, and the shutter stays down.
	var offer: Dictionary = jobs.offers[0]
	var accepted_at := Time.get_ticks_msec()
	expect(jobs.accept(offer.id), "The job could not be accepted")
	expect(box.location == "outside" and not box.visible and hatch.state == "waiting", "The parcel did not wait outside")
	expect(jobs.is_tech(offer) and hatch.visitor == null and not hatch.visitor_coming(), "A tech's couriered card came with a visitor")
	jobs.unbox()
	expect(not jobs.busy and jobs.active().state == "boxed", "A parcel still outside could be unboxed")
	expect("trade slot" in bench.hud.status_label.text, "The status did not point at the trade slot: %s" % bench.hud.status_label.text)
	var slot: Transform3D = hatch.slot_transform()
	expect(slot.origin.z > Room.SLOT_Z.x and slot.origin.z < Room.SLOT_Z.y and slot.origin.z > Room.HATCH_Z.y, "The trade slot's counter spot was not beside the hatch")
	await stand(bench, Vector3(25.0, -4.43, -2.0), Vector3(Room.WALL_X.x, 0.4, slot.origin.z))
	while hatch.state == "waiting": await process_frame
	var waited := (Time.get_ticks_msec() - accepted_at) / 1000.0
	expect(waited > 2.0 and waited < 3.2, "The courier's parcel reached the chute after %.2f s, not 2-3 s" % waited)
	expect(hatch.state == "posting" and box.visible and box.global_position.x > Room.WALL_X.y, "The parcel was not left on the chute outside")
	# It rolls in, pushing the flap open; the shutter never moves.
	var widest := 0.0
	var shot := false
	while hatch.state == "posting":
		widest = maxf(widest, -hatch.flap.rotation.z)
		if not shot and box.global_position.x < Room.WALL_X.x + Room.SLOT_PANEL_X.y and box.global_position.x > Room.WALL_X.x - 0.3:
			shot = true
			await capture("outside-trade-slot")
		expect(is_zero_approx(hatch.opening) and not hatch.audio.playing, "The shutter moved for a tech's parcel")
		await process_frame
	expect(widest > hatch.FLAP_OPEN * 0.9, "The parcel did not push the slot's flap open (%.2f rad)" % widest)
	while hatch.busy(): await process_frame
	expect(is_zero_approx(hatch.flap.rotation.z), "The slot's flap did not swing shut")
	expect(box.location == "sill" and box.visible and box.get_meta("action") == "parcel", "The parcel did not land on the counter")
	expect(box.global_transform.origin.distance_to(slot.origin) < 0.01, "The parcel was not on the counter inside the trade slot")
	expect(is_zero_approx(hatch.opening) and hatch.slats.all(func(slat): return slat.visible), "The shutter was not down")
	await capture("outside-parcel-on-sill")

	# Pick it up from the counter, put it back with Q, pick it up again.
	await stand(bench, Vector3(28.0, -4.43, -2.0), box.global_position + Vector3(0, 0.3, 0))
	expect(bench.interaction_hit(centre()).get("action") == "parcel", "The parcel on the counter was not the aimed target")
	await create_timer(0.15).timeout
	expect("pick up the parcel" in bench.hud.interaction_hint.text, "No pick-up prompt on the parcel")
	await click_at(bench, centre())
	expect(box.location == "held" and box.get_parent() == bench.camera_rig.camera, "Clicking the parcel did not pick it up")
	await create_timer(0.4).timeout
	await capture("outside-parcel-carried")
	key(bench, KEY_E)
	expect(box.location == "held", "E away from the desk dropped the parcel")
	key(bench, KEY_Q)
	await create_timer(0.45).timeout
	expect(box.location == "sill" and box.get_parent() == bench, "Q did not put the parcel back on the counter")
	expect(box.global_transform.origin.distance_to(slot.origin) < 0.01, "Q did not put the parcel back where it was lifted")
	expect(box.scale.is_equal_approx(Vector3.ONE), "The parcel kept its carried size on the counter")
	# Re-aim: a rendered run's real mouse may have turned the view.
	await stand(bench, Vector3(28.0, -4.43, -2.0), box.global_position + Vector3(0, 0.3, 0))
	await click_at(bench, centre())
	await create_timer(0.4).timeout
	expect(bench.carrying_parcel(), "The parcel could not be picked up again")
	# Hands full: no tool bag, no computer.
	key(bench, KEY_T)
	expect(not bench.tool_menu_open, "The tool bag opened while carrying the parcel")

	# Carry it to the repair desk and set it down on a clear spot by its authored place.
	expect(not bench.parcel_placement(bench.gpu.global_position).allowed, "The parcel could be set down in the card holder")
	await stand(bench, Vector3(-0.3, -4.43, 9.0), bench.parcel_spot)
	await create_timer(0.15).timeout
	expect(bench.interaction_hit(centre()).get("action") == "desk", "The desk was not the aimed target")
	expect(bench.placement_marker.visible and bench.placement_material.albedo_color == Color("#71e6b0"), "No green placement marker for the parcel")
	await capture("outside-parcel-placing")
	await stand(bench, Vector3(-0.3, -4.43, 9.0), bench.parcel_spot)
	await click_at(bench, centre())
	await create_timer(0.5).timeout
	expect(box.location == "desk" and box.get_meta("action") == "delivery_box" and box.get_parent() == bench, "The parcel was not set down on the desk")
	expect(Vector2(box.global_position.x, box.global_position.z).distance_to(Vector2(bench.parcel_spot.x, bench.parcel_spot.z)) < 0.6
		and is_equal_approx(box.global_position.y, bench.parcel_spot.y), "The parcel did not land where it was aimed")
	expect(box.transform.is_equal_approx(box.rest), "The box's rest did not follow it to the desk")
	await stand(bench, Vector3(-0.3, -4.43, 9.0), box.global_position + Vector3(0, 0.4, 0))
	expect(bench.interaction_hit(centre()).get("action") == "delivery_box", "The parcel on the desk was not openable")
	await click_at(bench, centre())
	for step in range(80):
		await create_timer(0.05).timeout
		if not jobs.busy: break
	expect(bench.gpu.visible and jobs.active().state == "bench" and box.parked, "The carried parcel could not be unboxed")

	# The front door ends the day: refused with a part in hand, then fade to 09:00 tomorrow.
	var door: Node3D = shell.find_child("EntranceDoor", true, false)
	await stand(bench, Vector3(door.global_position.x, -4.43, door.global_position.z - 8.0), door.global_position)
	expect(bench.interaction_hit(centre()).get("action") == "exit_door", "The front door was not the aimed target")
	await create_timer(0.15).timeout
	expect("end the day" in bench.hud.interaction_hint.text, "No prompt on the exit door")
	bench.inspection.held = true
	bench.end_day()
	expect(not day.busy and "Set the part down" in bench.hud.status_label.text, "Left for the night with a card in hand")
	bench.inspection.held = false
	jobs.shop_minutes = 20 * 60.0 + 15.0
	var before_day: int = jobs.day()
	await stand(bench, Vector3(door.global_position.x, -4.43, door.global_position.z - 8.0), door.global_position)
	await click_at(bench, centre())
	expect(day.busy and not bench.ready_for_action(), "Clicking the door did not start the end of the day")
	await create_timer(0.35).timeout
	await capture("outside-day-end")
	while day.busy: await process_frame
	# The clock keeps running through the fade-in.
	var opened_at: float = fmod(jobs.shop_minutes, 1440.0) - Jobs.OPENING_MINUTE
	expect(jobs.day() == before_day + 1 and opened_at >= 0.0 and opened_at < 2.0, "The next day did not open at 09:00")
	expect(bench.camera_rig.body.global_position.distance_to(bench.camera_rig.SPAWN) < 0.5, "The player did not start the day by the bench")
	expect("Day %d" % jobs.day() in bench.hud.status_label.text, "The new day was not announced")
	expect(bench.gpu.visible and jobs.active().state == "bench", "The card on the bench did not stay overnight")
	expect(not day.overlay.visible and bench.ready_for_action(), "The day transition did not finish")
	bench.queue_free()
	for frame in range(12): await process_frame
	print("PASS: window and wall collision, time-of-day sky and room light, closing notice, next-day rollover, hatch delivery in 2-3 s, carrying and placing the parcel, unboxing and leaving through the door" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
