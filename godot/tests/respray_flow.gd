extends SceneTree
## The early game's variety: tech jobs that need only their tools, the budget test rig (and the
## station bought over it as an upgrade where it stands), and a customer's respray: the spray
## can on its desk stand, refused on a fan still on the card, sprayed over the detached shroud
## in focus (speckled while thin, solid when done), then refitted, returned and billed with no
## diagnosis.
const Contract = preload("res://scripts/asset_contract.gd")
const Paint = preload("res://scripts/gpu_paint.gd")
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
func stand(bench: Node3D, at: Vector3, target: Vector3) -> void:
	bench.camera_rig.body.global_position = at
	bench.camera_rig.update_camera()
	bench.camera_rig.camera.look_at(target)
	bench.camera_rig.look_pitch = bench.camera_rig.camera.rotation.x
	bench.camera_rig.look_yaw = bench.camera_rig.camera.rotation.y
	bench.camera_rig.update_camera()
	await process_frame
func fetch_parcel(bench: Node3D) -> void:
	bench.delivery_window.arrival_delay = 0.1
	while bench.delivery_box.location != "sill": await process_frame
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
func settle(bench: Node3D) -> void:
	for step in range(80):
		await create_timer(0.05).timeout
		if not bench.jobs.busy and not bench.inspection.moving: return
func left_button(view: CanvasLayer, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = view.surface.size * 0.5
	if pressed: view.view_input(event)
	else: view._input(event)
## Stands in front of the bench aiming the crosshair at `part`, and clicks it once (a real press
## and release through first-person input).
func click_part(bench: Node3D, part: Node3D) -> void:
	var aim := box_of(part).get_center()
	await stand(bench, Vector3(aim.x - 0.6, -4.35, aim.z + 3.2), aim)
	bench.camera_rig.set_captured(true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = bench.get_viewport().get_visible_rect().size * 0.5
		bench.first_person_input(event)
		await process_frame
func box_of(node: Node3D) -> AABB:
	return node.global_transform * Contract.bounds_in(node)
func wait_for(condition: Callable, seconds := 2.0) -> bool:
	var started := Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec() - started > seconds * 1000.0: return false
		await process_frame
	return true

## Sweeps the spray over the part in focus from `direction`, a grid of aim points across its
## top and middle, as the pointer would at one frame per point.
func sweep(view: CanvasLayer, paint: Node, part: Node3D, direction: Vector3) -> void:
	view.direction = direction.normalized()
	view.zoom = 1.0
	view.update_camera()
	var bounds := box_of(part)
	for level in [bounds.end.y, bounds.get_center().y]:
		for x in range(18):
			for z in range(18):
				var point := Vector3(lerpf(bounds.position.x, bounds.end.x, x / 17.0), level, lerpf(bounds.position.z, bounds.end.z, z / 17.0))
				var hit: Dictionary = view.pick.surface_hit_at(view.camera.unproject_position(point), true)
				if hit.is_empty() or not view.contains_subject(hit.mesh): continue
				paint.spray_at(hit, (hit.point - view.camera.global_position).normalized(), 0.05, part)
				if paint.finished: return

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.progression_enabled = true
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	bench.hud.audio_save_timer.stop()
	var jobs: Node = bench.jobs
	var shop: Node = bench.shop
	var paint: Node = bench.paint
	var notices: Array[String] = []
	paint.notice.connect(func(text: String): notices.append(text))
	# The opening board: the blower-only clean, a tech's paste card and a customer's respray.
	var tech_paste: Dictionary = jobs.offers[1]
	var respray: Dictionary = jobs.offers[2]
	expect(jobs.offers[0].get("exterior_clean", false) and jobs.is_tech(tech_paste) and tech_paste.faults == ["paste"],
		"The board did not open with the starter clean and a tech's paste card")
	expect(jobs.is_respray(respray) and not jobs.is_tech(respray) and respray.quote == jobs.REPAINT_QUOTE and Paint.COLOURS.has(respray.paint) and
		respray.faults.is_empty() and respray.glued.is_empty() and respray.home != "", "The third request was not a household's respray: %s" % [respray])
	expect(Paint.FINISHES.has(respray.finish) and Paint.paint_label(respray.paint, respray.finish) in respray.complaint,
		"The respray note did not name its paint: " + respray.complaint)
	expect(jobs.missing_equipment(tech_paste) == ["Precision screwdriver", "Plastic spudger", "IPA cleaning kit", "Thermal paste syringe"],
		"A tech's paste card needed more than its tools: %s" % [jobs.missing_equipment(tech_paste)])
	expect(jobs.missing_equipment(respray) == ["Precision screwdriver", "Spray gun"], "The respray needed %s" % [jobs.missing_equipment(respray)])
	var customer: Dictionary = jobs.make_job(["dust"], "customer")
	# Glue is beside the point here (a CSI card would also need the glue tools).
	customer.glued = []
	var bench_need := "%s (or %s)" % [shop.CATALOG.get("test-rig").name, shop.CATALOG.get("test-station").name]
	expect(bench_need in jobs.missing_equipment(customer) and "Thermal camera" in jobs.missing_equipment(customer),
		"A customer's card did not need a test bench and the camera: %s" % [jobs.missing_equipment(customer)])
	# Rolled requests include resprays, never glued, each for a free household.
	var rolled := 0
	for roll in range(60):
		var job: Dictionary = jobs.make_job()
		if jobs.is_respray(job):
			rolled += 1
			expect(job.glued.is_empty() and job.quote == jobs.REPAINT_QUOTE and jobs.neighbourhood.home(job.home).size() > 0, "A rolled respray was %s" % [job])
	expect(rolled > 3 and rolled < 30, "Resprays were %d of 60 rolled requests" % rolled)
	expect(jobs.bill(respray).lines.all(func(line: Dictionary): return line.label != "Diagnosis"), "A respray billed a diagnosis")

	# The tools unlock the tech card and the respray; the customer still needs a bench.
	for id in ["screwdriver", "spudger", "ipa-wipe", "paste-syringe", "thermal-camera", "spray-gun", "heat-gun"]:
		expect(shop.purchase(id), "Could not buy " + id)
	expect(jobs.missing_equipment(tech_paste).is_empty() and jobs.missing_equipment(respray).is_empty(), "Tools did not unlock the tech card and the respray")
	expect(jobs.missing_equipment(customer) == [bench_need], "With every tool, a customer's card needed %s" % [jobs.missing_equipment(customer)])
	# The spray gun stands on its own cradle on the desk, clear of the heat gun's and the roll.
	var desk: MeshInstance3D = bench.get_node("RepairDesk/Tabletop")
	var gun: Node3D = bench.tools.tool_node("spray-gun")
	var spray_stand: Node3D = bench.tools.stands["spray-gun"]
	var stand_box := box_of(spray_stand)
	expect(spray_stand.is_visible_in_tree() and gun.is_visible_in_tree() and Contract.fits_table(stand_box, desk),
		"The spray gun stand was missing or off the desk")
	# Clear of everything else on the desk: the tray, the mat's card, the other stands.
	for obstacle in bench.placement_obstacles():
		if not obstacle.is_equal_approx(stand_box): expect(not stand_box.intersects(obstacle), "The spray gun stand overlapped %s on the desk" % obstacle)
	await bench.tools.move_lid(true)
	for id in bench.tools.ROLL_NODES:
		var tool: Node3D = bench.tools.tool_node(id)
		if tool.is_visible_in_tree(): expect(not stand_box.intersects(box_of(tool)), "The spray gun stand sat on the roll's %s" % id)
	await stand(bench, Vector3(21.5, -4.35, 0.5), Vector3(22.6, -0.2, -4.6))
	bench.refresh_ui()
	await capture("respray-stands")
	await bench.tools.move_lid(false)
	# One click on the gun's cup loads the next colour, one on its fluid knob swaps matte and gloss;
	# the paint band round the cup and the labels show what it holds.
	var cup: MeshInstance3D = gun.find_child("Cup", true, false)
	var band: MeshInstance3D = gun.find_child("PaintBand", true, false)
	var knob: MeshInstance3D = gun.find_child("FinishKnob", true, false)
	expect(cup != null and band != null and knob != null and gun.find_child("Trigger", true, false) != null and gun.find_child("AirCap", true, false) != null,
		"The spray gun model lacked its cup, paint band, knob, trigger or air cap")
	# It stands on the cradle's plinth, upright, with the cup on top.
	var gun_box := box_of(gun)
	expect(absf(gun_box.position.y - (spray_stand.global_position.y + bench.tools.PLINTH_TOP)) < 0.02 and box_of(cup).get_center().y > box_of(knob).get_center().y,
		"The spray gun did not stand on its plinth: %s" % gun_box)
	expect(paint.gun_colour == "red" and paint.gun_finish == "gloss" and Paint.COLOURS.keys() == ["red", "green", "blue", "white", "black"],
		"The gun did not start on gloss red with red, green, blue, white and black")
	var cup_rest := cup.transform
	var knob_rest := knob.transform
	var knob_middle := knob.global_transform * knob.get_aabb().get_center()
	expect(bench.picker.targets.any(func(target: Dictionary): return target.node == knob and target.action == "paint_finish" and target.active.call()),
		"The knob had no forgiving click target on its stand")
	await click_part(bench, cup)
	expect(paint.gun_colour == "green" and (band.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Color(Paint.COLOURS.green.color)) and
		(gun.find_child("ColourLabel", true, false) as Label3D).text == "GREEN", "Clicking the cup did not load green")
	expect(bench.tools.equipped_tool == "", "Clicking the cup picked the gun up")
	# The press answers: the paint shake on its own channel, a flash, and the cup sloshing.
	expect(paint.control_audio.bus == &"SprayGunControls" and paint.control_audio.stream == Paint.COLOUR_SOUND and (paint.control_audio.playing or paint.muted),
		"Clicking the cup made no paint shake on its channel")
	await create_timer(0.12).timeout
	expect(paint.controls.colour.flash > 0.0 and not cup.transform.is_equal_approx(cup_rest), "Clicking the cup did not flash it or slosh it")
	# Aimed at, the cup glows brightest and the knob glows too, so it is clear where to click.
	var cup_lit := func(): return paint.aimed_control == "colour" and cup.material_overlay != null and knob.material_overlay != null and paint.controls.colour.glow > paint.controls.finish.glow
	var lit: bool = await wait_for(cup_lit)
	expect(lit, "Aiming at the cup did not light the gun's controls: aimed %s, glow %.2f / %.2f" % [
		paint.aimed_control, paint.controls.colour.glow, paint.controls.finish.glow])
	await create_timer(Paint.SLOSH_TIME).timeout
	expect(cup.transform.is_equal_approx(cup_rest), "The cup did not settle back after sloshing")
	await click_part(bench, knob)
	expect(paint.gun_finish == "matte" and (gun.find_child("FinishLabel", true, false) as Label3D).text == "MATTE" and
		is_equal_approx((band.material_override as StandardMaterial3D).roughness, Paint.roughness("matte")), "Clicking the knob did not load matte")
	expect(paint.control_audio.stream == Paint.FINISH_SOUND and (paint.control_audio.playing or paint.muted), "Clicking the knob made no detent click")
	await create_timer(0.35).timeout
	expect(is_equal_approx(paint.knob_angle, Paint.KNOB_TURN) and not knob.transform.is_equal_approx(knob_rest) and
		(knob.global_transform * knob.get_aabb().get_center()).distance_to(knob_middle) < 0.001, "The knob did not turn a quarter turn to matte, in place")
	lit = await wait_for(func(): return paint.aimed_control == "finish" and paint.controls.finish.glow > paint.controls.colour.glow)
	expect(lit, "Aiming at the knob did not light it brightest: aimed %s, glow %.2f / %.2f" % [
		paint.aimed_control, paint.controls.finish.glow, paint.controls.colour.glow])
	await capture("respray-gun-matte-green")
	await click_part(bench, knob)
	await create_timer(0.35).timeout
	expect(paint.gun_finish == "gloss" and is_zero_approx(paint.knob_angle) and knob.transform.is_equal_approx(knob_rest), "A second knob click did not turn back to gloss")
	await capture("respray-gun-loaded")
	# Load the gun with the wrong colour (but the right finish), as an easy slip.
	var colours: Array = Paint.COLOURS.keys()
	var wrong: String = colours[(colours.find(respray.paint) + 1) % colours.size()]
	while paint.gun_colour != wrong: paint.cycle_colour()
	if paint.gun_finish != respray.finish: paint.toggle_finish()

	# The budget rig: stored, then placed, opens customers' cards; it stands on crates and its
	# monitor reads no sensors.
	expect(shop.purchase("test-rig") and shop.bench_tier() == "test-rig" and not shop.bench_placed(), "The budget rig was not bought into storage")
	expect(jobs.missing_equipment(customer) == ["Place Budget test rig"], "A stored rig asked for %s" % [jobs.missing_equipment(customer)])
	expect(shop.stored_ids() == ["test-station"] and shop.item_name("test-station") == "Budget test rig", "Storage did not hold the rig by name")
	expect(shop.place_near("test-station", shop.equipment["repair-desk"].global_position), "The budget rig could not be placed")
	expect(jobs.missing_equipment(customer).is_empty() and bench.testing_station.available, "The placed rig did not open customers' cards")
	var station: Node3D = shop.equipment["test-station"]
	var crates: Node3D = station.find_child("RigCrates", true, false)
	var leg: Node3D = station.find_child("desk-leg", true, false)
	expect(crates != null and crates.is_visible_in_tree() and not leg.is_visible_in_tree() and not bench.test_monitor.sensors,
		"The rig did not stand on crates with a plain monitor")
	var saved: Dictionary = shop.save_state()
	expect("test-rig" in saved.owned and saved.equipment.get("test-station", {}).get("placed", false), "A saved shop lost the placed rig")
	expect(not shop.purchase("test-rig"), "The rig could be bought twice")
	expect(bench.computer.previews.views.has("test-rig") and bench.computer.previews.views.has("test-station"), "The bench tiers had no product shots")
	var rig_spot: Vector2 = shop.room_rect(station).get_center()
	await stand(bench, Vector3(rig_spot.x + 1.0, -4.35, rig_spot.y + 9.0), Vector3(rig_spot.x, -1.5, rig_spot.y))
	await capture("respray-budget-rig")
	# The station upgrades the rig where it stands: legs back, the full readout, the same spot.
	var pose := station.global_transform
	expect(shop.purchase("test-station") and shop.bench_tier() == "test-station" and shop.bench_placed() and station.global_transform.is_equal_approx(pose),
		"The station did not upgrade the rig where it stood")
	expect(not crates.is_visible_in_tree() and leg.is_visible_in_tree() and bench.test_monitor.sensors and shop.item_name("test-station") == "GPU testing station",
		"The upgraded station kept the rig's crates or plain monitor")
	expect(not shop.purchase("test-rig") and jobs.missing_equipment(customer).is_empty(), "The rig could be bought over the station")
	await capture("respray-upgraded-station")

	# The respray arrives with its owner and has only the paint to do.
	await stand(bench, Vector3(17, -4.35, 1), bench.gpu.global_position)
	expect(jobs.accept(respray.id), "The respray could not be accepted")
	await fetch_parcel(bench)
	await jobs.unbox()
	await settle(bench)
	var housing: MeshInstance3D = bench.gpu.find_child("fan-housing", true, false)
	expect(jobs.active().id == respray.id and paint.wanted_colour == respray.paint and paint.wanted_finish == respray.finish and
		paint.coat_colour == "" and paint.progress() == 0.0, "The respray card did not arrive unpainted wanting %s" % Paint.paint_label(respray.paint, respray.finish))
	expect(housing.material_override is ShaderMaterial and jobs.problems() == ["paint"], "The shroud had no paint layer or other problems: %s" % [jobs.problems()])
	var rows := preload("res://scripts/repair_status.gd").rows(bench)
	expect(rows.any(func(row: Dictionary): return row.label == "Respray" and row.state == "fault"), "The status overlay had no respray row")
	await bench.tools.equip("spray-gun")
	expect(bench.tools.equipped_tool == "spray-gun" and bench.tools.focus_tool(), "The spray gun could not be taken as a focus tool")
	await create_timer(0.1).timeout
	await capture("respray-gun-held")
	await create_timer(0.4).timeout
	expect(cup.material_overlay == null and knob.material_overlay == null and not bench.picker.targets.any(func(target: Dictionary): return target.node == knob and target.active.call()),
		"The gun's controls still glowed or took clicks in hand")
	# On the card the gun refuses: overspray would coat the board.
	var view: CanvasLayer = bench.closeup
	view.show_view("service", bench.gpu)
	left_button(view, true)
	expect(not paint.spraying and "Take the fan off" in view.status.text, "The gun sprayed a fan still on the card: " + view.status.text)
	left_button(view, false)
	view.close()
	bench.debug_disassemble_gpu()
	var fan: Node3D = bench.asset_contract.objects["fan-assembly"]
	expect("fan-assembly" in bench.service.removed, "The fan did not come off")
	view.show_view("service", fan)
	await create_timer(0.1).timeout
	var colour_button: Button = view.paint_buttons[0]
	var finish_button: Button = view.paint_buttons[1]
	expect("RESPRAY" in view.status.text and Paint.paint_label(respray.paint, respray.finish) in view.status.text, "The fan's close-up did not say what to spray: " + view.status.text)
	expect(colour_button.is_visible_in_tree() and finish_button.is_visible_in_tree() and colour_button.text == "Colour: " + wrong.capitalize(),
		"The close-up had no colour and finish buttons for the gun in hand: %s %s %s" % [colour_button.is_visible_in_tree(), finish_button.is_visible_in_tree(), colour_button.text])
	# The wrong colour goes on first.
	left_button(view, true)
	expect(paint.spraying and paint.coat_colour == wrong, "The gun did not spray its %s onto the detached fan" % wrong)
	await create_timer(0.2).timeout
	expect(paint.hiss.bus == &"SprayPaint" and (paint.hiss.playing or paint.muted), "The trigger made no hiss on its channel")
	var up: Vector3 = fan.global_basis.y.normalized()
	sweep(view, paint, fan, up + Vector3(0, 0, 0.05))
	var half: float = paint.progress()
	expect(half > 0.2 and half < paint.DONE_AT and not paint.finished, "One pass from above coated %.2f of the shroud" % half)
	expect(bench.cleaning.puffs.visible, "Spraying raised no paint mist")
	# In hand, the gun turns its nozzle onto the pointer and sprays a cone of its paint at it.
	view.surface.warp_mouse(view.surface.size * Vector2(0.45, 0.45))
	await create_timer(0.2).timeout
	var gun_view: Node3D = view.spray_gun_view
	var nozzle: Vector3 = gun_view.gun.global_transform * gun_view.TIP
	expect(gun_view.visible and gun_view.cone.visible and gun_view.droplets.emitting and view.camera.is_position_in_frustum(nozzle) and
		gun_view.gun.global_basis.x.normalized().dot((gun_view.aim_point - nozzle).normalized()) > 0.99,
		"The gun in the focus view did not point its spray at the pointer")
	await capture("respray-first-pass")
	left_button(view, false)
	await create_timer(0.3).timeout
	expect(gun_view.visible and not gun_view.cone.visible and not gun_view.droplets.emitting, "The spray kept coming after the trigger was released")
	# A wet coat cannot be switched: the gun has to finish it first.
	colour_button.pressed.emit()
	left_button(view, true)
	expect(not paint.spraying and "still wet" in view.status.text, "The gun switched colour over a wet coat: " + view.status.text)
	left_button(view, false)
	while paint.gun_colour != wrong: colour_button.pressed.emit()
	left_button(view, true)
	spray_all_round(view, paint, fan, up)
	expect(paint.finished and not paint.satisfied() and paint.coat_colour == wrong and "paint" in jobs.problems(),
		"A full coat in the wrong colour counted as the respray")
	expect(view.status.text.contains("but they asked for"), "Finishing the wrong colour did not say so: " + view.status.text)
	left_button(view, false)
	await capture("respray-wrong-colour")
	# The right paint goes straight over the dry wrong coat, which becomes its base.
	while paint.gun_colour != respray.paint: colour_button.pressed.emit()
	if paint.gun_finish != respray.finish: finish_button.pressed.emit()
	left_button(view, true)
	var shroud_material: ShaderMaterial = housing.material_override
	expect(paint.spraying and paint.coat_colour == respray.paint and paint.progress() == 0.0 and
		(shroud_material.get_shader_parameter("base_color") as Color).is_equal_approx(Color(Paint.COLOURS[wrong].color)),
		"Spraying over the wrong coat did not start a new coat on top of it")
	spray_all_round(view, paint, fan, up)
	expect(paint.satisfied() and paint.progress() == 1.0 and not paint.spraying, "Sweeping all round did not finish the respray: %.3f" % paint.progress())
	expect(is_equal_approx(shroud_material.get_shader_parameter("paint_roughness"), Paint.roughness(respray.finish)), "The coat did not take the %s finish" % respray.finish)
	expect(notices.any(func(text: String): return "resprayed" in text), "Finishing gave no notice: %s" % [notices])
	expect(jobs.active().bom.quantity("spray-paint") > 0.0, "The paint used was not charged to the card")
	view.direction = (up + Vector3(0.3, 0, 0.4)).normalized()
	view.update_camera()
	await process_frame
	await capture("respray-done-focus")
	left_button(view, false)
	view.close()
	expect(not gun_view.visible, "The gun stayed in the closed focus view")
	await bench.tools.return_tool()
	expect(bench.tools.tool_location("spray-gun") == "stand" and not colour_button.is_visible_in_tree(), "The spray gun did not go back to its stand")
	bench.debug_reassemble_gpu()
	await create_timer(0.2).timeout
	expect(jobs.problems() == [], "A finished, refitted respray still had problems: %s" % [jobs.problems()])
	await stand(bench, Vector3(17, -4.35, 1), bench.gpu.global_position)
	await capture("respray-refitted")
	# Saved, the respray is done; the gun keeps its paint.
	var state: Dictionary = paint.save_state()
	expect(state == {"done": true, "gun": [respray.paint, respray.finish]}, "The finished respray saved as %s" % [state])
	# Returned: paid the bill (labour and paint, no diagnosis), and the household remembers.
	var invoice: Dictionary = jobs.bill(jobs.active())
	expect(invoice.lines.any(func(line: Dictionary): return line.label.begins_with("Spray paint")) and
		invoice.lines.all(func(line: Dictionary): return line.label != "Diagnosis"), "The respray bill was %s" % [invoice.lines])
	var result: Dictionary = await preload("res://tests/pay_customer.gd").settle(jobs, jobs.return_card())
	expect(result.get("paid", false) and result.amount == invoice.dollars + result.tip and result.stars >= 4 and result.feedback.begins_with("Looks brilliant!"),
		"The respray did not go back paid and happy: %s" % [result])
	var again: Dictionary = jobs.make_job([], "customer")
	again.home = respray.home
	expect("resprayed" in jobs.regular_text(again), "The household did not remember its respray: " + jobs.regular_text(again))
	# The next card keeps its brand plastic.
	jobs.apply_faults([])
	expect(housing.material_override == null and paint.satisfied() and paint.wanted_colour == "", "A plain card kept the paint layer")
	paint.load_state({"done": true, "gun": ["white", "matte"]})
	expect(housing.material_override == null and paint.coat_colour == "" and paint.gun_colour == "white" and paint.gun_finish == "matte",
		"Loading onto a plain card painted it or lost the gun's paint")
	paint.set_muted(true)
	expect(not paint.hiss.playing, "Muting left the hiss playing")
	bench.queue_free()
	for frame in range(10): await process_frame
	if failures.is_empty(): print("PASS: tech jobs need only tools, the budget rig and station upgrade, and a customer's respray in the paint they asked for")
	else: printerr("FAIL: ", failures)
	quit(0 if failures.is_empty() else 1)

## Sweeps from above and every side until the coat is done (or four rounds have gone by).
func spray_all_round(view: CanvasLayer, paint: Node, part: Node3D, up: Vector3) -> void:
	for pass_index in range(4):
		for side in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			if paint.finished: return
			sweep(view, paint, part, up * 0.8 + side)
