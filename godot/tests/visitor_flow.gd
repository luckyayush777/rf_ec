extends SceneTree
## Customers drop their cards off in person: every accepted job rolls a different member of the
## household (build, name, hairdo, hair colour, beard), who comes in at the yard gate with the
## parcel in both hands, along the stepping stones, rings the bell and says what is wrong at the
## open shutter, hands the parcel over onto the ledge and leaves round the side of the shop.
## `-- --capture` writes a line-up of neighbours, the walk, the visitor at the ledge, the
## hand-over and the sad face to build/.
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
## Looks at a visitor from inside the shop, by the window.
func watch(bench: Node3D, visitor: Node3D, name: String) -> void:
	await stand(bench, Vector3(28.0, -4.43, -7.0), visitor.global_position + Vector3(0, 6.5, 0))
	await capture(name)
## A still shot from a camera of its own.
func photograph(bench: Node3D, at: Vector3, target: Vector3, fov: float, name: String) -> void:
	if not capturing(): return
	var eye := Camera3D.new()
	bench.add_child(eye)
	eye.global_position = at
	eye.look_at(target)
	eye.fov = fov
	eye.make_current()
	bench.hud.visible = false
	await create_timer(0.2).timeout
	await capture(name)
	bench.hud.visible = true
	bench.camera_rig.camera.make_current()
	eye.queue_free()

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.job_flow = true
	root.add_child(bench)
	await process_frame
	var jobs: Node = bench.jobs
	var box: Node3D = bench.delivery_box
	var hatch: Node3D = bench.delivery_window
	jobs.shop_minutes = jobs.OPENING_MINUTE + 120.0
	bench.day_cycle.update()
	expect(hatch.visitor == null and hatch.collector == null, "Someone was at the hatch before any job")

	# Rolling people: both builds, most hairdos and colours, never the last person's hairdo or
	# colour; names fit the build and carry the family name; only men get beards.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var builds := {}
	var styles := {}
	var colours := {}
	var beards := 0
	var repeats := 0
	var misnamed := 0
	var previous := {}
	for roll in range(80):
		var rolled: Dictionary = Visitor.roll_person(rng, "Varga", previous)
		if not previous.is_empty() and (rolled.hair == previous.hair or rolled.hair_colour == previous.hair_colour): repeats += 1
		if not (rolled.first in Visitor.NAMES[rolled.gender] + Visitor.NAMES.either) or rolled.name != rolled.first + " Varga": misnamed += 1
		if rolled.beard:
			beards += 1
			expect(rolled.gender == "man", "A woman was rolled with a beard")
		builds[rolled.gender] = true
		styles[rolled.hair] = true
		colours[rolled.hair_colour] = true
		previous = rolled
	expect(builds.size() == 2 and styles.size() >= 8 and colours.size() >= 9 and beards > 0,
		"People were not varied: %d builds, %d hairdos, %d colours, %d beards" % [builds.size(), styles.size(), colours.size(), beards])
	expect(repeats == 0 and misnamed == 0, "%d people repeated the last hairdo or colour; %d had names that did not fit" % [repeats, misnamed])

	# Dressing: exactly one body, hairdo and face; lashes on women, a beard only when rolled.
	var probe: Node3D = hatch.spawn("Probe")
	for animation in Visitor.LOOPS + ["hand_over", "take_back"]:
		expect(probe.player.has_animation(animation), "The visitor has no %s animation" % animation)
	for id in ["Skin", "Lid", "Hair", "Shirt", "Pants", "Shoes", "Eye", "Mouth"]:
		expect(probe.looks.has(id) and bench.scenery.materials.has(probe.looks[id]), "The visitor's %s is not lit by the day cycle" % id)
	var someone := {"gender": "woman", "first": "Elena", "name": "Elena Varga", "family": "Varga", "hair": "bob", "hair_colour": "b5562a",
		"beard": false, "skin": "c68b65", "shirt": "5f8a6a", "pants": "3d4352", "shoes": "2b2724"}
	probe.dress(someone)
	probe.set_mood("happy")
	var shown: Array = probe.pieces.keys().filter(func(id): return probe.pieces[id].visible)
	shown.sort()
	expect(shown == ["Body_F", "Face_happy", "Hair_bob", "Head", "Lashes"], "Elena was dressed in %s" % [shown])
	expect(probe.looks.Hair.get_shader_parameter("tint").is_equal_approx(Color("b5562a")), "Elena's hair was the wrong colour")
	probe.player.play("idle_upright")
	probe.player.advance(0.1)
	probe.perform(probe.blink_at, Vector2.ZERO, false)
	var eye: int = probe.bones["eye.L"]
	expect(probe.skeleton.get_bone_pose_scale(eye).y < 0.12, "The visitor never closed their eyes")
	probe.set_mood("grumpy")
	probe.player.advance(0.32)
	probe.perform(0.32, Vector2.RIGHT, false)
	expect(probe.skeleton.get_bone_pose_scale(eye).y > 0.6 and probe.expression.z < 0,
		"The eyes stayed shut or the smile didn't turn into a frown")
	someone.merge({"gender": "man", "hair": "curly", "beard": true}, true)
	probe.dress(someone)
	shown = probe.pieces.keys().filter(func(id): return probe.pieces[id].visible)
	expect("Beard" in shown and "Body_M" in shown and not "Lashes" in shown and "Hair_curly" in shown, "A bearded man was dressed in %s" % [shown])
	var lit: int = bench.scenery.materials.size()
	var own: int = probe.looks.size()
	probe.free()
	expect(bench.scenery.materials.size() == lit - own, "A gone visitor's materials stayed with the day cycle")

	# A line-up of neighbours on the lawn, as seen through the open hatch and up close.
	if capturing():
		var lineup: Array[Node3D] = []
		var moods := ["happy", "neutral", "sad", "grumpy", "happy", "neutral"]
		var last := {}
		for index in range(6):
			var neighbour: Node3D = hatch.spawn("Neighbour")
			last = Visitor.roll_person(rng, "Lin", last)
			neighbour.dress(last)
			neighbour.set_mood(moods[index])
			neighbour.visible = true
			neighbour.global_position = Vector3(47.0, Visitor.GROUND_Y, -12.0 + index * 2.0)
			neighbour.rotation.y = -PI * 0.5
			neighbour.player.play("idle_upright")
			neighbour.player.advance(0.4 * index)
			neighbour.perform(0.0, Vector2.ZERO, false)
			lineup.append(neighbour)
		hatch.set_opening(1.0)
		await stand(bench, Vector3(27.0, -4.43, -7.0), Vector3(47.0, 1.0, -7.0))
		await capture("visitor-lineup")
		await photograph(bench, Vector3(39.5, 3.6, -7.0), Vector3(47.0, 2.8, -7.0), 62.0, "visitor-lineup-close")
		hatch.set_opening(0.0)
		for neighbour in lineup: neighbour.free()

	# A customer's card: a random member of the household sets off from the lane with it.
	var job: Dictionary = jobs.make_job(["dust"], "customer")
	expect(job.source == "customer" and job.get("home", "") != "", "No customer household was free for the test job")
	var household: Dictionary = jobs.neighbourhood.home(job.home)
	expect(job.customer == household.resident and household.resident == household.family + " household", "The board did not name the household")
	jobs.offers[0] = job
	expect(jobs.accept(job.id), "The customer's job could not be accepted")
	var person: Dictionary = job.get("person", {})
	expect(not person.is_empty() and person.family == household.family and job.customer == person.name, "Accepting did not roll who brings the card")
	var visitor: Node3D = hatch.visitor
	expect(hatch.state == "walking" and hatch.busy() and hatch.visitor_coming() and visitor != null, "The customer did not set off for the hatch")
	expect(visitor.person == person and visitor.mood == "sad" and visitor.pieces.Face_sad.visible, "The visitor was not the sad customer rolled for the job")
	expect(visitor.visible and visitor.global_position.x > 75.0, "The customer did not come in at the yard gate")
	expect(box.visible and box.location == "outside" and box.get_meta("action") == "", "The parcel was not in the customer's hands, out of reach")
	await process_frame
	bench.refresh_ui()
	bench.hud.overlay.refresh()
	expect("walking up" in bench.hud.overlay.hatch.text and job.customer in bench.hud.overlay.hatch.text, "The ticket did not show who was on the way")

	# Walking the path: the parcel stays in their hands and their feet take real strides.
	var feet := [visitor.skeleton.find_bone("foot.L"), visitor.skeleton.find_bone("foot.R")]
	var widest := 0.0
	var lowest := 100.0
	var held := true
	var started := Time.get_ticks_msec()
	var photographed := false
	while hatch.state == "walking":
		await process_frame
		var pose: Transform3D = visitor.skeleton.global_transform
		var ankles: Array = feet.map(func(bone): return pose * visitor.skeleton.get_bone_global_pose(bone).origin)
		widest = maxf(widest, Vector2(ankles[0].x, ankles[0].z).distance_to(Vector2(ankles[1].x, ankles[1].z)))
		lowest = minf(lowest, minf(ankles[0].y, ankles[1].y) - visitor.GROUND_Y)
		var hands: Vector3 = pose * visitor.skeleton.get_bone_global_pose(visitor.carry_bone).origin
		held = held and box.global_position.distance_to(hands) < 0.01 and box.global_position.y > visitor.GROUND_Y + 4.0
		if not photographed and visitor.global_position.x < 62.0:
			photographed = true
			await watch(bench, visitor, "visitor-walking")
		if Time.get_ticks_msec() - started > 30000: break
	var walked := (Time.get_ticks_msec() - started) / 1000.0
	var expected: float = visitor.route.get_baked_length() / visitor.WALK_SPEED
	expect(walked > expected * 0.8 and walked < expected * 1.5 + 1.0, "The walk took %.1f s, expected about %.1f s" % [walked, expected])
	expect(held, "The parcel slipped out of the customer's hands on the way")
	expect(widest > 0.4 * visitor.METRE, "The customer's feet never strode apart (%.2f)" % widest)
	expect(lowest > 0.05 and lowest < 0.6, "The customer's ankles were %.2f off the ground" % lowest)
	var spot := Vector2(visitor.global_position.x, visitor.global_position.z)
	expect(spot.distance_to(visitor.STAND) < 0.05, "The customer stopped short of the ledge at %s" % spot)

	# At the open shutter they ring the bell and say what is wrong, then hand the parcel over.
	expect(is_equal_approx(hatch.opening, 1.0) and hatch.audio.stream == hatch.SHUTTER_OPEN, "The shutter was not up for the customer")
	expect(hatch.state == "handing" and visitor.state == "waiting" and box.location == "outside", "The customer did not stop at the ledge with the parcel")
	expect(hatch.bell_audio.playing and hatch.bell_audio.bus == &"CounterBell", "The customer did not ring the counter bell")
	var bell: AudioStreamWAV = hatch.BELL
	expect(bell.loop_mode == AudioStreamWAV.LOOP_DISABLED and bell.get_length() > 1.0 and bell.get_length() < 2.5, "The bell recording loops or is the wrong length")
	expect(visitor.bubble.visible and visitor.bubble_label.text == Jobs.speech(job.complaint), "The customer did not say their note (%s)" % visitor.bubble_label.text)
	await create_timer(0.4).timeout
	await watch(bench, visitor, "visitor-at-ledge")
	while visitor.state == "waiting": await process_frame
	expect(visitor.state == "handing", "The customer did not hand the parcel over")
	expect(is_equal_approx(wrapf(visitor.rotation.y + PI * 0.5, -PI, PI), 0.0), "The customer did not face the hatch")
	await create_timer(0.9).timeout
	await watch(bench, visitor, "visitor-hand-over")
	while hatch.state == "handing": await process_frame
	expect(box.global_position.distance_to(hatch.ledge_transform().origin) < 0.6, "The customer let go of the parcel away from the ledge (%.2f off)" % box.global_position.distance_to(hatch.ledge_transform().origin))
	expect(hatch.state == "sliding", "The parcel did not slide in from the ledge")
	var face: Vector3 = visitor.global_position + Vector3(0, 7.9, 0)
	await photograph(bench, face + Vector3(-3.4, -0.2, 0.25), face, 40.0, "visitor-face")
	while hatch.busy(): await process_frame
	expect(box.location == "sill" and box.get_meta("action") == "parcel", "The customer's parcel did not land on the hatch counter")
	expect(box.global_position.distance_to(hatch.sill_transform().origin) < 0.01, "The customer's parcel was not on the counter")
	expect(is_instance_valid(visitor) and visitor.walking() and not hatch.visitor_coming(), "The customer did not stay to leave after the shutter closed")
	expect(not visitor.bubble.visible or visitor.state in ["waiting", "handing", "lingering"], "The bubble stayed up as they left")

	# Off round the side of the shop, then gone.
	hatch.arrival_delay = 0.1
	var leaving := Time.get_ticks_msec()
	var furthest := -100.0
	while is_instance_valid(visitor) and Time.get_ticks_msec() - leaving < 10000:
		furthest = maxf(furthest, visitor.global_position.z)
		await process_frame
	expect(not is_instance_valid(visitor), "The customer never left")
	expect(furthest > 20.0, "The customer did not leave round the side of the shop (reached z %.1f)" % furthest)
	expect(box.location == "sill", "The customer took the parcel back with them")

	bench.queue_free()
	for frame in range(12): await process_frame
	print("PASS: varied random people per job, kit dressing and lighting, the customer walks the parcel up in both hands with real strides, rings the bell, says their note, hands it over at the open shutter, it lands on the counter, and they leave round the side" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
