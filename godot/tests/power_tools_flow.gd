extends SceneTree
## The electric screwdriver and the magnetic screw plate (gpu_service.gd): the electric driver
## turns a screw out and back in ELECTRIC_SPEED times faster than the hand screwdriver, to its
## motor; the plate, clicked onto the fan shroud in focus, drops onto the fan, spins its bits and
## takes all four fan screws out to the tray at once, refusing while a fan screw is out or glued
## and never turning a single screw. Either driver satisfies a job's screwdriver.
## `-- --capture` writes the plate at work and both tools in the roll.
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
func wait_for(condition: Callable, seconds := 5.0) -> bool:
	var started := Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - started > seconds * 1000.0: return false
		await process_frame
	return true
func click(view: CanvasLayer, at: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = at
	view.view_input(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = at
	view._input(up)

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	bench.hud.audio_save_timer.stop()
	bench.camera_rig.body.position = Vector3(-3, -4.35, 6)
	bench.camera_rig.update_camera()
	bench.camera_rig.camera.look_at(bench.gpu.global_position)
	var service: Node = bench.service
	var notices: Array[String] = []
	service.notice.connect(func(text: String): notices.append(text))
	var fan_screws: Array = service.fan_screws
	expect(fan_screws.size() == 4, "The card has %d fan screws" % fan_screws.size())

	# tool_art_flow picks every roll tool. Open the roll here only for the rendered view.
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		bench.open_tool_menu(true)
		await wait_for(func(): return not bench.tools.busy)
		await capture("power-tools-roll")
		await bench.close_tool_menu()

	# The electric screwdriver: a fan screw out in a third of the hand screwdriver's time, to its motor.
	await bench.tools.equip("electric-screwdriver")
	expect(bench.tools.equipped_tool == "electric-screwdriver" and bench.tools.driver_equipped() and bench.tools.focus_tool(),
		"The electric screwdriver could not be taken as a screw driver")
	var view: CanvasLayer = bench.closeup
	view.show_view("service", bench.gpu)
	view.direction = bench.gpu.global_basis.y.normalized()
	await process_frame
	await process_frame
	expect(service.begin_screw("fan-screw-1"), "The electric screwdriver could not start a screw: %s" % [notices.back() if not notices.is_empty() else ""])
	# One frame's audio update with no time passing (a real frame could finish the fast screw).
	service._process(0.0)
	expect(service.motor_audio.playing or service.muted, "The electric screwdriver made no motor sound")
	expect(not service.audio.playing, "The electric screwdriver played the hand screwdriver's ratchet")
	view.show_precision_tool(0.15)
	var motor_body: Node3D = view.precision_view.models["electric-screwdriver"]
	var barrel := motor_body.global_basis
	var bit: Basis = view.precision_view.chuck.global_basis
	service.advance_turn(0.25)
	view.show_precision_tool(0.15)
	expect(motor_body.is_visible_in_tree() and barrel.y.normalized().dot(motor_body.global_basis.y.normalized()) > 0.99 and
		not bit.is_equal_approx(view.precision_view.chuck.global_basis), "Electric driver must spin only the bit")
	var partway: float = service.turns["fan-screw-1"].progress
	expect(is_equal_approx(partway, 0.25 * service.ELECTRIC_SPEED / 1.5), "The electric screwdriver turned at %.2f, not %.1fx" % [partway, service.ELECTRIC_SPEED])
	await capture("electric-driver-turn")
	service.advance_turn(0.3)
	expect("fan-screw-1" in service.removed, "The electric screwdriver did not take the screw out in half a second")
	await wait_for(func(): return not service.moving)
	# ...and back in as fast.
	expect(service.begin_screw("fan-screw-1"), "The electric screwdriver could not refit the screw")
	service.advance_turn(0.55)
	expect("fan-screw-1" not in service.removed and not service.motor_audio.playing, "The electric screwdriver did not refit the screw, or kept whining")
	view.close()
	await bench.tools.return_tool()

	# The plate: on a single screw it says to use the shroud.
	await bench.tools.equip("screw-plate")
	expect(bench.tools.equipped_tool == "screw-plate" and bench.tools.focus_tool(), "The screw plate could not be taken as a focus tool")
	expect(not service.begin_screw("fan-screw-2") and service.active_screw == "" and "fan shroud" in notices.back(), "The plate turned a single screw")
	expect(bench.open_service_view({"action": "gpu", "target": bench.gpu}), "The plate did not open the card's focus view")
	view.direction = bench.gpu.global_basis.y.normalized()
	view.update_camera()
	await process_frame
	await process_frame
	# Clicking off the fan only says where it goes.
	var board: MeshInstance3D = bench.gpu.find_child("board-top", true, false)
	var off_fan: Vector2 = view.camera.unproject_position(board.global_transform * (board.get_aabb().position + board.get_aabb().size * Vector3(0.95, 1.0, 0.5)))
	if not view.on_fan(view.pick.hit_at(off_fan)):
		click(view, off_fan)
		expect(service.plate_progress < 0.0 and "fan shroud" in view.status.text, "A click off the fan stuck the plate on: " + view.status.text)
	# Glued shut, the plate refuses like the screwdriver.
	bench.glue.set_sealed(["fan-screw-3"])
	expect(not service.stick_plate() and service.plate_progress < 0.0, "The plate went onto a glued fan")
	bench.glue.set_sealed([])
	# On the shroud: it drops on, spins its bits, and all four screws come out to the tray.
	var housing: MeshInstance3D = bench.gpu.find_child("fan-housing", true, false)
	var corner: Vector3 = housing.global_transform * (housing.get_aabb().position + housing.get_aabb().size * Vector3(0.12, 1.0, 0.5))
	var on_shroud: Vector2 = view.camera.unproject_position(corner)
	expect(view.on_fan(view.pick.hit_at(on_shroud)), "The fan shroud was not under the test's click")
	click(view, on_shroud)
	expect(service.plate_progress >= 0.0 and service.busy, "Clicking the fan shroud did not stick the plate on: %s" % [notices.back() if not notices.is_empty() else ""])
	var turning: bool = await wait_for(func(): return service.plate_turn() > 0.45, 3.0)
	expect(turning, "The plate's bits never turned the screws")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_Q
	key.pressed = true
	view._input(key)
	expect(view.return_area.disabled and bench.tools.equipped_tool == "screw-plate" and "Tool returned" not in view.status.text,
		"Return was offered or reported while the plate was running")
	var plate: Node3D = view.plate_view
	var seat: Transform3D = service.plate_seat()
	var tip: Node3D = plate.get_node("Tip1")
	var screw_head: Vector3 = bench.asset_contract.objects["fan-screw-1"].global_position
	expect(plate.visible and not is_zero_approx(plate.get_node("Bit1").rotation.y) and plate.global_position.y > seat.origin.y,
		"The plate was not on the fan riding up with spinning bits")
	expect(Vector2(tip.global_position.x, tip.global_position.z).distance_to(Vector2(screw_head.x, screw_head.z)) < 0.08 * seat.basis.get_scale().x * 4.0,
		"The plate's first bit was not over fan screw 1: %s vs %s" % [tip.global_position, screw_head])
	expect(service.motor_audio.playing or service.muted, "The plate made no motor sound")
	await capture("screw-plate-at-work")
	var done: bool = await wait_for(func(): return service.plate_progress < 0.0 and not service.moving, 4.0)
	expect(done and fan_screws.all(func(id): return id in service.removed), "The plate did not take all four fan screws out: %s" % [service.removed])
	for id in fan_screws:
		var screw: Node3D = bench.asset_contract.objects[id]
		expect(screw.global_transform.is_equal_approx(service.tray_slot(id, screw)), "%s did not land in the tray" % id)
	expect(not plate.visible and not service.motor_audio.playing, "The plate stayed on the fan or kept whining")
	await capture("screw-plate-done")
	# With screws out, it refuses.
	expect(service.stick_plate() and service.plate_refitting, "Fan refit refused")
	expect(await wait_for(func(): return not service.busy, 4.0) and fan_screws.all(func(id): return id not in service.removed), "Fan screws did not tighten")
	expect(service.stick_plate() and await wait_for(func(): return not service.busy, 4.0), "Fan removal after refit failed")
	# Flip with the short setting, then extend and lock the plate on the rear pattern.
	view.direction = -view.direction
	view.update_camera()
	var rear_head: Node3D = bench.asset_contract.objects["cooler-screw-1"]
	click(view, view.camera.unproject_position(rear_head.global_position))
	expect(not view.adjusting_plate and "Unplug" in view.status.text, "The plate bypassed the fan cable")
	view.close()
	await bench.tools.return_tool()
	expect(service.toggle_cable(), "Could not unplug the fan cable")
	await wait_for(func(): return not service.busy)
	await bench.tools.equip("screw-plate")
	expect(bench.open_service_view({"action": "gpu", "target": bench.gpu}), "Could not reopen rear view")
	await process_frame
	await process_frame
	view.direction = -bench.gpu.global_basis.y.normalized()
	view.update_camera()
	var rear_click: Vector2 = view.camera.unproject_position(rear_head.global_position)
	bench.glue.set_sealed(["cooler-screw-3"])
	expect(not service.stick_plate(true), "The plate ignored rear glue")
	bench.glue.set_sealed([])
	service.turns["cooler-screw-2"] = {"progress": 0.3, "reinstall": false}
	expect(not service.stick_plate(true), "The plate ignored a partially turned rear screw")
	service.turns.erase("cooler-screw-2")
	click(view, rear_click)
	await process_frame
	expect(view.adjusting_plate and plate.visible and not service.busy and not service.motor_audio.playing, "Rear plate did not wait for a drag: " + view.status.text)
	var start: Vector2 = view.camera.unproject_position(plate.get_node("Tip1").global_position)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = start
	view.view_input(down)
	var drag := InputEventMouseMotion.new()
	drag.position = start.lerp(rear_click, 0.5)
	view.view_input(drag)
	expect(view.plate_extension > 0.2 and view.plate_extension < 0.8 and not service.busy, "Partial drag did not stretch the plate")
	await capture("screw-plate-adjust")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	view._input(up)
	expect(view.adjusting_plate and not view.plate_dragging and not service.busy, "Early release started the motor")
	# Retry from the other end with the camera tilted and the long axis rotated.
	view.direction = (bench.gpu.global_basis.x * 0.35 - bench.gpu.global_basis.y + bench.gpu.global_basis.z * 0.25).normalized()
	view.update_camera()
	view.show_plate()
	down.position = view.camera.unproject_position(plate.get_node("Tip4").global_position)
	view.view_input(down)
	drag.position = view.camera.unproject_position(bench.asset_contract.objects[service.cooler_screws[3]].global_position)
	view.view_input(drag)
	view._input(up)
	expect(service.plate_click.playing or service.muted, "No latch click")
	expect(service.busy and service.plate_rear, "Rear plate did not lock and start: " + view.status.text)
	expect(await wait_for(func(): return service.plate_turn() > 0.35, 3.0), "Rear bits never turned")
	for i in range(4):
		var head: Node3D = bench.asset_contract.objects[service.cooler_screws[i]]
		var offset: Vector3 = plate.get_node("Tip%d" % (i + 1)).global_position - head.global_position
		expect(offset.cross(head.global_basis.y.normalized()).length() < 0.02, "Rear tip misaligned: " + str(i))
	await capture("screw-plate-rear")
	expect(await wait_for(func(): return not service.busy, 4.0), "Rear plate timed out")
	for id in service.cooler_screws:
		var screw: Node3D = bench.asset_contract.objects[id]
		expect(id in service.removed and screw.global_transform.is_equal_approx(service.tray_slot(id, screw)), "Missing tray screw " + id)
	expect(not view.adjusting_plate and not plate.visible, "Plate stayed on the rear")
	expect(service.stick_plate(true) and service.plate_refitting, "Rear refit refused")
	expect(await wait_for(func(): return not service.busy, 4.0) and service.cooler_screws.all(func(id): return id not in service.removed), "Rear screws did not tighten")
	view.close()
	await bench.tools.return_tool()
	# Only the fan cable (unplugged by hand as usual) still holds the fan, no screw.
	var lift: Dictionary = service.decision("remove", "fan-assembly")
	expect(not lift.missing.any(func(id): return id in fan_screws), "Fan screws still held the fan after the plate: %s" % lift.reason)

	# Either driver does a job's screwdriver work (the shop runs in a progression bench).
	bench.queue_free()
	await process_frame
	bench = load("res://scenes/workbench.tscn").instantiate()
	bench.progression_enabled = true
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	bench.hud.audio_save_timer.stop()
	var shop: Node = bench.shop
	var owned: Dictionary = shop.owned.duplicate()
	var job: Dictionary = bench.jobs.make_job(["dust"], "tech")
	shop.owned = {"air-blower": true, "electric-screwdriver": true}
	expect(not shop.missing_for(job).any(func(item): return "screwdriver" in item.to_lower()), "An electric screwdriver did not count as a screwdriver: %s" % [shop.missing_for(job)])
	shop.owned = {"air-blower": true}
	expect(shop.missing_for(job).has("Precision screwdriver"), "Without a screwdriver the job still had one: %s" % [shop.missing_for(job)])
	shop.owned = owned
	print("PASS: electric screwdriver and magnetic screw plate" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
