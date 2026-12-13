extends SceneTree

const Save = preload("res://scripts/save_game.gd")
var failed := false
var bench: Node3D
var till: Control

func _initialize() -> void: call_deferred("run")

func expect(ok: bool, why: String) -> void:
	if not ok:
		push_error(why)
		failed = true

func capture(id: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/register-" + id + ".png")

func start(config: ConfigFile) -> void:
	bench = load("res://scenes/workbench.tscn").instantiate()
	bench.progression_enabled = true
	root.add_child(bench)
	bench.camera_rig.set_physics_process(false)
	bench.delivery_window.arrival_delay = 0.1
	till = bench.register
	Save.apply(bench, config)
	await process_frame

func ready_to_pay() -> bool:
	var deadline := Time.get_ticks_msec() + 8000
	while not bench.jobs.checkout_ready() and Time.get_ticks_msec() < deadline: await process_frame
	expect(bench.jobs.checkout_ready(), "No customer at register")
	return bench.jobs.checkout_ready()

func point_at(target: Vector3) -> Vector2:
	var rig = bench.camera_rig
	rig.body.global_position = Vector3(27.2, -4.43, target.z)
	rig.update_camera()
	rig.camera.look_at(target)
	rig.look_pitch = rig.camera.rotation.x
	rig.look_yaw = rig.camera.rotation.y
	rig.update_camera()
	return root.get_visible_rect().size * 0.5

func click(id: String, drag := 0.0) -> void:
	await process_frame
	if not till.keys.has(id):
		expect(false, "Missing register key " + id)
		return
	var pos: Vector2 = till.origin() + till.keys[id].get_center() * till.zoom()
	for down in [true, false]:
		var move := InputEventMouseMotion.new()
		move.position = pos
		move.global_position = pos
		move.button_mask = 0 if down else MOUSE_BUTTON_MASK_LEFT
		root.push_input(move, true)
		var button := InputEventMouseButton.new()
		button.position = pos
		button.global_position = pos
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		root.push_input(button, true)
		pos.x += drag * till.zoom()
	await process_frame

func run() -> void:
	for method in ["cash", "card"]:
		var config := ConfigFile.new()
		config.set_value("jobs", "card", {"source": "customer", "faults": ["dust"], "stage": "bench"})
		await start(config)
		var jobs: Node = bench.jobs
		var hatch: Node3D = bench.delivery_window
		bench.debug_clean_gpu()
		var before: int = jobs.balance
		var pending: Dictionary = jobs.return_card()
		expect(pending.get("pending", false) and jobs.balance == before and jobs.ledger.is_empty(), "PC credited a visit early")
		if failed: break
		var monitor: Node = bench.queue_monitor
		expect(jobs.bench_full() and "1/1" in bench.computer.tab_buttons.bench.text and "1/1" in monitor.footer.text,
			"Checkout freed the displayed bench slot before payment")
		var labels: Array = monitor.slots.find_children("*", "Label", true, false)
		expect(labels.any(func(item): return "PAYMENT DUE  $%d" % jobs.checkout.result.amount in item.text)
			and labels.any(func(item): return jobs.checkout.result.customer in item.text), "Missing checkout on queue monitor")
		jobs.checkout.method = method
		var due: int = jobs.checkout.result.amount
		jobs.checkout.tender = due + 16 if method == "cash" else 0
		jobs.checkout.incoming = jobs.bills_for(jobs.checkout.tender)
		expect(not jobs.register_action("confirm") and jobs.return_card().is_empty(), "Paid before arrival or rang up twice")
		if not await ready_to_pay(): break
		await create_timer(0.4).timeout
		if method == "cash" and "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
			monitor.viewport.get_texture().get_image().save_png("res://build/register-queue.png")
		expect(hatch.collector.state == "waiting" and not hatch.collector.ledge_open, "Customer took unpaid carton")
		var center := point_at(hatch.tender.global_position + Vector3.UP * 0.06)
		await create_timer(0.2).timeout
		await capture(method + "-counter")
		expect(bench.interaction_hit(center).get("action") == method, "Tender was not pickable")
		bench.activate(center)
		await process_frame
		expect(till.visible and jobs.checkout.taken and not hatch.tender.visible, "Could not take tender")
		if failed: break
		if method == "cash":
			await capture("deposit")
			expect(till.keys.has("note/2") and not till.keys.has("note/100"), "Wrong drawer slots")
			await click("note/2")
			expect(jobs.checkout.stored.is_empty(), "Bill went into the wrong slot")
			await click("note/20")
			var partial := ConfigFile.new()
			expect(partial.parse(Save.capture(bench).encode_to_text()) == OK, "Unreadable deposit save")
			var remaining: Array = jobs.checkout.incoming.duplicate()
			bench.queue_free()
			await process_frame
			await start(partial)
			jobs = bench.jobs
			hatch = bench.delivery_window
			if not await ready_to_pay(): break
			expect(jobs.checkout.stored == [20] and jobs.checkout.incoming == remaining, "Lost partial deposit")
			bench.activate(point_at(hatch.REGISTER_SPOT + Vector3.UP * 0.7))
			for note in remaining: await click("note/%d" % note)
			expect(jobs.checkout.stored == jobs.bills_for(due + 16), "Bills did not reach their slots")
			await click("note/2")
			expect(jobs.change_total() == 2, "The two-dollar slot didn't supply change")
			await click("clear")
			await click("note/20")
			await click("confirm")
			expect(jobs.balance == before and till.visible, "Overpaid change accepted")
			await click("undo")
			await click("note/10")
			await click("note/5")
			await create_timer(0.25).timeout
			await capture("change")
			await click("exit")
			# Round-trip the partial transaction through the real text save format.
			var saved := ConfigFile.new()
			expect(saved.parse(Save.capture(bench).encode_to_text()) == OK, "Could not read pending payment")
			bench.queue_free()
			await process_frame
			await start(saved)
			jobs = bench.jobs
			hatch = bench.delivery_window
			if not await ready_to_pay(): break
			expect(jobs.change_total() == 15 and not hatch.tender.visible, "Partial change lost on load")
			center = point_at(hatch.REGISTER_SPOT + Vector3.UP * 0.7)
			bench.activate(center)
			expect(till.visible, "Could not reopen the actual register")
			await click("note/1")
		else:
			await capture("swipe")
			await click("drag", 80)
			expect(not jobs.checkout.swiped, "Short swipe accepted")
			await click("drag", 300)
			expect(jobs.checkout.swiped and hatch.swipe_audio.playing, "No swipe sound")
			await click("digit/0")
			await click("confirm")
			expect(jobs.balance == before and till.visible, "Incorrect charge accepted")
			await click("clear")
			var first := str(due).left(1)
			await click("digit/" + first)
			var partial_charge := ConfigFile.new()
			expect(partial_charge.parse(Save.capture(bench).encode_to_text()) == OK, "Unreadable partial charge")
			bench.queue_free()
			await process_frame
			await start(partial_charge)
			jobs = bench.jobs
			hatch = bench.delivery_window
			if not await ready_to_pay(): break
			expect(jobs.checkout.swiped and jobs.checkout.digits == first and jobs.balance == before, "Lost partial card charge")
			bench.activate(point_at(hatch.REGISTER_SPOT + Vector3.UP * 0.7))
			for digit in str(due).substr(1): await click("digit/" + digit)
			await capture("reader")
		await click("confirm")
		expect(not till.visible and jobs.balance == before + due and jobs.ledger.size() == 1 and
			jobs.last_result.method == method and not jobs.register_action("confirm"), "Failed single settlement for " + method)
		expect(not jobs.bench_full() and "0/1" in bench.computer.tab_buttons.bench.text and "0/1" in bench.queue_monitor.footer.text,
			"Checkout did not release the displayed slot")
		var deadline := Time.get_ticks_msec() + 5000
		while hatch.collecting() and Time.get_ticks_msec() < deadline: await process_frame
		expect(not hatch.collecting(), "The collector never received the paid card")
		bench.queue_free()
		for frame in 12: await process_frame
	if not failed: print("PASS: customer cash, change, save/load, swipe, reader, exact charge, single payment and collection")
	quit(1 if failed else 0)
