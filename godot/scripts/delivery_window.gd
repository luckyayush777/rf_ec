extends Node3D
## The delivery hatch under the right-wall window, and the neighbours who come to it.
## A customer brings their own card: a member of their household (`visitor.gd`) comes through the
## yard gate with the parcel, the roller shutter rattles up as they walk the garden path, they
## ring the counter bell, say what is wrong, set the parcel on the outer ledge and push it in,
## and the shutter comes back down as they go. A tech's card comes by courier a moment after
## accepting, through the trade slot beside the hatch: it is left on the roller chute outside
## and rolls in, pushing the slot's flap, onto the counter. The slot never waits for the shutter.
## When a customer's card goes back, the same person comes to collect it: a packed carton waits
## on the counter, slides out onto the ledge as they arrive, and they say how they feel, take it
## and go. A customer's delivery accepted while someone is collecting waits until the shutter is
## down again.
## The wall, frame, counter and slot opening belong to `shop_interior.gd`; this node owns the
## moving shutter, the outer ledge and its bell, the slot's flap and chute, the cash register on
## the counter and the visits.
signal arrived

const Room = preload("res://scripts/shop_interior.gd")
const AudioMix = preload("res://scripts/audio_mix.gd")
const Visitor = preload("res://scripts/visitor.gd")
const GpuStyle = preload("res://scripts/gpu_style.gd")
const SHUTTER_OPEN = preload("res://assets/sounds/shutter_open.wav")
const SHUTTER_CLOSE = preload("res://assets/sounds/shutter_close.wav")
const BELL = preload("res://assets/sounds/counter_bell.wav")
const CASH_REGISTER = preload("res://assets/cash-register.glb")
## Seconds from accepting a tech's job until the courier's parcel is on the slot's chute.
const ARRIVAL_DELAY := 2.5
## The courier's parcel rests on the chute this long, then rolls in through the slot.
const CHUTE_REST := 0.35
const SLOT_ROLL_TIME := 1.1
## How far the slot's flap swings in as the parcel pushes through.
const FLAP_OPEN := deg_to_rad(75.0)
const SHUTTER_TIME := 0.9
const SLIDE_TIME := 0.75
const SLAT_HEIGHT := 0.26
## The shutter runs just outside the wall face, the parcel starts on the outer ledge.
const SHUTTER_X := 34.08
const OUTSIDE_X := 37.0
## The counter bell on the outer ledge, beside the parcel's spot.
const BELL_SPOT := Vector3(37.7, 0.0, -4.75)
## Along the counter (z) from the hatch middle: the carton waiting to go back.
const CARTON_SHIFT := -1.4
## The retro cash register (models/cash-register.md) on the counter's back bay, in front of the
## glass and clear of the hatch, its keys toward the room.
const REGISTER_SPOT := Vector3(31.55, 0.0, -12.9)

## Shortened by tests that are not about the arrival itself; walking neighbours hurry by the
## same factor.
var arrival_delay := ARRIVAL_DELAY
var box: Node3D
var bench: Node3D
## The neighbour bringing the current card, and the one collecting a returned card.
var visitor: Node3D
var collector: Node3D
## The carton going back, while someone is collecting.
var carton: Node3D
## Deliveries: "", "queued" (a customer behind a collection), "waiting" (a tech's parcel with
## the courier), "posting" (rolling in through the trade slot), "walking" (customer on the path;
## the shutter rolls up meanwhile), "handing" (customer at the ledge), "sliding", "closing".
var state := ""
## Collections: "", "walking", "offering" (the carton sliding out), "waiting" (carton on the
## ledge), "closing".
var pickup := ""
var swipe_audio: AudioStreamPlayer
var tender: Node3D
var cash: Node3D
var card: Node3D
var face_value: Label3D
var queued := {}
var waited := 0.0
## 0 closed, 1 fully rolled up.
var opening := 0.0
var slats: Array[MeshInstance3D] = []
var audio: AudioStreamPlayer
var bell_audio: AudioStreamPlayer
var muted := false
var motion: Tween
## The trade slot's flap, hinged along the opening's top on the outside, and its own motion.
var flap: Node3D
var slot_motion: Tween

func configure(world: Node3D, parcel: Node3D) -> void:
	bench = world
	box = parcel
	var steel := Room.flat(Color("8f9aa0"), 0.45, 0.6)
	var dark := Room.flat(Color("5d666b"), 0.5, 0.55)
	var middle := (Room.HATCH_Z.x + Room.HATCH_Z.y) * 0.5
	var width := Room.HATCH_Z.y - Room.HATCH_Z.x + 0.3
	var hatch := Room.HATCH_TOP - Room.SILL_Y
	for index in range(ceili(hatch / SLAT_HEIGHT)):
		var slat := MeshInstance3D.new()
		slat.name = "ShutterSlat"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.07, SLAT_HEIGHT - 0.025, width)
		mesh.material = steel if index % 2 == 0 else dark
		slat.mesh = mesh
		add_child(slat)
		slats.append(slat)
	var housing := MeshInstance3D.new()
	housing.name = "ShutterHousing"
	var shell := BoxMesh.new()
	# Tucked behind the transom, out of sight through the glass above it.
	shell.size = Vector3(1.1, 0.42, width + 0.2)
	shell.material = dark
	housing.mesh = shell
	housing.position = Vector3(SHUTTER_X + 0.5, Room.HATCH_TOP + 0.17, middle)
	add_child(housing)
	var ledge := MeshInstance3D.new()
	ledge.name = "OuterLedge"
	var plate := BoxMesh.new()
	plate.size = Vector3(OUTSIDE_X + 1.4 - Room.WALL_X.y, 0.3, width)
	plate.material = steel
	ledge.mesh = plate
	ledge.position = Vector3((Room.WALL_X.y + OUTSIDE_X + 1.4) * 0.5, Room.SILL_Y - 0.15, middle)
	add_child(ledge)
	build_bell()
	build_register()
	build_trade_slot(steel, dark)
	audio = AudioStreamPlayer.new()
	audio.name = "ShutterSound"
	audio.stream = SHUTTER_OPEN
	audio.volume_db = -6.0
	audio.bus = AudioMix.SHUTTER
	add_child(audio)
	bell_audio = AudioStreamPlayer.new()
	bell_audio.name = "BellSound"
	bell_audio.stream = BELL
	bell_audio.volume_db = -9.0
	bell_audio.bus = AudioMix.COUNTER_BELL
	add_child(bell_audio)
	set_opening(0.0)

## The trade slot's moving and outdoor parts: a roller chute outside where the courier leaves
## the parcel, and the steel flap hanging over the opening.
func build_trade_slot(steel: Material, dark: Material) -> void:
	var middle := (Room.SLOT_Z.x + Room.SLOT_Z.y) * 0.5
	var width := Room.SLOT_Z.y - Room.SLOT_Z.x + 0.2
	var start := Room.WALL_X.x + Room.SLOT_PANEL_X.y
	var end := OUTSIDE_X + 1.4
	var chute := Node3D.new()
	chute.name = "TradeChute"
	add_child(chute)
	add_box(chute, "ChuteTray", Vector3(end - start, 0.1, width), Vector3((start + end) * 0.5, Room.SILL_Y - 0.22, middle), dark)
	for z in [middle - width * 0.5, middle + width * 0.5]:
		add_box(chute, "ChuteRail", Vector3(end - start, 0.36, 0.08), Vector3((start + end) * 0.5, Room.SILL_Y - 0.02, z), steel)
	# Rollers, their tops level with the counter so the parcel rolls straight in.
	var roller_mesh := CylinderMesh.new()
	roller_mesh.top_radius = 0.08
	roller_mesh.bottom_radius = 0.08
	roller_mesh.height = width - 0.1
	roller_mesh.radial_segments = 10
	roller_mesh.rings = 1
	roller_mesh.material = steel
	var x := start + 0.3
	while x < end - 0.15:
		var roller := MeshInstance3D.new()
		roller.name = "ChuteRoller"
		roller.mesh = roller_mesh
		roller.position = Vector3(x, Room.SILL_Y - 0.08, middle)
		roller.rotation.x = PI * 0.5
		chute.add_child(roller)
		x += 0.45
	flap = Node3D.new()
	flap.name = "TradeSlotFlap"
	flap.position = Vector3(start + 0.04, Room.SLOT_TOP, middle)
	add_child(flap)
	var height := Room.SLOT_TOP - Room.SILL_Y - 0.04
	add_box(flap, "FlapPlate", Vector3(0.04, height, Room.SLOT_Z.y - Room.SLOT_Z.x - 0.06), Vector3(0, -height * 0.5, 0), steel)
	add_box(flap, "FlapHinge", Vector3(0.08, 0.08, Room.SLOT_Z.y - Room.SLOT_Z.x), Vector3.ZERO, dark)

func add_box(parent: Node3D, piece_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = piece_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	piece.mesh = mesh
	piece.position = at
	parent.add_child(piece)
	return piece

## A brass service bell on a dark base.
func build_bell() -> void:
	var bell := Node3D.new()
	bell.name = "CounterBell"
	bell.position = BELL_SPOT
	add_child(bell)
	var base := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.24
	disc.bottom_radius = 0.26
	disc.height = 0.07
	disc.material = Room.flat(Color("2b2622"), 0.6)
	base.mesh = disc
	base.position.y = 0.035
	bell.add_child(base)
	var dome := MeshInstance3D.new()
	var half := SphereMesh.new()
	half.radius = 0.2
	half.height = 0.2
	half.is_hemisphere = true
	half.radial_segments = 16
	half.rings = 6
	half.material = Room.flat(Color("c9a24a"), 0.3, 0.85)
	dome.mesh = half
	dome.position.y = 0.07
	bell.add_child(dome)
	var button := MeshInstance3D.new()
	var nub := CylinderMesh.new()
	nub.top_radius = 0.03
	nub.bottom_radius = 0.03
	nub.height = 0.08
	nub.material = half.material
	button.mesh = nub
	button.position.y = 0.3
	bell.add_child(button)

## The model faces +Z; a quarter turn sets its keys toward the room and its display to the window.
func build_register() -> void:
	var till: Node3D = CASH_REGISTER.instantiate()
	till.name = "CashRegister"
	till.position = REGISTER_SPOT
	till.rotation.y = -PI * 0.5
	add_child(till)
	till.set_meta("action", "register")
	bench.picker.add_meshes(till)
	swipe_audio = AudioStreamPlayer.new()
	swipe_audio.bus = AudioMix.SWIPE
	swipe_audio.stream = preload("res://assets/sounds/card_swipe.wav")
	add_child(swipe_audio)
	# Leave the left half of the sill for the return carton.
	tender = Node3D.new()
	tender.name = "Tender"
	add_child(tender)
	tender.transform = counter_transform(0.8)
	tender.hide()
	cash = Node3D.new()
	card = Node3D.new()
	tender.add_child(cash)
	tender.add_child(card)
	cash.set_meta("action", "cash")
	card.set_meta("action", "card")
	for i in 3:
		var note := add_box(cash, "Note", Vector3(1.48, 0.033, 0.73), Vector3(0, 0.025 + i * 0.04, 0),
			Room.flat(Color("88c592") if i != 1 else Color("37664a"), 0.8))
		note.rotation.y = (i - 2) * 0.14
	add_box(cash, "Inset", Vector3(1.34, 0.01, 0.59), Vector3(0, 0.126, 0), Room.flat(Color("96c88e"), 0.8))
	face_value = Label3D.new()
	face_value.rotation.x = -PI / 2
	face_value.position.y = 0.14
	face_value.font_size = 64
	face_value.pixel_size = 0.006
	face_value.outline_size = 0
	face_value.modulate = Color("153f32")
	cash.add_child(face_value)
	add_box(card, "Debit", Vector3(1.22, 0.045, 0.77), Vector3(0, 0.03, 0), Room.flat(Color("22518d"), 0.45))
	add_box(card, "Chip", Vector3(0.23, 0.01, 0.18), Vector3(-0.36, 0.06, 0), Room.flat(Color("ffd172"), 0.3))
	add_box(card, "Stripe", Vector3(1.22, 0.01, 0.09), Vector3(0, 0.06, 0.24), Room.flat(Color("66dfda"), 0.4))
	bench.picker.add_meshes(tender)

func play_swipe() -> void:
	if not muted: swipe_audio.play()

func finish_payment(result: Dictionary) -> void:
	# Slide the card or counted change back along the clear side of the sill.
	if result.method == "cash": face_value.text = "$%d" % (result.change.reduce(func(sum, bill): return sum + bill, 0))
	cash.set_meta("action", "")
	card.set_meta("action", "")
	tender.show()
	var back := create_tween()
	back.tween_property(tender, "position:x", OUTSIDE_X, 0.42).set_trans(Tween.TRANS_SINE)
	back.tween_callback(tender.hide)
	collector.clock = 0.0
	collector.set_mood(bench.jobs.mood_for(true, result.stars))
	collector.say(result.feedback)
	offer_carton()

## Where the parcel rests on the counter, front label toward the room.
func sill_transform() -> Transform3D:
	var middle := (Room.HATCH_Z.x + Room.HATCH_Z.y) * 0.5
	return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(Room.WALL_X.x - 1.35, Room.SILL_Y, middle))

## Rolls the slats up into the housing; a slat above the hatch is hidden inside it.
func set_opening(amount: float) -> void:
	opening = clampf(amount, 0.0, 1.0)
	var middle := (Room.HATCH_Z.x + Room.HATCH_Z.y) * 0.5
	var hatch := Room.HATCH_TOP - Room.SILL_Y
	for index in range(slats.size()):
		var y := Room.SILL_Y + (index + 0.5) * SLAT_HEIGHT + opening * hatch
		slats[index].position = Vector3(SHUTTER_X, y, middle)
		slats[index].visible = y - SLAT_HEIGHT * 0.5 < Room.HATCH_TOP - 0.02

## Where the parcel waits on the outer ledge, just outside the shutter.
func ledge_transform() -> Transform3D:
	var outside := sill_transform()
	outside.origin.x = OUTSIDE_X
	return outside

## `sill_transform` moved along the counter by `shift`.
func counter_transform(shift: float) -> Transform3D:
	var at := sill_transform()
	at.origin.z += shift
	return at

## Where a tech's parcel lands on the counter, inside the trade slot.
func slot_transform() -> Transform3D:
	return counter_transform((Room.SLOT_Z.x + Room.SLOT_Z.y) * 0.5 - sill_transform().origin.z)

## Where the courier leaves it on the chute outside.
func chute_transform() -> Transform3D:
	var outside := slot_transform()
	outside.origin.x = OUTSIDE_X
	return outside

## Called when a job is accepted. `person` (from `Visitor.roll_person`) is the customer's
## household member bringing it, who walks it up the path saying `line`; empty for a tech's
## card, which the courier brings to the trade slot once the delay has passed.
func receive(person: Dictionary = {}, line := "") -> void:
	waited = 0.0
	if person.is_empty():
		# The trade slot does not wait for the shutter or anyone at the hatch.
		if slot_motion != null: slot_motion.kill()
		set_flap(0.0)
		box.hold_outside(chute_transform())
		state = "waiting"
		return
	if motion != null and pickup == "": motion.kill()
	box.hold_outside(ledge_transform())
	if pickup != "":
		state = "queued"
		queued = {"person": person, "line": line}
		return
	audio.stop()
	set_opening(0.0)
	state = "walking"
	box.visible = true
	visitor = spawn("Visitor")
	visitor.approaching.connect(func(): open_shutter(func(): visitor.ledge_open = true))
	visitor.arrived.connect(func():
		state = "handing"
		ring())
	visitor.released.connect(slide_in)
	visitor.visit(person, "drop", line, "sad", box)

## When a customer's card goes back: `person` comes to collect the carton (`brand` printed on
## it), looking `mood` ("happy", "neutral", "grumpy") and saying `line` at the window. False
## when the hatch is busy with a delivery, and the courier takes the card instead.
func collect(person: Dictionary, mood: String, line: String, brand := "Lotac", payment := false) -> bool:
	if person.is_empty() or state != "" or pickup != "": return false
	pickup = "walking"
	carton = make_carton(brand)
	carton.global_transform = counter_transform(CARTON_SHIFT)
	collector = spawn("Collector")
	collector.approaching.connect(func(): open_shutter(func():
		if payment: pickup = "awaiting"
		else: offer_carton()))
	collector.arrived.connect(ring)
	collector.grabbed.connect(close_after_pickup)
	var leaving := carton
	collector.gone.connect(func(): if is_instance_valid(leaving): leaving.queue_free())
	collector.visit(person, "collect", line, mood)
	return true

func spawn(id: String) -> Node3D:
	var neighbour: Node3D = Visitor.new()
	neighbour.name = id
	add_child(neighbour)
	neighbour.configure(bench.get("scenery"))
	neighbour.pace = pace()
	return neighbour

## How much faster than life a shortened `arrival_delay` runs the neighbours.
func pace() -> float:
	return maxf(1.0, ARRIVAL_DELAY / maxf(arrival_delay, 0.001))

## True while a customer is on their way up the path with the parcel (or about to set off).
func visitor_coming() -> bool:
	return state == "walking" or (state == "queued" and not queued.get("person", {}).is_empty())

## True while someone is coming for a returned card.
func collecting() -> bool:
	return pickup != ""

func _process(delta: float) -> void:
	for neighbour in [visitor, collector]:
		if is_instance_valid(neighbour): neighbour.pace = pace()
	var sale: Dictionary = bench.jobs.checkout
	if not sale.is_empty():
		if pickup == "" and state == "":
			var line := "Here you go!" if sale.method == "cash" else "Can I pay by card?"
			collect(sale.person, "neutral", line, sale.result.brand, true)
		if pickup == "awaiting" and collector.state == "waiting":
			cash.visible = sale.method == "cash"
			card.visible = not cash.visible
			face_value.text = "$%d" % sale.tender
			cash.set_meta("action", "")
			card.set_meta("action", "")
			tender.transform = counter_transform(0.8)
			if sale.taken:
				pickup = "paying"
				bench.hud.set_status("Resume payment at the cash register.")
			else:
				pickup = "giving"
				collector.clock = 0.0
				collector.player.play("hand_over", 0.2)
				tender.show()
		if pickup == "giving":
			# Use the visitor's authored reach without triggering the GPU release signal.
			var skeleton: Skeleton3D = collector.skeleton
			var grip := skeleton.global_transform * skeleton.get_bone_global_pose(collector.carry_bone).origin
			tender.global_position = grip + Vector3(0, 0.08, 0.72)
			if collector.clock >= Visitor.RELEASE_TIME:
				pickup = "sliding_payment"
				tender.position = ledge_transform().origin + Vector3(0, 0, 0.8)
				collector.player.play("idle_upright", 0.4)
				var slide := create_tween()
				slide.tween_property(tender, "transform", counter_transform(0.8), 0.45).set_trans(Tween.TRANS_SINE)
				slide.tween_callback(func():
					pickup = "paying"
					cash.set_meta("action", "cash")
					card.set_meta("action", "card")
					bench.hud.set_status("Click the %s on the counter or use the register to the left." % sale.method))
	if state == "queued" and pickup == "":
		var next := queued
		queued = {}
		state = ""
		receive(next.person, next.line)
		return
	if state != "waiting": return
	waited += delta
	if waited >= arrival_delay: post_in()

## The courier's parcel: left on the chute outside the trade slot, it rolls in, pushing the
## flap open, lands on the counter and the flap swings shut behind it.
func post_in() -> void:
	state = "posting"
	box.global_transform = chute_transform()
	box.visible = true
	if slot_motion != null: slot_motion.kill()
	slot_motion = create_tween()
	slot_motion.tween_interval(CHUTE_REST)
	slot_motion.tween_property(box, "global_transform", slot_transform(), SLOT_ROLL_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Up before the parcel's front edge reaches it, down once its back has cleared it.
	slot_motion.parallel().tween_method(set_flap, 0.0, 1.0, SLOT_ROLL_TIME * 0.3).set_delay(SLOT_ROLL_TIME * 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	slot_motion.parallel().tween_method(set_flap, 1.0, 0.0, 0.45).set_delay(SLOT_ROLL_TIME * 0.78).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	slot_motion.parallel().tween_callback(func():
		box.land_on_sill()
		if bench != null: bench.inspection.play_set_down()
		state = "closing"
		arrived.emit()).set_delay(SLOT_ROLL_TIME)
	slot_motion.tween_callback(func(): state = "")

## Swings the trade slot's flap in: 0 hanging shut, 1 pushed fully open.
func set_flap(amount: float) -> void:
	flap.rotation.z = -FLAP_OPEN * clampf(amount, 0.0, 1.0)

## Rolls the shutter up (if it is not already), then calls `done`.
func open_shutter(done: Callable) -> void:
	if is_equal_approx(opening, 1.0):
		done.call()
		return
	play_shutter(SHUTTER_OPEN)
	motion = create_tween()
	motion.tween_method(set_opening, opening, 1.0, SHUTTER_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	motion.tween_callback(done)

func close_shutter(done: Callable) -> void:
	play_shutter(SHUTTER_CLOSE)
	motion = create_tween()
	motion.tween_method(set_opening, opening, 0.0, SHUTTER_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	motion.tween_callback(done)

## From the outer ledge (or the customer's push) onto the counter, then the shutter closes.
func slide_in() -> void:
	state = "sliding"
	motion = create_tween()
	motion.tween_property(box, "global_transform", sill_transform(), SLIDE_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	motion.tween_callback(func():
		box.land_on_sill()
		if bench != null: bench.inspection.play_set_down()
		state = "closing"
		arrived.emit()
		close_shutter(func(): state = ""))

## The carton slides out onto the ledge for the collector to take.
func offer_carton() -> void:
	pickup = "offering"
	motion = create_tween()
	motion.tween_property(carton, "global_transform", ledge_transform(), SLIDE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_callback(func():
		pickup = "waiting"
		collector.offered = carton
		collector.ledge_open = true)

func close_after_pickup() -> void:
	pickup = "closing"
	close_shutter(func(): pickup = "")

func ring() -> void:
	bell_audio.stop()
	if not muted: bell_audio.play()

## True from accepting the job until the shutter is back down.
func busy() -> bool:
	return state != ""

## The box a customer's card goes home in: its retail box in the maker's colours, taped shut.
func make_carton(brand: String) -> Node3D:
	var size: Vector3 = box.box_size
	var colors := GpuStyle.palette(brand)
	var parcel := Node3D.new()
	parcel.name = "ReturnCarton"
	add_child(parcel)
	for piece in [["Carton", size, Vector3(0, size.y * 0.5, 0), Room.flat(Color(colors.box), 0.65)],
			["Band", Vector3(size.x + 0.008, size.y * 0.13, size.z + 0.008), Vector3(0, size.y * 0.43, 0), Room.flat(Color(colors.accent), 0.5)],
			["Tape", Vector3(size.x + 0.01, 0.012, 0.22), Vector3(0, size.y + 0.006, 0), Room.flat(Color("c8a868"), 0.4)]]:
		var mesh := MeshInstance3D.new()
		mesh.name = piece[0]
		var block := BoxMesh.new()
		block.size = piece[1]
		block.material = piece[3]
		mesh.mesh = block
		mesh.position = piece[2]
		parcel.add_child(mesh)
	var label := Label3D.new()
	label.name = "Brand"
	label.text = brand.to_upper()
	label.font_size = 64
	label.pixel_size = 0.006
	label.outline_size = 0
	label.modulate = Color(colors.ink)
	label.position = Vector3(0, size.y * 0.5, size.z * 0.5 + 0.004)
	parcel.add_child(label)
	return parcel

func play_shutter(stream: AudioStream) -> void:
	audio.stop()
	audio.stream = stream
	if not muted: audio.play()

func set_muted(value: bool) -> void:
	muted = value
	if muted:
		swipe_audio.stop()
		audio.stop()
		bell_audio.stop()

func _exit_tree() -> void:
	if audio != null: audio.stop()
