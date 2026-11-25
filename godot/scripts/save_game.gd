extends RefCounted
## Saved games and scenarios. A save is a ConfigFile (Godot's text format: readable, and it keeps
## types such as typed arrays and transforms) with one section per owner: [meta], [jobs],
## [neighbourhood], [techs], [shop], [bench] (the card on the bench) and [player]. Each owner
## writes and reads its own section (`save_state` / `load_state`).
## Loading never edits a running game: the workbench scene is reloaded fresh and the save applied
## over it (`boot`), so any key a save leaves out keeps a new game's value. That is what keeps old
## saves loading as the game grows, and what makes a scenario a short file of only what differs
## from a fresh start (see `scenarios/`). Saves keep the shop exactly; the card keeps its
## coarse repair state: parts off and where they lie, screws in the tray, the cable, which parts
## are dust-free, the paste cell by cell, the bearing's shaft and oil, the glue still on and
## whether a respray is done. Dust patterns, half-done strokes, softened glue, a half-sprayed
## shroud and an opened fan reset to the start of that step; tools go back in the roll and a held or tested card back in its holder.
const Jobs = preload("res://scripts/repair_jobs.gd")
## The format this build writes. Bump it and add an `upgrade` step whenever a saved key is
## renamed, moved or changes meaning; new keys need none.
const VERSION := 1
const SCENARIO_DIR := "res://scenarios/"
const QUICKSAVE := "quicksave"
const AUTOSAVE := "autosave"
## Root metadata carrying a load across the scene reload.
const LOAD_META := &"bench_load"
const BOOTED_META := &"bench_booted"
## Where slots are written; tests point it elsewhere so they never touch the developer's saves.
static var save_dir := "user://saves/"

static func slot_path(slot: String) -> String:
	return save_dir.path_join(slot + ".cfg")

## Writes the running game to `slot`. Refused mid-motion (a lift, a screw turn, unboxing, the
## end-of-day fade), so nothing is saved half-animated.
static func save_slot(bench: Node3D, slot: String, label := "") -> String:
	if not bench.settled(): return "Finish what is moving first, then save."
	var config := capture(bench, label)
	DirAccess.make_dir_recursive_absolute(save_dir)
	var error := config.save(slot_path(slot))
	return "" if error == OK else "Could not write %s (error %d)." % [slot_path(slot), error]

static func capture(bench: Node3D, label := "") -> ConfigFile:
	var jobs: Node = bench.jobs
	var config := ConfigFile.new()
	config.set_value("meta", "version", VERSION)
	config.set_value("meta", "label", label)
	config.set_value("meta", "saved_at", Time.get_datetime_string_from_system(false, true))
	config.set_value("meta", "clock", Jobs.clock_text(jobs.shop_minutes))
	write(config, "jobs", jobs.save_state())
	write(config, "neighbourhood", jobs.neighbourhood.save_state())
	write(config, "techs", jobs.techs.save_state())
	if bench.shop != null: write(config, "shop", bench.shop.save_state())
	if jobs.active().get("state", "") == "bench":
		var desk: Node3D = bench.get_node("RepairDesk")
		write(config, "bench", {"service": bench.service.save_state(desk), "dust": bench.cleaning.save_state(),
			"paste": bench.paste.save_state(), "bearing": bench.bearing.save_state(), "glue": bench.glue.save_state(),
			"paint": bench.paint.save_state(), "connector": bench.connector.state})
	var rig: Node = bench.camera_rig
	if rig.body != null:
		write(config, "player", {"position": rig.body.global_position, "yaw": rig.look_yaw, "pitch": rig.look_pitch})
	return config

static func write(config: ConfigFile, name: String, values: Dictionary) -> void:
	for key in values: config.set_value(name, key, values[key])

static func section(config: ConfigFile, name: String) -> Dictionary:
	var values := {}
	if config.has_section(name):
		for key in config.get_section_keys(name): values[key] = config.get_value(name, key)
	return values

## Reads a save or scenario: {config} or {error}. Files holding objects are refused, since
## Godot's text format could otherwise create them.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"error": "No save at %s." % path}
	var text := FileAccess.get_file_as_string(path)
	if "Object(" in text or "Resource(" in text: return {"error": "%s holds objects; saves are plain data." % path}
	var config := ConfigFile.new()
	if config.parse(text) != OK: return {"error": "%s is not a readable save." % path}
	var problem := migrate(config)
	return {"error": problem} if problem != "" else {"config": config}

## Brings an older save up to VERSION; a file without a version is taken as current (scenarios
## may leave it out). A save from a newer build is refused rather than half-loaded.
static func migrate(config: ConfigFile) -> String:
	var version: int = config.get_value("meta", "version", VERSION)
	if version > VERSION: return "This save is from a newer build (format %d; this build reads up to %d)." % [version, VERSION]
	while version < VERSION:
		upgrade(config, version)
		version += 1
	config.set_value("meta", "version", VERSION)
	return ""

## One format step, `from` to `from + 1`. There are none yet: format 1 is the first.
static func upgrade(_config: ConfigFile, from: int) -> void:
	push_warning("Save format %d has no upgrade step." % from)

## Applies a save over a fresh progression workbench (just configured, nothing played). Order
## matters: ownership and floor first, then the jobs (after the neighbourhood and techs, whose
## slots the board counts), then the card at the desk's authored spot, then the layout, which
## carries the desk's riders, and last the card's repair state relative to the moved desk.
static func apply(bench: Node3D, config: ConfigFile) -> void:
	var jobs: Node = bench.jobs
	jobs.neighbourhood.load_state(section(config, "neighbourhood"))
	jobs.techs.load_state(section(config, "techs"))
	var shop_data := section(config, "shop")
	if bench.shop != null: bench.shop.load_state(shop_data)
	jobs.load_state(section(config, "jobs"))
	set_up_card(bench)
	if bench.shop != null: bench.shop.load_layout(shop_data.get("equipment", {}))
	var job: Dictionary = jobs.active()
	if job.get("state", "") == "bench":
		var card := section(config, "bench")
		if not card.is_empty():
			bench.service.load_state(card.get("service", {}), bench.get_node("RepairDesk"))
			bench.paste.load_state(card.get("paste", {}))
			bench.bearing.load_state(card.get("bearing", {}))
			bench.cleaning.load_state(card.get("dust", {}))
			bench.glue.load_state(card.get("glue", {}))
			bench.paint.load_state(card.get("paint", {}))
			if card.get("connector", "ok") in bench.connector.STATES: bench.connector.set_state(card.get("connector", "ok"))
		bench.park_delivery_box()
	var player := section(config, "player")
	var rig: Node = bench.camera_rig
	if rig.body != null and player.get("position") is Vector3:
		rig.body.global_position = player.position
		rig.body.velocity = Vector3.ZERO
		rig.look_yaw = player.get("yaw", rig.look_yaw)
		rig.look_pitch = player.get("pitch", rig.look_pitch)
		rig.update_camera()
	if bench.day_cycle != null:
		bench.day_cycle.last_minute = -1.0
		bench.day_cycle.update()
	jobs.changed.emit()
	bench.refresh_ui()

## The accepted card as it stood: a boxed card waits in its box on the desk (wherever it was on
## its way in); an unboxed one sits in the holder with its faults laid out and the opened box
## beside it. Laying out the faults does not use up the dust RNG the save restored.
static func set_up_card(bench: Node3D) -> void:
	var jobs: Node = bench.jobs
	var job: Dictionary = jobs.active()
	if job.is_empty(): return
	var box: Node3D = bench.delivery_box
	jobs.pack(job, false)
	box.global_transform = Transform3D(Basis.IDENTITY, bench.parcel_spot)
	box.rest = box.transform
	if job.state != "bench": return
	var dust_rng: RandomNumberGenerator = bench.cleaning.dust_rng
	var dust_state := dust_rng.state
	bench.gpu_style.apply_brand(job.brand)
	jobs.apply_faults(job.faults, job.get("exterior_clean", false), job.get("glued", []), job.get("paint", ""), job.get("finish", "gloss"), jobs.dusty_parts(job))
	dust_rng.state = dust_state
	bench.gpu.transform = bench.inspection.home
	bench.gpu.visible = true
	box.open_now()

## Product play's start: a load carried across `request_load`'s reload, else on first launch
## `-- --load=<slot>` or `-- --scenario=<name>`. Returns the status line to show, or "".
static func boot(bench: Node3D) -> String:
	var root: Window = bench.get_tree().root
	var path: String = root.get_meta(LOAD_META, "")
	root.remove_meta(LOAD_META)
	if path == "" and not root.has_meta(BOOTED_META):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--load="): path = slot_path(arg.get_slice("=", 1))
			if arg.begins_with("--scenario="): path = SCENARIO_DIR.path_join(arg.get_slice("=", 1) + ".cfg")
	root.set_meta(BOOTED_META, true)
	if path == "": return ""
	var result := read(path)
	if result.has("error"): return "Could not load: " + result.error
	apply(bench, result.config)
	var label: String = result.config.get_value("meta", "label", "")
	return "Loaded %s. %s" % [label if label != "" else path.get_file().get_basename(), Jobs.clock_text(bench.jobs.shop_minutes)]

## Restarts the scene and loads `path` into it (an empty path starts a new game). The file is
## checked first, so a bad save leaves the running game alone; returns why it was refused.
static func request_load(bench: Node3D, path: String) -> String:
	if path != "":
		var result := read(path)
		if result.has("error"): return result.error
	bench.get_tree().root.set_meta(LOAD_META, path)
	bench.get_tree().reload_current_scene()
	return ""

## A one-line summary for the menu, or "" when there is no such file.
static func describe(path: String) -> String:
	if not FileAccess.file_exists(path): return ""
	var result := read(path)
	if result.has("error"): return "unreadable"
	return "%s, saved %s" % [result.config.get_value("meta", "clock", "?"), result.config.get_value("meta", "saved_at", "?")]

## Every scenario: {path, label, description}, by file name.
static func scenarios() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(SCENARIO_DIR): return found
	var names := Array(DirAccess.get_files_at(SCENARIO_DIR)).filter(func(file: String): return file.get_extension() == "cfg")
	names.sort()
	for file in names:
		var path := SCENARIO_DIR.path_join(file)
		var result := read(path)
		if result.has("error"): continue
		found.append({"path": path, "label": result.config.get_value("meta", "label", file.get_basename()),
			"description": result.config.get_value("meta", "description", "")})
	return found
