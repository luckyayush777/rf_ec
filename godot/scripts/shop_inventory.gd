extends Node
## Session ownership, the supply website, expansion squares and placement of purchased workshop
## equipment. `build_view.gd` drives placement, stashing and expansions with its plan pointer.
const GameMode = preload("res://scripts/game_mode.gd")
signal changed
signal notice(text: String)
const Contract = preload("res://scripts/asset_contract.gd")
const Starter = preload("res://scripts/starter_shop.gd")
const AudioMix = preload("res://scripts/audio_mix.gd")
## A heavy build-mode thud as equipment lands; each expansion slot plays it lower and heavier.
const PLACE_SOUND = preload("res://assets/sounds/build_place.wav")
const PLACE_GAIN_DB := -3.0
const EXPANSION_PITCH := 0.78
const CATALOG := {
	"air-blower": {"name": "Air blower", "price": 35, "section": "Tools", "description": "Starter tool. Clean the exterior fan without opening the card."},
	"screwdriver": {"name": "Precision screwdriver", "price": 30, "section": "Tools", "description": "Open the cooler and fan for internal service."},
	"electric-screwdriver": {"name": "Electric screwdriver", "price": 150, "section": "Tools", "description": "Spins screws out and back in three times faster than the precision screwdriver. Does every screwdriver job. Rolls into its tool-roll pocket."},
	"screw-plate": {"name": "Magnetic screw plate", "price": 600, "section": "Tools", "description": "Click the fan shroud or stretch the plate on the back until it clicks to remove or refit four screws at once."},
	"spudger": {"name": "Plastic spudger", "price": 12, "section": "Tools", "description": "Scrape hardened thermal compound."},
	"wide-scraper": {"name": "Wide scraper", "price": 36, "section": "Tools", "description": "A 2.5× wider blade. Replaces the plastic spudger for paste jobs."},
	"veil-drop": {"name": "Veil drops", "price": 100, "section": "Tools", "description": "One drop clears a scraped face. Replaces IPA for paste, but not fan shafts."},
	"ipa-wipe": {"name": "IPA cleaning kit", "price": 18, "section": "Tools", "description": "Clean paste residue and the fan shaft. Refills included for now."},
	"paste-syringe": {"name": "Thermal paste syringe", "price": 25, "section": "Tools", "description": "Apply fresh compound. Refills included for now."},
	"fan-oiler": {"name": "Bearing oil dropper", "price": 20, "section": "Tools", "description": "Service a dry fan bearing. Refills included for now."},
	"loupe": {"name": "Jeweller's loupe", "price": 45, "section": "Tools", "description": "Magnify contacts and inspect the card."},
	"thermal-camera": {"name": "Thermal camera", "price": 175, "section": "Tools", "description": "Inspect surface temperatures. Arrives on its bench stand."},
	"heat-gun": {"name": "Heat gun", "price": 40, "section": "Tools", "description": "Softens megacorp warranty glue over screws. Arrives on its bench stand."},
	"suction-pen": {"name": "Suction pen", "price": 30, "section": "Tools", "description": "Sucks softened glue off screw heads. Rolls into its tool-roll pocket."},
	"spray-gun": {"name": "Spray gun", "price": 15, "section": "Tools", "description": "Respray a customer's fan shroud. Click its cup for red, green, blue, white or black, its knob for matte or gloss. Arrives on its bench stand; paint included for now."},
	"dev-blower": {"name": "Dev blower", "price": 500, "section": "Tools", "description": "Development tool: fast, broad dust removal."},
	"test-rig": {"name": "Budget test rig", "price": 150, "section": "Equipment", "description": "The test board on an old tabletop over two crates. Its monitor shows the picture and frame rate, no temperature or clock. Opens customers' cards."},
	"test-station": {"name": "GPU testing station", "price": 400, "section": "Equipment", "description": "Test board, monitor with temperature and clock readout, and compact table. Upgrades a budget rig where it stands."},
	"queue-display": {"name": "Job queue display", "price": 120, "section": "Equipment", "description": "Freestanding display for your current repair."},
	"lighting": {"name": "Workshop lighting", "price": 150, "section": "Workshop", "description": "Upgrade the room lights for a brighter workday."},
	"refurbishment": {"name": "Paint and bench refinish", "price": 250, "section": "Workshop", "description": "Fresh walls, a cleaned floor and a refinished worktop."},
	"map-display": {"name": "Neighbourhood map screen", "price": 90, "section": "Workshop", "description": "Wall screen beside the window: who you have helped, who still has a broken card, and megacorp turf. N shows the map anywhere."},
	"shop-expansion": {"name": "Shop expansion", "price": 150, "section": "Workshop", "description": "Add a 5.2 m square in build view. Each new square costs twice as much as the last."}}
## Bought repeatedly in build view, one square at a time, up to `Starter.MAX_EXPANSIONS`.
const EXPANSION := "shop-expansion"
## Furniture the shop starts with: always owned and placed, never sold or stashed, but moved
## and turned in build view like bought equipment.
const FIXTURES := {"repair-desk": {"name": "Repair desk"}, "shop-computer": {"name": "Shop computer"}}
## Worked from the front (+Z): placement keeps standing room clear on that side.
const WORKSTATIONS := ["test-station", "repair-desk", "shop-computer"]
## Standing room in front of a workstation, in world units (0.44 m).
const AISLE_DEPTH := 2.2
const FAULT_TOOLS := {
	"dust": ["air-blower", "screwdriver"],
	"paste": ["screwdriver", "spudger", "ipa-wipe", "paste-syringe"],
	"bearing": ["screwdriver", "ipa-wipe", "fan-oiler"]}
const GLUE_TOOLS := ["heat-gun", "suction-pen"]
## A customer's respray: the fan comes off, then the spray gun.
const RESPRAY_TOOLS := ["screwdriver", "spray-gun"]
## The test bench is one piece of equipment in two tiers: the budget rig, then the full station,
## bought as an upgrade that turns the rig into it where it stands. Either tier is the
## `test-station` piece (`equipment`, `placed`, `KIT_LAYOUT`); only the station reads sensors.
const BENCH := "test-station"
const RIG := "test-rig"
## Debug kit-out squares, tried in order: left of the starter room, behind it, then behind the
## first, closing a compact block. Taken squares fall back to the nearest that fits.
const KIT_SQUARES := [Rect2(-15.5, -16.5, 26, 26), Rect2(7, -42.5, 26, 26), Rect2(-19, -42.5, 26, 26)]
## Debug kit-out arrangement, saved from a play session's build view: each piece's footprint
## centre (x, z) and quarter turns, set down in this order. The PC by the front of the left
## square, the test station beside it, the queue display at the far left wall and the repair
## desk in the starter room's back corner. A spot that is not clear (someone standing there, a
## card on the desk) falls back to the floor nearest the repair desk, or leaves a fixture put.
const KIT_LAYOUT := [
	["shop-computer", Vector2(6.579, 6.356), 1],
	["repair-desk", Vector2(19.66, -14.884), 0],
	["test-station", Vector2(6.579, -7.573), 1],
	["queue-display", Vector2(-12.426, -0.878), 1]]
## Debug kit-out fallback: floor points tried around the repair desk, nearest first, this far apart.
const KIT_STEP := 1.5
const KIT_REACH := 16
var bench: Node3D
var jobs: Node
const BAG_PRICES := {5: 200, 10: 499}
var bag_slots := 5
var owned := {"air-blower": true}
## Built expansion squares (x, z floor rectangles); the room and placement floor grow with each.
var expansion_squares: Array[Rect2] = []
var expansions: int:
	get: return expansion_squares.size()
## A real finite wallet still exists; the requested sandbox setting bypasses purchase costs.
## Developer play only: player mode (game_mode.gd) always pays from the wallet.
var unlimited_funds := GameMode.dev()
var purchases: Array[Dictionary] = []
var equipment: Dictionary = {}
var placed: Dictionary = {}
var placement_id := ""
var original_pose := Transform3D.IDENTITY
## Where the piece being placed last was; the repair desk's riders follow each change.
var last_pose := Transform3D.IDENTITY
var footprint: MeshInstance3D
var footprint_material: StandardMaterial3D
var placement_valid := false
var place_audio: AudioStreamPlayer
var muted := false

func configure(world: Node3D, repair_jobs: Node) -> void:
	bench = world
	jobs = repair_jobs
	place_audio = AudioStreamPlayer.new()
	place_audio.name = "BuildPlaceSound"
	place_audio.stream = PLACE_SOUND
	place_audio.volume_db = PLACE_GAIN_DB
	place_audio.bus = AudioMix.BUILD_PLACE
	add_child(place_audio)
	for id in bench.tools.TOOLS: bench.tools.set_locked(id, not owns(id))
	repack()
	var station := Node3D.new()
	station.name = "TestingEquipment"
	bench.add_child(station)
	station.position = Vector3(19, 0, 0)
	for node in [bench.testing_desk, bench.test_monitor, bench.get_node("BoardToMonitorCable")]:
		node.reparent(station, true)
		node.show()
	station.position = Vector3(26, 0, 4)
	station.hide()
	build_rig_crates(bench.testing_desk)
	equipment["test-station"] = station
	dress_bench()
	equipment["queue-display"] = bench.queue_monitor
	bench.queue_monitor.position = Vector3(16, Starter.FLOOR_Y, -14)
	bench.testing_station.available = false
	equipment["repair-desk"] = bench.get_node("RepairDesk")
	equipment["shop-computer"] = bench.computer
	for id in FIXTURES:
		placed[id] = true
		# Their furniture collision already exists (the toolbox deliberately has none); placing
		# them only switches it.
		for mesh in equipment[id].find_children("*", "MeshInstance3D", true, false): mesh.set_meta("equipment_collision", true)
	footprint = MeshInstance3D.new()
	footprint.name = "EquipmentFootprint"
	var shape := BoxMesh.new()
	shape.size = Vector3(1, 0.025, 1)
	footprint.mesh = shape
	footprint_material = StandardMaterial3D.new()
	footprint_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	footprint_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	footprint.material_override = footprint_material
	footprint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bench.add_child(footprint)
	footprint.hide()

## For the expansion, true once every slot is built. Fixtures are always owned.
func owns(id: String) -> bool:
	if id == EXPANSION: return expansions >= Starter.MAX_EXPANSIONS
	return FIXTURES.has(id) or owned.get(id, false)

## The equipment piece a catalog item is: the rig is the test bench's first tier.
static func piece_of(id: String) -> String:
	return BENCH if id == RIG else id

## Owns equipment piece `id`; the test bench counts with either tier.
func has_piece(id: String) -> bool:
	return owns(id) or (id == BENCH and owns(RIG))

## The test bench's tier: BENCH, RIG, or "" before either is bought.
func bench_tier() -> String:
	return BENCH if owns(BENCH) else RIG if owns(RIG) else ""

## A test bench of either tier stands placed in the shop.
func bench_placed() -> bool:
	return has_piece(BENCH) and placed.get(BENCH, false)

func item_name(id: String) -> String:
	if id == BENCH and bench_tier() == RIG: return CATALOG[RIG].name
	return FIXTURES[id].name if FIXTURES.has(id) else CATALOG[id].name

## Two plywood crates under the testing desk's top, for the budget rig: built once (hidden) under
## `desk` so they move with it, sized from its tabletop and legs.
func build_rig_crates(desk: Node3D) -> void:
	var to_desk := desk.global_transform.affine_inverse()
	var top := desk.find_child("desk-top", true, false) as MeshInstance3D
	if top == null: return
	var table: AABB = (to_desk * top.global_transform) * top.get_aabb()
	var floor_y := table.position.y
	for leg in desk.find_children("desk-leg*", "MeshInstance3D", true, false) + desk.find_children("desk-foot*", "MeshInstance3D", true, false):
		floor_y = minf(floor_y, ((to_desk * leg.global_transform) * leg.get_aabb()).position.y)
	var crates := Node3D.new()
	crates.name = "RigCrates"
	desk.add_child(crates)
	var plywood := StandardMaterial3D.new()
	plywood.albedo_color = Color("a27b4d")
	plywood.roughness = 0.92
	var batten := StandardMaterial3D.new()
	batten.albedo_color = Color("6c5032")
	batten.roughness = 0.9
	var height := table.position.y - floor_y
	var size := Vector3(table.size.x * 0.26, height, table.size.z * 0.84)
	for side in [-1.0, 1.0]:
		var centre := Vector3(table.get_center().x + side * (table.size.x * 0.5 - size.x * 0.5 - table.size.x * 0.04), floor_y + height * 0.5, table.get_center().z)
		crate_box(crates, size, centre, plywood)
		for level in [0.18, 0.5, 0.82]:
			crate_box(crates, Vector3(size.x * 1.02, height * 0.07, size.z * 1.02), Vector3(centre.x, floor_y + height * level, centre.z), batten)
	crates.hide()

static func crate_box(parent: Node3D, size: Vector3, at: Vector3, look: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = look
	node.position = at
	parent.add_child(node)

## Shows the test bench as its tier: the rig's tabletop stands on crates and its monitor reads no
## sensors; the station has its legs and the full readout.
func dress_bench() -> void:
	dress(equipment[BENCH], bench_tier() != BENCH)
	bench.test_monitor.show_sensors(bench_tier() == BENCH)

## The rig or station look on a copy of the test bench too (the catalog's product shots).
static func dress(root: Node3D, rig: bool) -> void:
	for leg in root.find_children("desk-leg*", "MeshInstance3D", true, false) + root.find_children("desk-foot*", "MeshInstance3D", true, false):
		leg.visible = not rig
	var crates := root.find_child("RigCrates", true, false) as Node3D
	if crates != null: crates.visible = rig

func floor_rects() -> Array[Rect2]:
	return Starter.floor_rects(expansion_squares)

## Progress shown beside a repeatable item's name; empty for one-time purchases.
func stock_text(id: String) -> String:
	return "%d/%d BUILT" % [expansions, Starter.MAX_EXPANSIONS] if id == EXPANSION else ""

func is_available(id: String) -> bool:
	var piece := piece_of(id)
	return owns(id) and (not equipment.has(piece) or placed.get(piece, false))

func catalog_ids(section: String) -> Array[String]:
	var ids: Array[String] = []
	for id in CATALOG:
		if CATALOG[id].section == section and (id != "dev-blower" or GameMode.dev()): ids.append(id)
	return ids

func money_text() -> String:
	return "UNLIMITED" if unlimited_funds else "$%d" % jobs.balance

func set_unlimited(value: bool) -> void:
	unlimited_funds = value and GameMode.dev()
	changed.emit()
	jobs.changed.emit()

func price(id: String) -> int:
	var base: int = CATALOG[id].price
	return base << mini(expansions, Starter.MAX_EXPANSIONS - 1) if id == EXPANSION else base

func can_afford(id: String) -> bool:
	return unlimited_funds or jobs.balance >= price(id)

## Debits the wallet, or refuses with a notice.
func charge(id: String) -> bool:
	if not can_afford(id):
		notice.emit("Not enough money for %s." % CATALOG[id].name)
		return false
	if not unlimited_funds: jobs.balance -= price(id)
	return true

func bag_tools() -> Array:
	return owned.keys().filter(func(id): return id in bench.tools.ROLL_NODES)

func bag_full_for(id: String) -> bool:
	return id in bench.tools.ROLL_NODES and not owns(id) and bag_tools().size() >= bag_slots

func repack() -> void:
	var tools := bag_tools()
	# Older saves could own a full kit before there was a capacity limit.
	while tools.size() > bag_slots and BAG_PRICES.has(bag_slots): bag_slots += 5
	bench.tools.pack_roll(bag_slots, tools)

func expand_bag() -> bool:
	if not BAG_PRICES.has(bag_slots): return false
	var cost: int = BAG_PRICES[bag_slots]
	if not unlimited_funds and jobs.balance < cost: return false
	if not unlimited_funds: jobs.balance -= cost
	bag_slots += 5
	purchases.push_front({"id": "bag-slots", "name": "Tool bag · %d slots" % bag_slots, "price": cost, "paid": 0 if unlimited_funds else cost})
	repack()
	changed.emit()
	jobs.changed.emit()
	return true

## One-time items. Expansions are bought where they are put down, with `build_expansion`.
func purchase(id: String) -> bool:
	if not CATALOG.has(id) or owns(id) or (id == "dev-blower" and not GameMode.dev()): return false
	# The station already does everything the rig would.
	if id == RIG and owns(BENCH): return false
	if id == EXPANSION:
		notice.emit("Plop expansions down in build view (B).")
		return false
	if bag_full_for(id):
		notice.emit("Tool bag full. Add five pockets in F4 Tools.")
		return false
	if not charge(id): return false
	var item: Dictionary = CATALOG[id]
	var upgrade := id == BENCH and owns(RIG)
	unlock(id)
	record(id, item.name)
	var piece := piece_of(id)
	notice.emit("Purchased %s. %s" % [item.name, ("The budget rig is upgraded where it stands." if placed.get(piece, false) else "The budget rig in storage is upgraded; place it in build view (B).") if upgrade else
		"It waits in storage; place it in build view (B)." if equipment.has(piece) else "Ready to use."])
	changed.emit()
	jobs.changed.emit()
	return true

## New games receive the first square and equipment without a purchase.
func starter_equipment() -> void:
	if owns(RIG) or owns(BENCH): return
	load_state({"owned": ["screwdriver", RIG], "expansions": [KIT_SQUARES[0]]})
	var was_muted := muted
	muted = true
	if not place_at(BENCH, Vector2(-4, -5), 1):
		place_near(BENCH, equipment["repair-desk"].global_position)
	muted = was_muted

## Apply ownership effects for purchases and saved games.
func unlock(id: String) -> void:
	owned[id] = true
	if id in bench.tools.TOOLS: bench.tools.set_locked(id, false)
	if id in bench.tools.ROLL_NODES: repack()
	if id == "thermal-camera": bench.tools.thermal_stand.show()
	if id == "refurbishment": Starter.refurbish(bench)
	if id == "lighting" and bench.day_cycle != null: bench.day_cycle.update()
	if id == "map-display" and bench.map_display != null: bench.map_display.show()
	if id in [RIG, BENCH]: dress_bench()

func record(id: String, title: String) -> void:
	purchases.push_front({"id": id, "name": title, "price": price(id), "paid": 0 if unlimited_funds else price(id)})

## Whether another square may be bought now; the build view shows why not otherwise.
func expansion_block() -> String:
	if expansions >= Starter.MAX_EXPANSIONS: return "All %d expansions are built." % Starter.MAX_EXPANSIONS
	if not can_afford(EXPANSION): return "Not enough money for a shop expansion."
	return ""

## Buys and builds an expansion square where the build view put it down.
func build_expansion(square: Rect2) -> bool:
	if expansion_block() != "" or not Starter.expansion_fits(expansion_squares, square) or not charge(EXPANSION): return false
	var title := "%s %d/%d" % [CATALOG[EXPANSION].name, expansions + 1, Starter.MAX_EXPANSIONS]
	record(EXPANSION, title)
	expansion_squares.append(square)
	Starter.build_plan(bench, expansion_squares)
	var plan: Node3D = bench.get_node("ShopInterior/StarterShell/Plan")
	bench.picker.add_meshes(plan)
	bench.thermal_viewer.add_meshes(plan)
	play_place(EXPANSION_PITCH)
	notice.emit("Built %s. The wall between is knocked through; arrange equipment on the new floor." % title)
	changed.emit()
	jobs.changed.emit()
	return true

## Debug: buys every catalog item and every expansion square at no cost, then arranges the
## equipment and furniture as `KIT_LAYOUT` (anything without a clear spot there goes on the clear
## floor nearest the repair desk), so every tool, stand and station is ready to try. The wallet
## setting is left as it was.
func debug_kit_out() -> bool:
	if not GameMode.dev(): return false
	if not bench.ready_for_action() or placement_id != "":
		notice.emit("Leave build view before kitting out the shop.")
		return false
	if hands_busy(): return false
	var funds := unlimited_funds
	var was_muted := muted
	unlimited_funds = true
	muted = true
	while BAG_PRICES.has(bag_slots): expand_bag()
	for id in CATALOG:
		if id != EXPANSION: purchase(id)
	for square in KIT_SQUARES:
		if expansions < Starter.MAX_EXPANSIONS and Starter.expansion_fits(expansion_squares, square): build_expansion(square)
	while expansions < Starter.MAX_EXPANSIONS and build_expansion(Starter.expansion_at(expansion_squares, Starter.ROOM.get_center())): pass
	for entry in KIT_LAYOUT:
		if not at_spot(entry[0], entry[1], entry[2]): place_at(entry[0], entry[1], entry[2])
	var stranded: Array[String] = []
	for id in stored_ids():
		if not place_near(id, equipment["repair-desk"].global_position): stranded.append(item_name(id))
	unlimited_funds = funds
	muted = was_muted
	play_place()
	notice.emit("Kitted out: every tool and upgrade bought, %d/%d expansions built%s." % [expansions, Starter.MAX_EXPANSIONS,
		", equipment set out" if stranded.is_empty() else "; no room for " + ", ".join(stranded) + " (place it in build view)"])
	changed.emit()
	jobs.changed.emit()
	return true

## Whether placed equipment already stands with its footprint centred on `centre`, `turns`
## quarter turns round.
func at_spot(id: String, centre: Vector2, turns: int) -> bool:
	var node: Node3D = equipment[id]
	return placed.get(id, false) and room_rect(node).get_center().distance_to(centre) < 0.05 and absf(angle_difference(node.rotation.y, turns * PI * 0.5)) < 0.01

## Moves equipment (stored or placed) to stand centred on `centre`, `turns` quarter turns round;
## false, with the piece left as it was, when that spot is not clear.
func place_at(id: String, centre: Vector2, turns: int) -> bool:
	if not begin_placement(id): return false
	equipment[id].rotation.y = turns * PI * 0.5
	if preview_at(Vector3(centre.x, 0.0, centre.y)) and finish_placement(): return true
	cancel_placement()
	return false

## Places stored equipment on the first clear floor spot nearest `anchor`, trying each quarter
## turn. Depth counts double, so pieces line up beside the desk rather than behind or in front.
func place_near(id: String, anchor: Vector3) -> bool:
	if not begin_placement(id): return false
	var spots: Array[Vector3] = []
	for x in range(-KIT_REACH, KIT_REACH + 1):
		for z in range(-KIT_REACH, KIT_REACH + 1): spots.append(anchor + Vector3(x, 0, z) * KIT_STEP)
	var reach := func(spot: Vector3) -> float: return Vector2(spot.x - anchor.x, (spot.z - anchor.z) * 2.0).length_squared()
	spots.sort_custom(func(a: Vector3, b: Vector3): return reach.call(a) < reach.call(b))
	for turn in range(4):
		for spot in spots:
			if preview_at(spot): return finish_placement()
		rotate_placement()
	cancel_placement()
	return false

## What a job still needs. A tech has already tested their card and tagged its faults, so it
## needs only the tools for those; a customer's card is diagnosed here, on a placed test bench
## (rig or station) with the thermal camera. A respray needs the screwdriver and spray gun.
func missing_for(job: Dictionary) -> Array[String]:
	var required: Array[String] = []
	if job.get("exterior_clean", false): required.append("air-blower")
	elif jobs.is_respray(job): required.assign(RESPRAY_TOOLS)
	else:
		if not jobs.is_tech(job): required.append_array([BENCH, "thermal-camera"])
		for fault in job.faults:
			for id in FAULT_TOOLS.get(fault, []):
				if fault == "paste" and id == "ipa-wipe" and owns("veil-drop"): continue
				if id == "spudger" and owns("wide-scraper"): continue
				if id not in required: required.append(id)
		# A megacorp card glued shut needs its glue softened and sucked off first.
		if not job.get("glued", []).is_empty():
			for id in GLUE_TOOLS:
				if id not in required: required.append(id)
	var missing: Array[String] = []
	for id in required:
		if id == BENCH:
			if not bench_placed(): missing.append("Place " + item_name(BENCH) if has_piece(BENCH) else "%s (or %s)" % [CATALOG[RIG].name, CATALOG[BENCH].name])
		# The electric screwdriver does every screwdriver job.
		elif id == "screwdriver" and is_available("electric-screwdriver"): continue
		elif not is_available(id): missing.append(("Place " if owns(id) else "") + CATALOG[id].name)
	return missing

func begin_placement(id: String) -> bool:
	if not has_piece(id) or not equipment.has(id) or placement_id != "": return false
	if hands_busy() or not bench.settled() or not station_free(id) or (id == "repair-desk" and not desk_clear()): return false
	placement_id = id
	original_pose = equipment[id].global_transform
	last_pose = original_pose
	equipment[id].show()
	set_collision(equipment[id], false)
	if id == "test-station": bench.testing_station.available = false
	changed.emit()
	notice.emit("Placing %s: click a clear floor spot. R rotates, %sEsc or right-click cancels." % [item_name(id), "" if FIXTURES.has(id) else "X stashes, "])
	return true

## Building and arranging needs empty hands; says so when they are not.
func hands_busy() -> bool:
	if bench.inspection.held or bench.service.held_part != "" or bench.tools.equipped_tool != "" or bench.carrying_parcel():
		notice.emit("Set down the card, parts, parcel and tools before building.")
		return true
	return false

## The test station stays put while a card sits in its slot.
func station_free(id: String) -> bool:
	if id == "test-station" and (bench.testing_station.installed or bench.testing_station.moving):
		notice.emit("Take the card out of the test station before moving it.")
		return false
	return true

## The repair desk moves only with nothing loose on it: the card refitted (or still boxed), the
## tools put away and the test station empty, so everything on it can ride along.
func desk_clear() -> bool:
	var clear: bool = not bench.testing_station.installed and not bench.testing_station.moving and bench.service.removed.is_empty() and not bench.delivery_box.moving
	for id in bench.tools.TOOLS:
		if bench.tools.tool_location(id) not in ["toolbox", "stand"]: clear = false
	if not clear: notice.emit("Clear the repair desk first: refit the card, put every tool away and take the card out of the test station.")
	return clear

func rotate_placement() -> void:
	if placement_id == "": return
	equipment[placement_id].rotate_y(PI * 0.5)
	placement_valid = false
	follow()

## Carries what rides on the repair desk by however far it moved since the last call.
func follow() -> void:
	if placement_id != "repair-desk": return
	var pose: Transform3D = equipment[placement_id].global_transform
	var delta := pose * last_pose.affine_inverse()
	last_pose = pose
	if not delta.is_equal_approx(Transform3D.IDENTITY): bench.carry_with_desk(delta)

## Puts placed equipment (or the piece being placed) back into storage, out of the room.
func stash(id: String) -> bool:
	if not equipment.has(id) or not has_piece(id) or not station_free(id): return false
	if FIXTURES.has(id):
		notice.emit("The %s stays in the shop; move it instead." % item_name(id).to_lower())
		return false
	if placement_id != "" and placement_id != id: return false
	if placement_id == id:
		equipment[id].global_transform = original_pose
		placement_id = ""
		footprint.hide()
	elif not placed.get(id, false): return false
	placed[id] = false
	equipment[id].hide()
	set_collision(equipment[id], false)
	if id == "test-station": bench.testing_station.available = false
	notice.emit("%s stashed in storage. Place it again from build view." % item_name(id))
	changed.emit()
	jobs.changed.emit()
	return true

## Equipment in storage: owned, not on the floor and not being placed.
func stored_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in equipment:
		if has_piece(id) and not placed.get(id, false) and id != placement_id: ids.append(id)
	return ids

## Placed equipment whose footprint covers a floor point, or "".
func placed_at(point: Vector2) -> String:
	for id in equipment:
		if placed.get(id, false) and id != placement_id and room_rect(equipment[id]).has_point(point): return id
	return ""

## Switching collision off keeps each body's layer, so switching it on restores the same one.
func set_collision(root: Node3D, enabled: bool) -> void:
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		if enabled and not mesh.has_meta("equipment_collision"):
			mesh.create_trimesh_collision()
			mesh.set_meta("equipment_collision", true)
	for body in root.find_children("*", "StaticBody3D", true, false):
		if not enabled and body.collision_layer != 0: body.set_meta("equipment_layer", body.collision_layer)
		body.collision_layer = body.get_meta("equipment_layer", 1) if enabled else 0

## Bounds of what is shown, in `node`'s space: hidden parts (the desk's spare fittings, locked
## tools) take no floor. Everything counts while the whole piece is hidden in storage.
static func shown_bounds(node: Node3D) -> AABB:
	var bounds := AABB()
	var started := false
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not shown_under(mesh, node): continue
		var box: AABB = (node.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		bounds = bounds.merge(box) if started else box
		started = true
	return bounds if started else Contract.bounds_in(node)

static func shown_under(item: Node, root: Node) -> bool:
	while item != null and item != root:
		if item is Node3D and not item.visible: return false
		item = item.get_parent()
	return true

func room_rect(node: Node3D) -> Rect2:
	var bounds := node.global_transform * shown_bounds(node)
	return Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))

func working_aisle(node: Node3D) -> Rect2:
	var local := shown_bounds(node)
	var access: AABB = node.global_transform * AABB(Vector3(local.position.x, 0, local.end.z), Vector3(local.size.x, 0.1, AISLE_DEPTH))
	return Rect2(Vector2(access.position.x, access.position.z), Vector2(access.size.x, access.size.z))

func valid_position(node: Node3D) -> bool:
	# 2 cm off the walls: the starting PC stands that close.
	var rect := room_rect(node).grow(0.1)
	if not Starter.covers(floor_rects(), rect): return false
	# The front door's swing and the hatch counter.
	var obstacles := [Rect2(14.0, 7.7, 6.0, 2.0), Rect2(29.7, -16.5, 3.0, 19.0)]
	for id in equipment:
		if equipment[id] != node and placed.get(id, false):
			obstacles.append(room_rect(equipment[id]))
			if id in WORKSTATIONS: obstacles.append(working_aisle(equipment[id]))
	# Keep enough floor on the working side to stand at the desk, the PC keyboard, or the
	# station's monitor and PCIe slot.
	if WORKSTATIONS.any(func(id: String): return equipment[id] == node):
		var aisle := working_aisle(node)
		if not Starter.covers(floor_rects(), aisle): return false
		for obstacle in obstacles:
			if aisle.intersects(obstacle): return false
	# An empty box left on the floor keeps its spot.
	if bench.delivery_box.visible and bench.delivery_box.location == "aside": obstacles.append(room_rect(bench.delivery_box))
	var player: Vector3 = bench.camera_rig.body.global_position
	obstacles.append(Rect2(Vector2(player.x, player.z) - Vector2.ONE * 0.9, Vector2.ONE * 1.8))
	for obstacle in obstacles:
		if rect.intersects(obstacle): return false
	return true

func preview_at(point: Vector3) -> bool:
	if placement_id == "": return false
	var node: Node3D = equipment[placement_id]
	var bounds := node.global_transform * shown_bounds(node)
	var offset := point - bounds.get_center()
	# Bought pieces stand on the floor; the fixtures keep their authored height.
	offset.y = 0.0 if FIXTURES.has(placement_id) else Starter.FLOOR_Y - bounds.position.y
	node.global_position += offset
	follow()
	placement_valid = valid_position(node)
	var rect := room_rect(node)
	footprint.position = Vector3(rect.get_center().x, Starter.FLOOR_Y + 0.035, rect.get_center().y)
	footprint.scale = Vector3(rect.size.x + 0.15, 1, rect.size.y + 0.15)
	footprint_material.albedo_color = Color(0.2, 0.8, 0.45, 0.4) if placement_valid else Color(0.9, 0.2, 0.1, 0.4)
	footprint.show()
	return placement_valid

## The build view's pointer left the floor: nothing is previewed and nothing can be placed.
func hide_preview() -> void:
	placement_valid = false
	footprint.hide()

func finish_placement() -> bool:
	if placement_id == "" or not placement_valid or not valid_position(equipment[placement_id]): return false
	var id := placement_id
	placed[id] = true
	set_collision(equipment[id], true)
	if id == "test-station":
		bench.testing_station.available = true
		bench.testing_station.equipment_yaw = equipment[id].rotation.y
	placement_id = ""
	footprint.hide()
	play_place()
	notice.emit("%s placed. Click it in build view (B) to move %s." % [item_name(id), "it" if FIXTURES.has(id) else "or stash it"])
	changed.emit()
	jobs.changed.emit()
	return true

## Slightly re-pitched each time so repeated placements do not sound identical.
func play_place(pitch := 1.0) -> void:
	if muted: return
	place_audio.pitch_scale = pitch * randf_range(0.94, 1.06)
	place_audio.play()

func set_muted(value: bool) -> void:
	muted = value
	if muted: place_audio.stop()

func cancel_placement() -> void:
	if placement_id == "": return
	var id := placement_id
	equipment[id].global_transform = original_pose
	follow()
	equipment[id].visible = placed.get(id, false)
	set_collision(equipment[id], placed.get(id, false))
	if id == "test-station": bench.testing_station.available = placed.get(id, false)
	placement_id = ""
	footprint.hide()
	notice.emit("Placement cancelled." if placed.get(id, false) else "Placement cancelled. %s stays in storage until placed." % item_name(id))
	changed.emit()

# --- Saved games (save_game.gd) ----------------------------------------------------------------

## Ownership, the wallet setting, purchases, built squares and where every owned piece stands.
## A piece being placed in build view is saved where it was before the move.
func save_state() -> Dictionary:
	var layout := {}
	for id in equipment:
		if not has_piece(id): continue
		layout[id] = {"placed": placed.get(id, false), "transform": original_pose if id == placement_id else equipment[id].global_transform}
	return {"owned": owned.keys(), "bag_slots": bag_slots, "unlimited_funds": unlimited_funds, "purchases": purchases.duplicate(true),
		"expansions": expansion_squares.duplicate(), "equipment": layout}

## Applies saved ownership and floor over a fresh starter shop, without charging. Items and
## squares the game no longer accepts are skipped. A scenario may set `kit_out` instead, for the
## debug kit-out (everything bought and laid out as KIT_LAYOUT). Where pieces stand comes later,
## in `load_layout`, once the card is in place to ride along with the repair desk.
func load_state(data: Dictionary) -> void:
	unlimited_funds = data.get("unlimited_funds", unlimited_funds) and GameMode.dev()
	var slots := int(data.get("bag_slots", 5))
	if slots in [5, 10, 15]: bag_slots = slots
	for id in data.get("owned", []):
		if CATALOG.has(id) and id != EXPANSION and not owns(id) and (id != "dev-blower" or GameMode.dev()): unlock(id)
	repack()
	var squares: Array[Rect2] = []
	for square in data.get("expansions", []):
		if square is Rect2 and squares.size() < Starter.MAX_EXPANSIONS and Starter.expansion_fits(squares, square): squares.append(square)
	if not squares.is_empty():
		expansion_squares = squares
		Starter.build_plan(bench, expansion_squares)
		var plan: Node3D = bench.get_node("ShopInterior/StarterShell/Plan")
		bench.picker.add_meshes(plan)
		bench.thermal_viewer.add_meshes(plan)
	purchases.assign(data.get("purchases", purchases))
	if data.get("kit_out", false):
		# Quietly: a loaded game should not open with a build thud.
		var was_muted := muted
		muted = true
		debug_kit_out()
		muted = was_muted
	changed.emit()

## Stands every owned piece where it was saved, carrying the repair desk's riders with the desk.
## Owned equipment with no saved spot (a scenario that only lists what is owned) goes on the
## clear floor nearest the repair desk, as the kit-out does.
func load_layout(layout: Dictionary) -> void:
	var unplaced: Array[String] = []
	for id in equipment:
		if not has_piece(id): continue
		var entry: Dictionary = layout.get(id, {})
		if not entry.get("transform") is Transform3D:
			if not placed.get(id, false): unplaced.append(id)
			continue
		var node: Node3D = equipment[id]
		var before := node.global_transform
		node.global_transform = entry.transform
		placed[id] = FIXTURES.has(id) or entry.get("placed", false)
		node.visible = placed[id]
		set_collision(node, placed[id])
		if id == "test-station":
			bench.testing_station.available = placed[id]
			bench.testing_station.equipment_yaw = node.rotation.y
		if id == "repair-desk": bench.carry_with_desk(node.global_transform * before.affine_inverse())
	for id in unplaced: place_near(id, equipment["repair-desk"].global_position)
	changed.emit()
