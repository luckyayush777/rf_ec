extends SceneTree
## Customers collect their cards in person: returning a customer's card sends the same person
## who brought it back to the hatch, where the carton slides out onto the ledge and they say how
## they feel with a face to match. Households remember their visits and greet the shop as
## regulars. A tech's card comes in through the trade slot even during a collection; a
## customer's delivery accepted during one waits for the shutter.
## `-- --capture` writes the grumpy and happy collections.
const Visitor = preload("res://scripts/visitor.gd")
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
## Neighbours walk at life pace only when a capture needs the moment; otherwise they hurry.
func hurry(bench: Node3D, quick: bool) -> void:
	bench.delivery_window.arrival_delay = 0.1 if quick else bench.delivery_window.ARRIVAL_DELAY
func wait_for(condition: Callable, seconds := 20.0) -> bool:
	var started := Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - started > seconds * 1000.0: return false
		await process_frame
	return true
## A customer's card from accepting to the holder on the bench.
func bring_in(bench: Node3D, job: Dictionary) -> void:
	bench.jobs.offers[0] = job
	expect(bench.jobs.accept(job.id), "Job #%d could not be accepted" % job.id)
	await fetch(bench, job)
## An accepted card from the counter to the holder on the bench.
func fetch(bench: Node3D, job: Dictionary) -> void:
	hurry(bench, true)
	await wait_for(func(): return bench.delivery_box.location == "sill" and not bench.delivery_window.busy())
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
	bench.jobs.unbox()
	await wait_for(func(): return not bench.jobs.busy, 8.0)
	expect(bench.jobs.active().get("state", "") == "bench", "Job #%d's card did not reach the bench" % job.id)

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.job_flow = true
	root.add_child(bench)
	await process_frame
	var jobs: Node = bench.jobs
	var hatch: Node3D = bench.delivery_window
	jobs.shop_minutes = jobs.OPENING_MINUTE + 60.0
	bench.day_cycle.update()

	# An unfixed card goes back: the same person comes for it, grumpy, and says so.
	var job: Dictionary = jobs.make_job(["dust"], "customer")
	await bring_in(bench, job)
	var person: Dictionary = job.person
	var household: Dictionary = jobs.neighbourhood.home(job.home)
	hurry(bench, not capturing())
	var result: Dictionary = jobs.return_card()
	expect(not result.is_empty() and not result.paid, "The unfixed card was not returned unpaid")
	var collector: Node3D = hatch.collector
	expect(hatch.collecting() and collector != null and collector.mode == "collect", "Nobody came to collect the card")
	expect(collector.person == person, "Someone other than %s came to collect the card" % person.name)
	expect("coming to the hatch to collect" in bench.hud.status_label.text, "The return notice did not say they were coming")
	var carton: Node3D = hatch.carton
	expect(carton != null and carton.global_position.distance_to(hatch.counter_transform(hatch.CARTON_SHIFT).origin) < 0.01, "The carton was not waiting on the counter")
	expect(collector.visible and collector.mood == "grumpy" and collector.pieces.Face_neutral.visible, "The collector did not walk up neutral, to scowl at the ledge")
	expect(await wait_for(func(): return collector.state == "waiting"), "The collector never reached the ledge")
	expect(collector.pieces.Face_grumpy.visible and not collector.pieces.Face_neutral.visible, "The collector did not look grumpy at the ledge")
	expect(collector.bubble.visible and collector.bubble_label.text.begins_with("Hm.") and "still" in collector.bubble_label.text,
		"The collector did not complain (%s)" % collector.bubble_label.text)
	expect(hatch.bell_audio.playing, "The collector did not ring the bell")
	if capturing():
		await create_timer(0.4).timeout
		await stand(bench, Vector3(28.0, -4.43, -7.0), collector.global_position + Vector3(0, 6.5, 0))
		await capture("pickup-grumpy")
	expect(await wait_for(func(): return collector.collected), "The collector never took the carton")
	expect(collector.parcel == carton and hatch.pickup == "closing", "The carton was not in the collector's hands as the shutter came down")
	expect(await wait_for(func(): return not hatch.collecting()), "The shutter did not close after the collection")
	expect(is_zero_approx(hatch.opening), "The shutter stayed open after the collection")
	hurry(bench, true)
	var leaving: WeakRef = weakref(collector)
	expect(await wait_for(func(): return leaving.get_ref() == null), "The collector never left")
	expect(not is_instance_valid(carton), "The carton stayed behind after the collector left")

	# Regulars: the household remembers the visit, the board and the notice greet them, and the
	# next member they send says hello and looks different.
	expect(household.visits.size() == 1 and household.visits[0].name == person.first and not household.visits[0].fixed,
		"The household did not remember the visit: %s" % [household.visits])
	var again: Dictionary = jobs.make_job(["dust"], "customer")
	again.home = household.id
	again.customer = household.resident
	var greeting: String = jobs.regular_text(again)
	expect(greeting.begins_with(household.resident + " again") and person.first in greeting and "still broken" in greeting and "today" in greeting,
		"The regular was greeted as \"%s\"" % greeting)
	jobs.offers[0] = again
	bench.computer.tab = "board"
	bench.computer.refresh()
	var labels: Array = bench.computer.find_children("*", "Label", true, false).map(func(label): return label.text)
	expect(labels.any(func(text): return text.begins_with("REGULAR:") and person.first.to_upper() in text), "The job board did not mark the regular")
	await bring_in(bench, again)
	var second: Dictionary = again.person
	if person.has("child"):
		expect(second == person, "The returning parent or child changed appearance")
	else:
		expect(second.hair != person.hair and second.hair_colour != person.hair_colour, "The household sent someone with the same hair again")

	# A fixed card goes back: a happy face.
	bench.cleaning.celebrated = true
	hurry(bench, true)
	result = await preload("res://tests/pay_customer.gd").settle(jobs, jobs.return_card())
	expect(result.paid and result.stars >= 4, "The fixed card was not paid and rated well (%s stars)" % result.get("stars", 0))
	collector = hatch.collector
	expect(collector != null and collector.person == second and collector.mood == "happy", "The happy customer did not come to collect")
	var happy: WeakRef = weakref(collector)
	expect(await wait_for(func(): return not hatch.collecting() and happy.get_ref() == null), "The happy collection did not finish")
	var after: String = jobs.regular_text(again)
	expect("you fixed %s's clogged fan" % second.first in after, "The fixed visit was remembered as \"%s\"" % after)

	# A delighted customer comes empty-handed. A tech's card accepted meanwhile does not wait:
	# it comes in through the trade slot while the shutter is busy with the collection.
	hurry(bench, not capturing())
	var delighted: Dictionary = Visitor.roll_person(jobs.rng, "Okafor")
	expect(hatch.collect(delighted, "happy", "Works perfectly!", "Vsus"), "The happy collection did not start")
	collector = hatch.collector
	expect(collector.parcel == null, "The collector came carrying something")
	var tech: Dictionary = jobs.make_job(["dust"], "tech")
	jobs.offers[0] = tech
	expect(jobs.accept(tech.id), "The tech job could not be accepted during the collection")
	expect(hatch.state == "waiting" and hatch.busy() and not hatch.visitor_coming(), "The tech's parcel waited behind the collection (%s)" % hatch.state)
	expect(await wait_for(func(): return collector.state == "waiting"), "The happy customer never reached the ledge")
	expect(collector.pieces.Face_happy.visible and "Works perfectly" in collector.bubble_label.text, "The happy customer did not look happy and say so")
	if capturing():
		await create_timer(0.4).timeout
		await stand(bench, Vector3(28.0, -4.43, -7.0), collector.global_position + Vector3(0, 6.5, 0))
		await capture("pickup-happy")
	expect(await wait_for(func(): return bench.delivery_box.location == "sill"), "The tech's parcel never came through the trade slot")
	expect(bench.delivery_box.global_position.distance_to(hatch.slot_transform().origin) < 0.01, "The tech's parcel did not land inside the trade slot")
	# The hurried collector may already have gone by the time the parcel lands.
	expect(await wait_for(func(): return not hatch.collecting()), "The happy collection did not finish")
	# The tech's card goes back by courier: nobody comes to the hatch for it.
	await fetch(bench, tech)
	bench.cleaning.celebrated = true
	result = jobs.return_card()
	expect(result.paid and result.source == "tech" and not hatch.collecting(), "The tech's card did not go back by courier")

	# A customer's delivery accepted during a collection waits for the shutter, then follows.
	hurry(bench, true)
	expect(hatch.collect(Visitor.roll_person(jobs.rng, "Lin"), "neutral", "Thanks.", "Vsus"), "The second collection did not start")
	var waiting: Dictionary = jobs.make_job(["dust"], "customer")
	jobs.offers[0] = waiting
	expect(jobs.accept(waiting.id), "The customer job could not be accepted during the collection")
	expect(hatch.state == "queued" and hatch.busy() and hatch.visitor_coming(), "The customer's delivery did not wait behind the collection")
	expect(await wait_for(func(): return hatch.state != "queued"), "The customer's delivery never followed the collection")
	expect(not hatch.collecting() and hatch.state == "walking", "The customer set off before the collection was over (%s)" % hatch.state)
	expect(await wait_for(func(): return not hatch.busy() and bench.delivery_box.location == "sill"), "The customer's card never landed on the counter")
	expect(bench.delivery_box.global_position.distance_to(hatch.sill_transform().origin) < 0.01, "The customer's card did not come in through the hatch")

	bench.queue_free()
	for frame in range(12): await process_frame
	print("PASS: the same person collects their card, grumpy or happy to match the job, says so, takes the carton and leaves; regulars are remembered on the board and at the window and send someone new; a tech's card comes through the trade slot during a collection; a customer's delivery waits for the collection" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
