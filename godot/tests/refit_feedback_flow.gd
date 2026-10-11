extends SceneTree
## Reattaching feedback: the fan cable clicks in and out; a heatsink or fan going back on snaps
## only when its work is really done (fresh, well-pressed paste; an oiled bearing) and thuds
## otherwise, judged from live state after the paste spreads; the debug reassembly stays quiet.
var failures: Array[String] = []
var verdicts: Array = []
func expect(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)
func _initialize() -> void: call_deferred("run")

## Refits the held (or next removed) assembly and returns the verdict it was given.
func refit(bench: Node3D, id: String, label: String) -> bool:
	var service: Node = bench.service
	var snap: AudioStreamPlayer = bench.refit_feedback.snap_audio
	var thud: AudioStreamPlayer = bench.inspection.set_down_audio
	snap.stop()
	thud.stop()
	var before := verdicts.size()
	expect(service.refit_assembly(), "%s: the refit was refused" % label)
	await service.motion.finished
	await process_frame
	if verdicts.size() != before + 1 or verdicts[-1][0] != id:
		expect(false, "%s: no single verdict for %s: %s" % [label, id, verdicts.slice(before)])
		return false
	var good: bool = verdicts[-1][1]
	expect(snap.playing == good and thud.playing == not good, "%s: judged %s but snap %s, thud %s" % [label, good, snap.playing, thud.playing])
	return good

func lift(bench: Node3D, id: String) -> void:
	expect(bench.service.lift_assembly(id), "Could not lift " + id)
	await bench.service.motion.finished

func run() -> void:
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.get_node("CameraRig").legacy_test_mode = true
	root.add_child(bench)
	await process_frame
	var service: Node = bench.service
	var paste: Node = bench.paste
	var bearing: Node = bench.bearing
	bench.refit_feedback.judged.connect(func(id: String, good: bool): verdicts.append([id, good]))
	# The fan cable: a lower click as the latch lets go, the full click once it is home again.
	expect(service.toggle_cable() and service.cable_audio.playing and service.cable_audio.pitch_scale < 0.9, "Unplugging the fan cable did not click")
	await service.motion.finished
	service.cable_audio.stop()
	expect(service.toggle_cable() and not service.cable_audio.playing, "The cable clicked before it was home")
	await service.motion.finished
	expect(service.cable_audio.playing and service.cable_audio.pitch_scale > 0.9 and service.cable_audio.bus == &"FanCable", "Plugging the fan cable in did not click")
	expect(service.debug_disassemble(), "Setup disassembly failed")
	await create_timer(0.1).timeout
	expect(paste.dried and bearing.dry, "The card did not start with dried paste and a dry bearing")
	# Heatsink straight back on over the old dried paste: no snap.
	expect(not await refit(bench, "cooler-assembly", "Old paste"), "The heatsink snapped back on over the old dried paste")
	# Old paste cleaned off but no fresh paste applied: still no snap.
	await lift(bench, "cooler-assembly")
	paste.set_fresh()
	for id in paste.faces:
		var bare := PackedFloat32Array()
		bare.resize(paste.N * paste.N)
		paste.faces[id].paste = bare
		paste.refresh(id)
	expect(not await refit(bench, "cooler-assembly", "Bare die"), "The heatsink snapped onto a bare die")
	# Cleaned and repasted: the snap.
	await lift(bench, "cooler-assembly")
	paste.set_fresh()
	expect(await refit(bench, "cooler-assembly", "Repasted"), "A clean repaste did not snap (contact %.2f)" % paste.quality)
	expect(paste.seated and paste.quality >= preload("res://scripts/repair_status.gd").GOOD_CONTACT, "The verdict ran before the paste spread")
	# A lift test and reseat of good paste still snaps.
	await lift(bench, "cooler-assembly")
	expect(await refit(bench, "cooler-assembly", "Reseated"), "Reseating good paste after a lift test did not snap")
	# The fan with its bearing still dry: no snap; serviced: the snap.
	expect(not await refit(bench, "fan-assembly", "Dry fan"), "The fan snapped on with a dry bearing")
	await lift(bench, "fan-assembly")
	bearing.set_oiled()
	expect(await refit(bench, "fan-assembly", "Oiled fan"), "The fan did not snap on with its bearing oiled")
	# The debug reassembly seats parts without a sound.
	await lift(bench, "fan-assembly")
	var before := verdicts.size()
	bench.refit_feedback.snap_audio.stop()
	bench.inspection.set_down_audio.stop()
	expect(service.debug_reassemble(), "Debug reassembly failed")
	await process_frame
	await process_frame
	expect(verdicts.size() == before and not bench.refit_feedback.snap_audio.playing and not bench.inspection.set_down_audio.playing,
		"The debug reassembly played seating feedback")
	# Muted, the snap stays silent.
	bench.refit_feedback.set_muted(true)
	bench.refit_feedback.play_snap()
	expect(not bench.refit_feedback.snap_audio.playing, "The muted snap played")
	bench.queue_free()
	for frame in range(5): await process_frame
	print("PASS: fan cable clicks, heatsink snaps only on a fresh well-pressed repaste (old or bare paste thuds), fan snaps only when oiled, debug reassembly quiet, mute" if failures.is_empty() else "FAIL: " + str(failures))
	quit(0 if failures.is_empty() else 1)
