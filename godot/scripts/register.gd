extends Control
## Counter close-up. Transaction state lives in RepairJobs, including partial change and keypad input.
const SIZE := Vector2(900, 538)
const PAPER := Color("fff1d3")
const INK := Color("233b36")
const GOLD := Color("efbd6d")
const MINT := Color("94e6c2")
const FONT = preload("res://assets/fonts/PermanentMarker-Regular.ttf")
const SLOT := Rect2(370, 210, 480, 118)
var bench: Node3D
var jobs: Node
var keys := {}
var dragging := false
var grab := 0.0
var travel := 0.0
var error := ""
var hover := ""
var flight: Tween
var flying := 0
var progress := 0.0
var depositing := false
const BILL_COLORS := ["b5d5ae", "acd5cf", "c9bddf", "f2cc98", "a5c8df", "ecac99"]

func configure(world: Node3D) -> void:
	bench = world
	jobs = world.jobs
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()

func open(take: bool) -> void:
	if not jobs.checkout_ready():
		bench.hud.set_status("No payment due." if jobs.checkout.is_empty() else "Wait for the customer to reach the hatch.")
		return
	bench.cancel_press()
	bench.thermal_viewer.aiming = false
	bench.camera_rig.set_captured(false)
	bench.hud.set_computer_mode(true)
	bench.camera_rig.walking_enabled = false
	error = ""
	show()
	if take: press("take")
	queue_redraw()

func leave() -> void:
	if flight != null: flight.kill()
	flying = 0
	dragging = false
	travel = 0
	hide()
	bench.hud.set_computer_mode(false)
	bench.camera_rig.set_captured(true)

func press(id: String) -> void:
	if id == "exit":
		leave()
		return
	var parts := id.split("/")
	var value := int(parts[1]) if parts.size() > 1 else 0
	error = ""
	var incoming: Array = jobs.checkout.incoming
	if not jobs.register_action(parts[0], value):
		if not incoming.is_empty(): error = "Put the $%d bill in its own slot." % incoming.front()
		else: error = "Check the change." if jobs.checkout.method == "cash" else "Enter the exact total."
	elif parts[0] == "note":
		depositing = jobs.checkout.change.is_empty()
		flying = value
		if flight != null: flight.kill()
		flight = create_tween()
		flight.tween_method(move_bill, 0.0, 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	elif id == "confirm":
		leave()
	queue_redraw()

func move_bill(t: float) -> void:
	progress = t
	if t >= 1.0: flying = 0
	queue_redraw()

func handle_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	var code: int = event.keycode
	if code == KEY_ESCAPE or code == KEY_TAB: leave()
	elif code == KEY_M: bench.hud.mute_requested.emit()
	elif jobs.checkout.swiped:
		if code >= KEY_0 and code <= KEY_9: press("digit/%d" % (code - KEY_0))
		elif code >= KEY_KP_0 and code <= KEY_KP_9: press("digit/%d" % (code - KEY_KP_0))
		elif code == KEY_BACKSPACE: press("undo")
		elif code in [KEY_ENTER, KEY_KP_ENTER]: press("confirm")

func zoom() -> float:
	return minf(1.0, minf(size.x / (SIZE.x + 30), size.y / (SIZE.y + 30)))

func origin() -> Vector2:
	return (size - SIZE * zoom()) * 0.5

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse: return
	var point: Vector2 = (event.position - origin()) / zoom()
	hover = ""
	for id in keys:
		if keys[id].has_point(point): hover = id
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if hover != "" or dragging else CURSOR_ARROW
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and jobs.checkout.method == "cash" and jobs.checkout.incoming.is_empty():
			press("undo")
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed and dragging:
				dragging = false
				if travel >= 0.92: press("swipe")
				else: error = "Swipe all the way to the right."
				travel = 0
			elif event.pressed and hover == "drag":
				dragging = true
				grab = point.x
			elif event.pressed and hover != "": press(hover)
	elif dragging:
		travel = clampf((point.x - grab) / (SLOT.size.x - 180), 0, 1)
	queue_redraw()
	accept_event()

func plate(rect: Rect2, color: Color, radius := 8) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	draw_style_box(style, rect)

func label(words: String, x: float, y: float, px: int, ink: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), words, align, width, px, ink)

func key(id: String, words: String, rect: Rect2, color: Color, px := 18) -> void:
	keys[id] = rect
	plate(Rect2(rect.position + Vector2(0, 4), rect.size), color.darkened(0.45))
	plate(rect, color.lightened(0.18) if hover == id else color)
	label(words, rect.position.x, rect.get_center().y + px * 0.35, px, INK, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)

func row(title: String, amount: int, y: float) -> void:
	label(title, 52, y, 17, INK)
	label("$%d" % amount, 50, y, 19, INK, 235, HORIZONTAL_ALIGNMENT_RIGHT)

func _draw() -> void:
	keys.clear()
	if jobs.checkout.is_empty(): return
	var sale: Dictionary = jobs.checkout
	var result: Dictionary = sale.result
	var cash: bool = sale.method == "cash"
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.06, 0.07, 0.73))
	draw_set_transform(origin(), 0, Vector2.ONE * zoom())
	plate(Rect2(Vector2(0, 7), SIZE), Color("201a18"), 20)
	plate(Rect2(Vector2.ZERO, SIZE), Color("76513a"), 20)
	plate(Rect2(8, 8, 884, 522), Color("b68253"), 16)
	plate(Rect2(14, 14, 872, 510), Color("213d3f"), 14)
	if cash:
		draw_cash(sale)
		return
	plate(Rect2(32, 35, 275, 454), PAPER, 3)
	for i in 25: draw_circle(Vector2(37 + i * 11, 489), 4, Color("213d3f"))
	draw_string(FONT, Vector2(51, 90), "BENCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 42, INK)
	label("REPAIR   /   #%d" % result.id, 52, 123, 15, INK)
	label(result.customer, 52, 154, 21, INK, 235)
	for i in 19: draw_line(Vector2(52 + i * 13, 178), Vector2(60 + i * 13, 178), INK)
	row("Repair bill", result.bill.dollars, 216)
	row("Tip", result.tip, 248)
	label("TOTAL DUE", 52, 299, 16, INK)
	label("$%d" % result.amount, 49, 352, 46, INK)
	draw_line(Vector2(52, 377), Vector2(285, 377), INK)
	label("CARD   /   USD", 52, 419, 19, INK)
	label("Whole dollars", 52, 454, 16, INK)
	label("CARD READER", 354, 73, 24, GOLD)
	key("exit", "Esc   Leave", Rect2(731, 39, 119, 40), PAPER, 15)
	plate(Rect2(348, 98, 503, 78), Color("102628"))
	if not sale.taken:
		label("Take the customer's payment", 369, 146, 21, MINT)
		key("take", "Take card", Rect2(443, 247, 310, 104), Color("94caff"), 26)
	else:
		draw_reader(sale)
	if error != "": label(error, 349, 497, 17, Color("ffb69c"))

## Fictional valley currency. The same note rotates between the counter and its well.
func bill(value: int, at: Vector2, angle: float, scale_factor := 1.0) -> void:
	var tint := Color(BILL_COLORS[jobs.DENOMINATIONS.find(value)])
	var dye := tint.darkened(0.63)
	draw_set_transform(origin() + at * zoom(), angle, Vector2.ONE * zoom() * scale_factor)
	plate(Rect2(-92, -49, 184, 98), tint, 3)
	draw_rect(Rect2(-86, -43, 172, 86), dye, false, 1.5)
	draw_rect(Rect2(-83, -40, 166, 80), dye, false)
	for x in [-59, 59]:
		for radius in range(11, 24, 3):
			draw_arc(Vector2(x, 0), radius, 0, TAU, 32, tint.darkened(0.15), 1, true)
		label("$%d" % value, x - 23, 7, 19, dye, 46, HORIZONTAL_ALIGNMENT_CENTER)
	draw_circle(Vector2.ZERO, 29, dye)
	draw_circle(Vector2.ZERO, 26, tint.lightened(0.35))
	draw_circle(Vector2(9, -10), 6, dye)
	draw_colored_polygon(PackedVector2Array([Vector2(-24, 9), Vector2(-7, -15), Vector2(3, 1),
		Vector2(10, -5), Vector2(23, 9), Vector2(16, 16), Vector2(-16, 16)]), dye)
	label("B E N C H", -46, -30, 10, dye, 92, HORIZONTAL_ALIGNMENT_CENTER)
	label("VALLEY BANK", -50, 38, 9, dye, 100, HORIZONTAL_ALIGNMENT_CENTER)
	draw_set_transform(origin(), 0, Vector2.ONE * zoom())

func draw_cash(sale: Dictionary) -> void:
	var result: Dictionary = sale.result
	var filing: bool = not sale.incoming.is_empty()
	draw_string(FONT, Vector2(38, 61), "BENCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 31, GOLD)
	label("CASH DRAWER    /    #%d    %s" % [result.id, result.customer], 178, 57, 18, PAPER, 536)
	key("exit", "Esc   Leave", Rect2(740, 28, 119, 38), PAPER, 15)
	plate(Rect2(37, 80, 301, 106), PAPER, 4)
	label("Bill  $%d     +     Tip  $%d" % [result.bill.dollars, result.tip], 53, 108, 16, INK)
	row("Total due", result.amount, 140)
	row("Cash offered", sale.tender, 169)
	plate(Rect2(351, 80, 289, 106), Color("102628"))
	label("CHANGE DUE", 370, 109, 15, MINT)
	label("$%d" % (sale.tender - result.amount), 508, 115, 27, MINT, 112, HORIZONTAL_ALIGNMENT_RIGHT)
	label("COUNTED", 370, 159, 15, GOLD)
	label("$%d" % jobs.change_total(), 508, 165, 27, GOLD, 112, HORIZONTAL_ALIGNMENT_RIGHT)
	var hand := Vector2(760, 133)
	plate(Rect2(653, 80, 209, 106), Color("132d30"))
	var held: Array = sale.incoming if filing else sale.change
	if not held.is_empty():
		var shown := mini(held.size(), 4)
		for n in range(shown - 1, -1, -1):
			var value: int = held[n] if filing else held[-1 - n]
			bill(value, hand + Vector2(4, -3) * n, n * 0.045, 0.9)
		if not sale.taken: keys.take = Rect2(653, 80, 209, 106)
	else:
		label("Change tray", 653, 139, 17, MINT, 209, HORIZONTAL_ALIGNMENT_CENTER)
	plate(Rect2(29, 199, 842, 248), Color("bb8956"), 9)
	plate(Rect2(32, 202, 836, 242), Color("67452f"), 8)
	for i in jobs.DENOMINATIONS.size():
		var value: int = jobs.DENOMINATIONS[i]
		var rect := Rect2(40 + 138 * i, 211, 130, 224)
		var id := "note/%d" % value
		if sale.taken: keys[id] = rect
		plate(rect.grow(2), GOLD if hover == id else Color("916445"))
		plate(rect, Color("251e1b"))
		var center := rect.get_center() - Vector2(0, 11)
		var thickness := clampi(4 + sale.stored.count(value) - sale.change.count(value), 1, 7)
		for layer in thickness:
			plate(Rect2(center + Vector2(-49, -92 + layer * 2), Vector2(98, 184)),
				Color("d6cdb1") if layer % 2 else Color("918674"), 3)
		bill(value, center - Vector2(0, thickness), PI / 2)
		# Brass spring clip and a fixed denomination plate below the stack.
		plate(Rect2(center.x - 22, 212, 44, 13), Color("976838"), 5)
		plate(Rect2(center.x - 20, 213, 40, 5), GOLD, 2)
		for x in [-10, 10]:
			draw_line(Vector2(center.x + x, 221), Vector2(center.x + x, 271), Color("523e2c"), 6)
			draw_line(Vector2(center.x + x, 221), Vector2(center.x + x, 271), GOLD, 3)
		plate(Rect2(center.x - 16, 266, 32, 9), Color("88613b"), 4)
		plate(Rect2(center.x - 16, 266, 32, 5), GOLD, 3)
		plate(Rect2(center.x - 42, 403, 84, 30), GOLD, 4)
		label("$%d" % value, center.x - 42, 426, 21, INK, 84, HORIZONTAL_ALIGNMENT_CENTER)
		var count: int = sale.change.count(value)
		if count:
			draw_circle(center + Vector2(42, 61), 17, INK)
			label("×%d" % count, center.x + 25, center.y + 66, 14, PAPER, 34, HORIZONTAL_ALIGNMENT_CENTER)
	if filing:
		var hint := "Click the cash above to take it."
		if sale.taken: hint = "Put the $%d bill into its slot.     %d left in hand" % [held.front(), held.size()]
		label(error if error != "" else hint, 42, 492, 20, PAPER if error == "" else Color("ffb69c"))
	else:
		label(error if error != "" else "Click a stack to take out change.", 42, 489, 17, PAPER if error == "" else Color("ffb69c"))
		key("undo", "Undo", Rect2(411, 461, 96, 42), PAPER)
		key("clear", "Clear", Rect2(518, 461, 96, 42), PAPER)
		key("confirm", "Give change", Rect2(631, 461, 227, 42), GOLD, 19)
	if flying:
		var t := progress if depositing else 1.0 - progress
		var destination := Vector2(105 + 138 * jobs.DENOMINATIONS.find(flying), 308)
		bill(flying, hand.lerp(destination, t), t * PI / 2, 0.94)

func draw_reader(sale: Dictionary) -> void:
	if not sale.swiped:
		label("Drag the card through the slot", 369, 146, 21, MINT)
		plate(SLOT, Color("122628"))
		label("SWIPE    >>>", 625, 275, 21, GOLD)
		var rect := Rect2(SLOT.position + Vector2(300 * travel, 5), Vector2(180, 108))
		keys.drag = rect
		plate(rect, Color("397bc1"))
		draw_rect(Rect2(rect.position + Vector2(0, 16), Vector2(180, 23)), Color("152b47"))
		label("DEBIT     ••••  0710", rect.position.x + 16, rect.position.y + 88, 15, Color.WHITE)
		draw_rect(Rect2(361, 328, 495, 10), GOLD)
		return
	label("Charge", 369, 145, 20, MINT)
	label("$" + ("0" if sale.digits == "" else sale.digits), 487, 150, 34, MINT, 339, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 12:
		var digit := (i + 1) % 11
		var id := "clear" if i == 9 else "undo" if i == 11 else "digit/%d" % digit
		key(id, "C" if i == 9 else "Del" if i == 11 else str(digit),
			Rect2(350 + 110 * (i % 3), 195 + 66 * floori(i / 3.0), 99, 53), PAPER if id.begins_with("digit") else GOLD, 21)
	key("confirm", "Charge", Rect2(689, 195, 160, 251), MINT, 22)
	if error == "": label("Key in the total, then press Enter.", 349, 497, 16, PAPER)
