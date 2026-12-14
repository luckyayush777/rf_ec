extends SceneTree
## A new game's opening (`welcome`): the first customer is already walking a dusty card up the
## garden path, accepted for the player, who starts facing the hatch. The card needs only the
## starter blower and leaves the board alone; once it is clean the status line says how it goes
## back. It bills its fixed price, always tips the same day, the customer collects it smiling,
## and the notice points at the board's respray. A second welcome sends nothing.
## `-- --capture` writes the opening view and the happy collection.
const Jobs = preload("res://scripts/repair_jobs.gd")
var failures: Array[String] = []
func expect(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)
func _initialize() -> void: call_deferred("run")
func capturing() -> bool:
	return "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
func capture(name: String) -> void:
	if not capturing(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/" + name + ".png")
func wait_for(condition: Callable, seconds := 20.0) -> bool:
	var started := Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - started > seconds * 1000.0: return false
		await process_frame
	return true
## Neighbours walk at life pace only when a capture needs the moment; otherwise they hurry.
func hurry(bench: Node3D, quick: bool) -> void:
	bench.delivery_window.arrival_delay = 0.1 if quick else bench.delivery_window.ARRIVAL_DELAY

func watch_hatch(bench: Node3D, visitor: Node3D) -> void:
	var player = bench.camera_rig
	player.body.global_position = Vector3(28.0, -4.43, -7.0)
	player.update_camera()
	player.camera.look_at(visitor.global_position + Vector3(0, 6.5, 0))
	player.look_pitch = player.camera.rotation.x
	player.look_yaw = player.camera.rotation.y
	player.update_camera()

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.progression_enabled = true
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	# This flow drives the visit directly. Live clicks in the capture window must
	# not turn the camera or interact with the exit door during the same-day test.
	bench.set_process_unhandled_input(false)
	bench.hud.audio_save_timer.stop()
	var jobs: Node = bench.jobs
	var hatch: Node3D = bench.delivery_window
	var board: Array = jobs.offers.map(func(offer: Dictionary): return offer.id)
	expect(jobs.queue.is_empty(), "The shop opened with a card already on the bench")

	# The first customer is on the path with their card, and the player faces the hatch.
	hurry(bench, not capturing())
	bench.welcome()
	expect(bench.shop.owns("screwdriver") and bench.shop.owns("test-rig") and bench.testing_station.available and bench.shop.placed["test-station"] and bench.shop.expansions == 1 and bench.shop.purchases.is_empty(), "Starter equipment missing or charged")
	var job: Dictionary = jobs.active()
	expect(job.get("first", false) and not jobs.is_tech(job) and job.get("exterior_clean", false) and job.faults == ["dust"] and job.glued.is_empty() and
		job.quote == Jobs.FIRST_PRICE and job.fixed_price == Jobs.FIRST_PRICE and job.complaint in Jobs.FIRST_NOTES,
		"The first card was not a customer's fixed-price exterior clean: %s" % [job])
	expect(jobs.neighbourhood.home(job.home).size() > 0 and not job.get("person", {}).is_empty() and job.customer == job.person.name,
		"The first card did not come from a household member: %s" % [job])
	expect(jobs.missing_equipment(job).is_empty(), "The first card needed more than the starter blower: %s" % [jobs.missing_equipment(job)])
	expect(jobs.offers.map(func(offer: Dictionary): return offer.id) == board, "Welcoming the first customer changed the job board")
	expect(hatch.visitor_coming() and bench.delivery_box.location == "outside", "Nobody was walking the first card up the path")
	expect("first customer" in bench.hud.status_label.text and job.customer in bench.hud.status_label.text,
		"The status line did not greet the first customer: " + bench.hud.status_label.text)
	var camera: Camera3D = bench.camera_rig.camera
	var forward := -camera.global_basis.z
	var to_hatch: Vector3 = hatch.sill_transform().origin - camera.global_position
	forward.y = 0.0
	to_hatch.y = 0.0
	expect(forward.normalized().dot(to_hatch.normalized()) > 0.98, "The player did not start facing the hatch")
	bench.welcome()
	expect(jobs.queue.size() == 1 and jobs.active().id == job.id, "A second welcome sent another card")
	var stored: Dictionary = jobs.restored_job(jobs.stored_job(job))
	var child: Node3D = hatch.visitor.companion
	expect(child != null and child.pieces.SchoolKit.visible and child.person == stored.person.child,
		"The child was missing from the first visit or saved job")
	var homes = jobs.neighbourhood.get_script().new()
	homes.load_state(jobs.neighbourhood.save_state())
	expect(homes.home(job.home).get("parent", {}) == job.person, "The household forgot its family after loading")
	expect(stored.get("first", false) and stored.get("fixed_price", 0) == Jobs.FIRST_PRICE, "A saved first card lost its fixed price")
	if capturing():
		await create_timer(4.0).timeout
		await capture("first-customer-arrives")
		var eye := Camera3D.new()
		bench.add_child(eye)
		eye.global_position = Vector3(44, 1.5, -1)
		eye.look_at(hatch.visitor.global_position + Vector3(0, 4.5, 1.5))
		eye.fov = 43
		eye.make_current()
		bench.hud.visible = false
		await capture("family-path")
		bench.hud.visible = true
		camera.make_current()
		eye.queue_free()
	expect(await wait_for(func(): return hatch.visitor.state == "waiting"), "The family missed the ledge")
	if capturing():
		watch_hatch(bench, hatch.visitor)
		await create_timer(0.45).timeout
	expect(bench.hud.overlay.hatch_text() == "A family is at the hatch", "The family was mistaken for a courier")
	await capture("family-waiting")
	expect(await wait_for(func(): return hatch.visitor.state == "handing"), "The family never handed over the card")
	expect(child.bubble.visible and not hatch.visitor.bubble.visible, "The child didn't get a turn to speak")
	if capturing(): await create_timer(0.6).timeout
	await capture("family-handover")
	hurry(bench, true)

	# They hand it over; carried to the desk and opened, only the fan's outside is dusty.
	expect(await wait_for(func(): return bench.delivery_box.location == "sill" and not hatch.busy()), "The first card never reached the counter")
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
	jobs.unbox()
	expect(await wait_for(func(): return not jobs.busy, 8.0) and job.state == "bench", "The first card did not reach the bench")
	expect(jobs.problems() == ["dust"] and bench.first_return_hint() == "", "The first card arrived with %s, or already said to return it" % [jobs.problems()])
	var invoice: Dictionary = jobs.bill(job)
	expect(invoice.lines.size() == 1 and invoice.dollars == Jobs.FIRST_PRICE, "The first card's bill was %s" % [invoice.lines])
	# Clean, it says how it goes back: the computer's bench page.
	bench.debug_clean_gpu()
	await process_frame
	expect(jobs.problems().is_empty() and "My bench" in bench.hud.status_label.text and job.customer in bench.hud.status_label.text,
		"The clean first card did not say how to return it: " + bench.hud.status_label.text)

	# Returned: paid its price plus a tip, five stars, a smile, and the board's respray next.
	hurry(bench, not capturing())
	var result: Dictionary = await preload("res://tests/pay_customer.gd").settle(jobs, jobs.return_card())
	expect(result.get("paid", false) and result.stars == 5 and result.tip >= Jobs.MIN_TIP and result.amount == Jobs.FIRST_PRICE + result.tip,
		"The first card did not go back paid, tipped and five-star: %s" % [result])
	var respray: Array = jobs.offers.filter(func(offer: Dictionary): return jobs.is_respray(offer))
	expect(not respray.is_empty() and "First job done" in bench.hud.status_label.text and respray[0].customer in bench.hud.status_label.text,
		"The return did not point at the board's respray: " + bench.hud.status_label.text)
	var collector: Node3D = hatch.collector
	expect(hatch.collecting() and collector != null and collector.mood == "happy" and collector.person == job.person,
		"The first customer did not come back smiling for their card")
	expect(collector.companion != null and collector.companion.person == job.person.child, "A different child returned")
	expect(collector.state == "waiting", "The first customer never reached the ledge")
	await process_frame
	expect(collector.companion.player.current_animation == "wave", "The child didn't wave on a happy return")
	if capturing():
		await create_timer(0.4).timeout
		watch_hatch(bench, collector)
		await process_frame
		await capture("first-customer-happy")
		await create_timer(0.85).timeout
		await capture("family-smile")
		await create_timer(1.55).timeout
		await capture("family-thanks")
	# Later cards are ordinary again: no welcome on a shop that has served someone.
	bench.welcome()
	expect(jobs.queue.is_empty(), "A shop with a returned card welcomed a first customer again")

	if capturing():
		bench.build_view.open()
		await create_timer(0.65).timeout
		await capture("first-customer-layout")
	bench.queue_free()
	for frame in range(12): await process_frame
	print("PASS: a new game opens on its first customer walking a dusty card up the path, facing the hatch; it needs only the blower, says how to go back once clean, bills its fixed price with a sure tip, comes back to a smile and points at the respray" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
