extends "res://tests/repaste_flow.gd"

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	root.add_child(bench)
	await process_frame
	bench.camera_rig.set_physics_process(false)
	bench.camera_rig.body.position = Vector3(0, -4.35, 6.2)
	bench.camera_rig.update_camera()
	var view: CanvasLayer = bench.closeup
	var paste: Node = bench.paste
	expect(bench.service.debug_disassemble(), "Could not expose the paste")
	await bench.tools.equip("veil-drop")
	expect(await open_face(bench, bench.gpu, "gpu"), "Veil focus failed")
	var layer: MeshInstance3D = paste.faces.die.mesh
	press(view, view.camera.unproject_position(layer.global_position))
	expect(paste.reactions.is_empty(), "Veil bypassed hard paste")
	await switch_tool(bench, "wide-scraper")
	expect(await open_face(bench, bench.gpu, "gpu"), "Wide scraper focus failed")
	var at: Vector2 = view.camera.unproject_position(layer.global_position)
	var normal: Array = paste.brush(Vector2(14,14), 2.4)
	var wide: Array = paste.brush(Vector2(14,14), 2.4, paste.WIDE_FACTOR, Vector2.RIGHT)
	expect(wide.size() > normal.size() * 2, "The wide edge did not reach farther")
	hover(view, at)
	press(view, at)
	view.paste_under_pointer(0.1)
	view.place_work_tool(0.2)
	expect(view.blade_tilt.get_child(0).scale.z == 2.5 and paste.takes.glaze > 0, "Wide blade did not scrape")
	await capture("wide-scraper")
	paste.end()
	# Scrape both contact faces without spending time on repeated ray casts.
	for id in paste.faces:
		for y in range(0, paste.N + 1, 4):
			for x in range(0, paste.N + 1, 2):
				for pass_index in 5: paste.scrape(id, Vector2(x,y), 3.0, Vector2.RIGHT)
		paste.refresh(id)
	await switch_tool(bench, "veil-drop")
	for id in ["die", "heatsink"]:
		var subject: Node3D = bench.gpu if id == "die" else bench.asset_contract.objects["cooler-assembly"]
		expect(await open_face(bench, subject, "gpu" if id == "die" else "assembly"), "Veil could not reach " + id)
		at = view.camera.unproject_position(paste.faces[id].mesh.global_position)
		hover(view, at)
		paste.set_process(false)
		press(view, at)
		expect(paste.reactions.has(id) and not paste.working, "One click should launch a self-contained reaction")
		paste._process(0.14)
		view.show_precision_tool(0.1)
		expect(view.precision_view.drop.visible, "Veil drop was missing")
		await capture("veil-drop-" + id)
		paste._process(0.85)
		var snapshot: Dictionary = paste.save_state()
		paste.load_state(snapshot)
		expect(paste.reactions.has(id) and not paste.faces[id].clean, "Reaction did not survive save/load")
		hover(view, at + Vector2(200, -75))
		await process_frame
		await capture("veil-wave-" + id)
		paste._process(2.0)
		expect(paste.faces[id].clean and paste.residue(id) == 0 and paste.reactions.is_empty(), "One drop did not finish " + id)
		await capture("veil-clean-" + id)
		view.close()
		paste.set_process(true)
	await switch_tool(bench, "paste-syringe")
	expect(await open_face(bench, bench.gpu, "gpu"), "Clean die could not be repasted")
	hover(view, view.camera.unproject_position(layer.global_position))
	press(view, view.cleaning_pointer)
	view.paste_under_pointer(0.72)
	view.show_precision_tool(0.15)
	expect(view.camera.unproject_position(view.precision_view.tip).distance_to(view.cleaning_pointer) < 1.0, "Nozzle missed the bead")
	paste.end()
	await capture("syringe-nozzle")
	view.close()
	bench.queue_free()
	for frame in 12: await process_frame
	print("PASS: wide scraper and one-drop Veil on both contact faces" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
