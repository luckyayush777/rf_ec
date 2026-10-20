extends SceneTree
## The first-person HUD overlay (hud_overlay.gd): the shop bar shows the money, the clock, the job
## on the bench, the board and who is at the hatch; the hands panel names what each hand holds
## with the keys that work on it; the prompt under the crosshair lists only what works on the
## aimed thing; returning a card shows a receipt and the money it made. The Escape menu keeps the
## full key list. `-- --capture` writes the hands panel and the receipt.
const RepairJobs = preload("res://scripts/repair_jobs.gd")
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
func wait_for(condition: Callable, seconds := 20.0) -> bool:
	var started := Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - started > seconds * 1000.0: return false
		await process_frame
	return true
func stand(bench: Node3D, at: Vector3, look_at: Vector3) -> void:
	bench.camera_rig.body.position = at
	bench.camera_rig.update_camera()
	bench.camera_rig.camera.look_at(look_at)
	await process_frame

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.job_flow = true
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	bench.camera_rig.set_captured(true)
	var hud: CanvasLayer = bench.hud
	var overlay: Control = hud.overlay
	var jobs: Node = bench.jobs
	expect(overlay != null and overlay.visible, "No HUD overlay in first-person play")
	if overlay == null:
		quit(1)
		return
	jobs.shop_minutes = jobs.OPENING_MINUTE + 60.0
	overlay.refresh()

	# The shop bar with an empty bench.
	expect(overlay.money.text == "$%d" % jobs.balance, "The bar shows %s, not the balance $%d" % [overlay.money.text, jobs.balance])
	expect(overlay.clock.text == "DAY 1  10:00", "The bar's clock reads %s" % overlay.clock.text)
	expect("No job" in overlay.job_label.text and "shop computer" in overlay.job_detail.text, "The empty bench did not point at the shop computer")
	expect(overlay.board.text.begins_with("Board: %d job" % jobs.offers.size()), "The board line reads \"%s\"" % overlay.board.text)
	expect(not overlay.hatch.visible, "The hatch line showed with nobody at the window")

	# The prompt lists only what works on the aimed thing; the key list lives in the Escape menu.
	expect(hud.interaction_hint == overlay.prompt, "The action prompt is not the overlay's")
	hud.update_reticle({"action": "parcel"}, bench.tools, bench.inspection, bench.service, true)
	expect(hud.interaction_hint.text == "[E] pick up the parcel", "The parcel prompt reads \"%s\"" % hud.interaction_hint.text)
	hud.update_reticle({}, bench.tools, bench.inspection, bench.service, true)
	expect(hud.interaction_hint.text == "", "Aiming at nothing still prompted \"%s\"" % hud.interaction_hint.text)
	expect(hud.menu_section_buttons.controls.get_parent().visible and "R  focus on the held part" in hud.controls_label.text,
		"The Escape menu has no Controls section")

	# A tech's card: number, faults, pay and due day; the trade slot while the parcel waits.
	var job: Dictionary = jobs.make_job(["dust"], "tech")
	jobs.offers[0] = job
	expect(jobs.accept(job.id), "The tech's job could not be accepted")
	overlay.refresh()
	expect(("#%d" % job.id) in overlay.job_label.text and RepairJobs.fault_labels(["dust"])[0] in overlay.job_label.text,
		"The job line reads \"%s\"" % overlay.job_label.text)
	expect(job.customer in overlay.job_detail.text and ("$%d" % job.pay) in overlay.job_detail.text and jobs.due_text(job) in overlay.job_detail.text,
		"The job detail reads \"%s\"" % overlay.job_detail.text)
	bench.delivery_window.arrival_delay = 0.1
	expect(await wait_for(func(): return bench.delivery_box.location == "sill" and not bench.delivery_window.busy()), "The parcel never reached the trade slot")
	overlay.refresh()
	expect(overlay.hatch.visible and "trade slot" in overlay.hatch.text, "The hatch line reads \"%s\"" % overlay.hatch.text)

	# Both hands on the parcel.
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	overlay.refresh()
	expect(overlay.hands.visible and overlay.left_item.text == "Parcel" and "[Q] put back" in overlay.left_keys.text,
		"Carrying the parcel showed %s / %s" % [overlay.left_item.text, overlay.left_keys.text])
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
	jobs.unbox()
	expect(await wait_for(func(): return not jobs.busy, 8.0) and jobs.active().get("state", "") == "bench", "The card did not reach the bench")
	overlay.refresh()
	expect(not overlay.hatch.visible, "The hatch line stayed up after the parcel came in")

	# The card in the left hand: Q puts it back while the tool hand is empty.
	await stand(bench, Vector3(-3, -4.35, 6), bench.gpu.global_position)
	bench.inspection.lift()
	await create_timer(0.6).timeout
	overlay.refresh()
	expect(overlay.left_item.text == "GPU" and "[R] focus" in overlay.left_keys.text and "[Q] put back" in overlay.left_keys.text,
		"Holding the card showed %s / %s" % [overlay.left_item.text, overlay.left_keys.text])
	expect(overlay.right_item.text == "Empty" and "[T] tool bag" in overlay.right_keys.text, "The empty tool hand showed %s" % overlay.right_item.text)
	bench.inspection.put_down()
	await create_timer(0.6).timeout

	# A tool in the right hand takes Q; the left hand no longer offers it.
	await stand(bench, Vector3(3, -4.35, 6), bench.gpu.global_position)
	await bench.tools.equip("air-blower")
	expect(bench.tools.equipped_tool == "air-blower", "The air blower could not be equipped")
	await stand(bench, Vector3(-3, -4.35, 6), bench.gpu.global_position)
	bench.inspection.lift()
	await create_timer(0.6).timeout
	overlay.refresh()
	expect(overlay.right_item.text == "Air blower" and "[Hold LMB] blow" in overlay.right_keys.text and "[Q] put away" in overlay.right_keys.text,
		"The blower hand showed %s / %s" % [overlay.right_item.text, overlay.right_keys.text])
	expect(overlay.left_item.text == "GPU" and not "[Q]" in overlay.left_keys.text, "Q was offered on both hands: %s" % overlay.left_keys.text)
	await capture("hud-hands")
	bench.inspection.put_down()
	await create_timer(0.6).timeout
	await bench.tools.return_tool()
	overlay.refresh()
	expect(overlay.right_item.text == "Empty", "The blower stayed in hand after Q")

	# The card goes back: a receipt and the money rising by the balance.
	bench.cleaning.celebrated = true
	var before: int = jobs.balance
	var result: Dictionary = jobs.return_card()
	expect(result.get("paid", false), "The cleaned card was not paid")
	overlay.refresh()
	expect(overlay.receipt.visible and overlay.stamp.text == "PAID" and overlay.total.text == "+$%d" % result.amount,
		"The receipt read %s %s" % [overlay.stamp.text, overlay.total.text])
	var receipt_lines: Array = overlay.lines.get_children().map(func(label): return label.text)
	expect("Posted pay" in receipt_lines and ("$%d" % (result.amount - result.tip)) in receipt_lines, "The receipt lines were %s" % [receipt_lines])
	expect("PASS Works" in overlay.verdict.text and "Tech rating" in overlay.verdict.text, "The receipt verdict reads \"%s\"" % overlay.verdict.text)
	expect(overlay.gain.visible and overlay.gain.text == "+$%d" % result.amount, "No +$ by the money")
	expect(jobs.balance == before + result.amount and overlay.money.text == "$%d" % jobs.balance, "The bar did not show the new balance")
	await create_timer(0.3).timeout
	await capture("hud-receipt")
	overlay.receipt_left = 0.1
	expect(await wait_for(func(): return not overlay.receipt.visible, 2.0), "The receipt never went away")

	# A customer's card going back still broken: NOT PAID, and their complaint.
	var customer: Dictionary = jobs.make_job(["dust"], "customer")
	jobs.offers[0] = customer
	expect(jobs.accept(customer.id), "The customer's job could not be accepted")
	overlay.refresh()
	expect("Diagnose" in overlay.job_label.text and ("quote $%d" % customer.quote) in overlay.job_detail.text, "The customer's job line reads \"%s\" / \"%s\"" % [overlay.job_label.text, overlay.job_detail.text])
	expect(overlay.hatch.visible and "walking up" in overlay.hatch.text, "The hatch line did not say the customer was coming: \"%s\"" % overlay.hatch.text)
	expect(await wait_for(func(): return bench.delivery_box.location == "sill" and not bench.delivery_window.busy()), "The customer's parcel never reached the hatch")
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
	jobs.unbox()
	expect(await wait_for(func(): return not jobs.busy, 8.0), "The customer's card did not reach the bench")
	result = jobs.return_card()
	expect(not result.is_empty() and not result.paid, "The dusty card was not returned unpaid: %s / %s" % [result, jobs.last_refusal])
	expect(overlay.receipt.visible and overlay.stamp.text == "NOT PAID" and overlay.total.text == "$0" and "FAIL Still faulty" in overlay.verdict.text,
		"The unpaid receipt read %s %s \"%s\"" % [overlay.stamp.text, overlay.total.text, overlay.verdict.text])

	bench.queue_free()
	for frame in range(12): await process_frame
	print("PASS: the HUD bar shows money, clock, the job, the board and the hatch; the hands panel names what each hand holds with its keys; the prompt lists only the aimed actions; a returned card shows a paid or unpaid receipt and the money rising" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
