extends SceneTree
## Customers collect their cards in person: returning a customer's card sends the same person
## who brought it back to the hatch, where the carton slides out onto the ledge and they say how
## they feel with a face to match. Households remember their visits and greet the shop as
## regulars. A delighted customer hands in a gift first; clicking it on the counter puts it up on
## the thank-you board. A delivery accepted during a collection waits for the shutter.
## `-- --capture` writes the grumpy and happy collections, the gift on the counter and the board.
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
func click_at(bench: Node3D, at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		bench._unhandled_input(event)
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
	var wall: Node3D = bench.thanks_wall
	jobs.shop_minutes = jobs.OPENING_MINUTE + 60.0
	bench.day_cycle.update()
	expect(wall != null and wall.gifts.is_empty(), "The thank-you board was missing or not empty")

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
	expect(second.hair != person.hair and second.hair_colour != person.hair_colour, "The household sent someone with the same hair again")

	# A fixed card goes back: a happy face.
	bench.cleaning.celebrated = true
	hurry(bench, true)
	result = jobs.return_card()
	expect(result.paid and result.stars >= 4, "The fixed card was not paid and rated well (%s stars)" % result.get("stars", 0))
	collector = hatch.collector
	expect(collector != null and collector.person == second and collector.mood == "happy", "The happy customer did not come to collect")
	var happy: WeakRef = weakref(collector)
	expect(await wait_for(func(): return not hatch.collecting() and happy.get_ref() == null), "The happy collection did not finish")
	for leftover in hatch.find_children("GiftTray*", "", false, false): wall.pin(leftover)
	var after: String = jobs.regular_text(again)
	expect("you fixed %s's clogged fan" % second.first in after, "The fixed visit was remembered as \"%s\"" % after)

	# A delighted customer brings a gift; a delivery accepted meanwhile waits for the shutter.
	hurry(bench, not capturing())
	var giver: Dictionary = Visitor.roll_person(jobs.rng, "Okafor")
	expect(hatch.collect(giver, "happy", "Works perfectly! " + wall.line_for("drawing"), "Vsus", "drawing"), "The collection with a gift did not start")
	collector = hatch.collector
	var tray: Node3D = hatch.gift
	expect(tray != null and collector.parcel == tray, "The collector was not carrying the gift tray")
	var tech: Dictionary = jobs.make_job(["paste"], "tech")
	jobs.offers[0] = tech
	expect(jobs.accept(tech.id), "The tech job could not be accepted during the collection")
	expect(hatch.state == "queued" and hatch.busy() and not hatch.visitor_coming(), "The posted delivery did not wait behind the collection")
	expect(await wait_for(func(): return collector.state == "waiting"), "The gift bearer never reached the ledge")
	expect(collector.pieces.Face_happy.visible and "drew you something" in collector.bubble_label.text, "The gift bearer did not look happy and mention the gift")
	if capturing():
		await create_timer(0.4).timeout
		await stand(bench, Vector3(28.0, -4.43, -7.0), collector.global_position + Vector3(0, 6.5, 0))
		await capture("pickup-happy-gift")
	expect(await wait_for(func(): return tray.has_meta("action")), "The gift never came in onto the counter")
	expect(tray.global_position.distance_to(hatch.counter_transform(hatch.GIFT_SHIFT).origin) < 0.01 and tray.get_meta("action") == "gift",
		"The gift did not land on the counter ready to pin up")
	expect(hatch.state == "queued", "The posted delivery came in while the collection was under way")
	expect(await wait_for(func(): return collector.collected), "The gift bearer never took their carton")
	expect(await wait_for(func(): return hatch.state != "queued"), "The posted delivery never followed the collection")
	expect(hatch.state in ["waiting", "opening", "sliding", "closing"], "The posted delivery did not start after the collection (%s)" % hatch.state)

	# Click the gift on the counter: it goes up on the board.
	hurry(bench, true)
	expect(await wait_for(func(): return not hatch.busy() and bench.delivery_box.location == "sill"), "The posted card never landed on the counter")
	await stand(bench, Vector3(28.6, -4.43, -5.3), tray.global_position + Vector3(0, 0.2, 0))
	var aim: Vector2 = root.get_visible_rect().size * 0.5
	var hit: Dictionary = bench.interaction_hit(aim)
	expect(hit.get("action", "") == "gift", "The gift on the counter was not the aimed target (%s)" % hit.get("action", ""))
	await create_timer(0.15).timeout
	expect("thank-you board" in bench.hud.interaction_hint.text, "No prompt on the gift")
	# Re-aim: a rendered run's real mouse may have turned the view.
	await stand(bench, Vector3(28.6, -4.43, -5.3), tray.global_position + Vector3(0, 0.2, 0))
	# The happy customer before may have brought a gift of their own; count from what is up.
	var count: int = wall.gifts.size()
	var flats: int = wall.flat_count
	await click_at(bench, aim)
	await create_timer(0.7).timeout
	expect(wall.gifts.size() == count + 1 and not is_instance_valid(tray), "Clicking the gift did not put it up")
	var drawing: Node3D = wall.gifts.back()
	var slot: Vector2 = wall.FLAT_SLOTS[flats % wall.FLAT_SLOTS.size()]
	expect(drawing.get_parent() == wall and drawing.has_node("Sheet") and Vector2(drawing.position.x, drawing.position.y).distance_to(slot) < 0.3,
		"The drawing was not pinned to the board")
	expect("Okafor household's drawing" in bench.hud.status_label.text, "No notice for the pinned drawing")
	flats = wall.flat_count
	for kind in ["cookies", "card"]:
		var extra: Node3D = wall.make_gift(kind, giver)
		hatch.add_child(extra)
		extra.global_transform = hatch.counter_transform(hatch.GIFT_SHIFT)
		wall.receive(extra)
		wall.pin(extra)
	await create_timer(0.7).timeout
	expect(wall.gifts.size() == count + 3, "The board did not take the cookies and the card")
	var tin: Node3D = wall.gifts[count + 1]
	expect(is_equal_approx(tin.position.y, wall.SHELF_Y) and tin.has_node("Tin"), "The cookie tin was not stood on the shelf")
	var card: Node3D = wall.gifts[count + 2]
	slot = wall.FLAT_SLOTS[flats % wall.FLAT_SLOTS.size()]
	expect(Vector2(card.position.x, card.position.y).distance_to(slot) < 0.3, "The card was not pinned beside the drawing")
	# The board faces into the room from the front wall, inside it.
	var facing: Vector3 = wall.global_basis.z
	expect(facing.z < -0.99 and wall.global_position.z < bench.get_node("ShopInterior").find_child("EntranceDoor", true, false).global_position.z,
		"The thank-you board does not face into the room")
	await stand(bench, Vector3(wall.global_position.x, -4.43, wall.global_position.z - 10.0), wall.global_position + Vector3(0, -0.4, 0))
	await capture("thanks-board")

	bench.queue_free()
	for frame in range(12): await process_frame

	# In the compact starter workshop the board hangs on its front wall, right of the door.
	var starter = load("res://scenes/workbench.tscn").instantiate()
	starter.progression_enabled = true
	starter.job_flow = true
	root.add_child(starter)
	await process_frame
	var board: Node3D = starter.thanks_wall
	var front: float = preload("res://scripts/starter_shop.gd").ROOM.end.y
	expect(absf(board.global_position.z - front) < 0.1 and board.global_basis.z.z < -0.99, "The starter workshop's board was not on its front wall (z %.2f)" % board.global_position.z)
	var neighbour: Dictionary = Visitor.roll_person(starter.jobs.rng, "Lin")
	for kind in ["drawing", "card", "cookies"]:
		var present: Node3D = board.make_gift(kind, neighbour)
		starter.delivery_window.add_child(present)
		board.pin(present)
	await create_timer(0.7).timeout
	await stand(starter, Vector3(board.global_position.x - 2.0, -4.43, board.global_position.z - 10.0), board.global_position + Vector3(0, -0.4, 0))
	await capture("thanks-board-starter")
	starter.queue_free()
	for frame in range(12): await process_frame
	print("PASS: the same person collects their card, grumpy or happy to match the job, says so, takes the carton and leaves; regulars are remembered on the board and at the window and send someone new; a gift comes in on the counter and goes up on the thank-you board; a delivery waits for the collection" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
