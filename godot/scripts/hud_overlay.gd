extends Control
## Workshop instruments, job ticket, hand controls and return receipt.
const Face = preload("res://scripts/bench_ui.gd")
const RepairJobs = preload("res://scripts/repair_jobs.gd")
const Paint = preload("res://scripts/gpu_paint.gd")
## Seconds between refreshes of the bar and the hands (the shop clock ticks every two seconds).
const REFRESH := 0.2
## How long a receipt stays up, the last RECEIPT_FADE of it fading out.
const RECEIPT_TIME := 8.0
const RECEIPT_FADE := 0.6
## How long the "+$25" beside the money stays, the second half of it fading.
const GAIN_TIME := 2.4
const PAID_COLOUR := Color("#2f8f5b")
const UNPAID_COLOUR := Color("#b4472f")
const INK := Color("#2b2b2b")
const PART_NAMES := {"fan-assembly": "Fan", "cooler-assembly": "Heatsink"}
@onready var shop_bar: VBoxContainer = %ShopBar
@onready var money: Label = %Money
@onready var funds_tag: Label = %FundsTag
@onready var clock: Label = %Clock
@onready var job_label: Label = %Job
@onready var hatch: Label = %Hatch
@onready var gain: Label = %Gain
@onready var prompt: Label = %Prompt
@onready var hands: HBoxContainer = %Hands
@onready var left_item: Label = %LeftItem
@onready var left_keys: Label = %LeftKeys
@onready var right_item: Label = %RightItem
@onready var right_keys: Label = %RightKeys
@onready var receipt: PanelContainer = %Receipt
@onready var stamp: Label = %Stamp
@onready var receipt_title: Label = %Title
@onready var lines: GridContainer = %Lines
@onready var total: Label = %Total
@onready var verdict: Label = %Verdict

var bench: Node3D
var elapsed := REFRESH
var receipt_left := 0.0
var gain_motion: Tween

func configure(world: Node3D) -> void:
	bench = world
	var bold := Face.UI.bold_font()
	for label in [money, clock, funds_tag, gain, job_label, %Price, hatch, prompt, %ActionKey, %LeftKey, %RightKey, left_item, left_keys, right_item, right_keys, %LeftQ, %LeftReturn, %RightQ, %RightReturn]:
		label.add_theme_font_override("font", bold)
		label.add_theme_color_override("font_color", Face.CREAM)
	for panel in [%Instrument, %Action, %Left, %Right]:
		panel.add_theme_stylebox_override("panel", Face.enamel())
	for key in [%ActionKey, %LeftKey, %RightKey, %LeftQ, %RightQ]: Face.cap(key)
	for label in [money, gain, funds_tag]: label.add_theme_color_override("font_color", Face.MINT)
	var paper := Face.enamel(Color("#ffe4ae"), Color("#df8654"))
	paper.set_corner_radius_all(3)
	%Ticket.add_theme_stylebox_override("panel", paper)
	%JobIcon.ink = Face.PETROL
	for label in [job_label, %Price]: label.add_theme_color_override("font_color", Face.PETROL)
	hatch.add_theme_stylebox_override("normal", Face.enamel())
	hatch.size_flags_horizontal = SIZE_SHRINK_END
	%Aim.hide()
	bench.jobs.returned.connect(show_receipt)
	if bench.delivery_window != null:
		bench.delivery_window.arrived.connect(refresh_bar)
	refresh()

func _process(delta: float) -> void:
	if receipt_left > 0.0 and visible:
		receipt_left -= delta
		receipt.modulate.a = clampf(receipt_left / RECEIPT_FADE, 0.0, 1.0)
		if receipt_left <= 0.0: receipt.hide()
	elapsed += delta
	if bench == null or elapsed < REFRESH: return
	elapsed = 0.0
	refresh()

func refresh() -> void:
	# Build view has its own panel and status line.
	visible = not bench.computer.in_use and (bench.build_view == null or not bench.build_view.active) and (bench.closeup == null or bench.closeup.mode == "")
	if not visible: return
	refresh_bar()
	refresh_hands()

# --- Shop bar -----------------------------------------------------------------------------------

func refresh_bar() -> void:
	var jobs: Node = bench.jobs
	money.text = "$%d" % jobs.balance
	funds_tag.visible = bench.shop != null and bench.shop.unlimited_funds
	clock.text = RepairJobs.clock_text(jobs.shop_minutes).right(5)
	%Daylight.symbol = "moon" if floori(jobs.shop_minutes) % 1440 >= 18 * 60 else "sun"
	var job: Dictionary = jobs.active()
	%JobIcon.visible = not job.is_empty()
	%Price.show()
	if not jobs.checkout.is_empty():
		job_label.text = "Collect " + jobs.checkout.method
		%Price.text = "$%d" % jobs.checkout.result.amount
	elif job.is_empty():
		job_label.text = "Shop PC  ·  %d jobs" % jobs.offers.size()
		%Price.hide()
	else:
		%JobIcon.symbol = Face.job_icon(job)
		job_label.text = job_title(job)
		%Price.text = "$%d" % job.pay if jobs.is_tech(job) else ("$%d" if job.get("first", false) else "~$%d") % job.quote
		if jobs.due_day(job) <= jobs.day():
			job_label.text += "  ·  " + jobs.due_text(job).replace("by end of today", "Due today")
	hatch.text = hatch_text()
	hatch.visible = hatch.text != ""

func job_title(job: Dictionary) -> String:
	if job.get("exterior_clean", false): return "Fan clean"
	if RepairJobs.is_respray(job): return Paint.paint_label(job.paint, job.get("finish", "gloss")).capitalize()
	if bench.jobs.is_tech(job): return " + ".join(RepairJobs.fault_labels(job.faults))
	return "Diagnose"

func show_action(value: String) -> void:
	%Aim.visible = value != ""
	%ActionKey.visible = value.begins_with("[E] ")
	prompt.text = value.trim_prefix("[E] ")

## Someone at the window: a parcel to fetch, a customer walking up, or one collecting.
func hatch_text() -> String:
	var window: Node3D = bench.delivery_window
	if window == null: return ""
	if not bench.jobs.checkout.is_empty():
		return "Register  ·  Left of hatch" if bench.jobs.checkout_ready() else "Customer on the way"
	var job: Dictionary = bench.jobs.active()
	var location: String = bench.delivery_box.location
	if location == "sill" and not job.is_empty():
		return "Parcel  ·  " + ("trade slot" if bench.jobs.is_tech(job) else "hatch")
	if location == "outside" and window.visitor_coming(): return "%s walking up" % job.get("customer", "Customer")
	if location == "outside" and window.state in ["handing", "sliding"] and not job.get("person", {}).is_empty():
		return "A family is at the hatch" if job.person.has("child") else "A customer is at the hatch"
	if location == "outside" and not job.is_empty(): return "Courier on the way to the trade slot"
	if window.collecting(): return "A customer is collecting at the hatch"
	return ""

# --- Hands --------------------------------------------------------------------------------------

func refresh_hands() -> void:
	hands.visible = bench.camera_rig.captured
	if not hands.visible: return
	var parcel: bool = bench.carrying_parcel()
	var held: String = bench.service.held_part
	var tool: String = bench.tools.equipped_tool
	%Left.visible = parcel or bench.inspection.held or held != ""
	%Right.visible = not parcel
	%LeftQ.visible = not parcel and tool == ""
	%LeftReturn.visible = %LeftQ.visible
	%LeftReturn.text = "Put back" if bench.inspection.held else "Refit"
	%RightQ.visible = tool != ""
	%RightReturn.visible = %RightQ.visible
	if parcel:
		%LeftIcon.symbol = "tools"
		left_item.text = "Empty box" if bench.carrying_empty_box() else "Parcel"
		%LeftKey.text = "Q"
		left_keys.text = "Put back"
		return
	%LeftIcon.symbol = "fan" if held == "fan-assembly" else "gpu"
	left_item.text = "GPU" if bench.inspection.held else PART_NAMES.get(held, held.capitalize())
	%LeftKey.text = "R"
	left_keys.text = "Inspect"
	%RightIcon.symbol = "blower" if bench.tools.blower_equipped() else "paint" if tool == "spray-gun" else "tools"
	right_item.text = String(bench.tools.NAMES.get(tool, "")).capitalize()
	if tool == "spray-gun": right_item.text = Paint.paint_label(bench.paint.gun_colour, bench.paint.gun_finish)
	right_item.visible = tool != ""
	%RightKey.text = "T"
	right_keys.text = "Tools" if tool == "" else "Swap"

# --- Receipt ------------------------------------------------------------------------------------

## The card went back (`repair_jobs.returned`): what it earned, line by line, and how it was judged.
func show_receipt(result: Dictionary) -> void:
	var paid: bool = result.paid
	stamp.text = "PAID" if paid else "NOT PAID"
	stamp.add_theme_color_override("font_color", PAID_COLOUR if paid else UNPAID_COLOUR)
	receipt_title.text = "JOB #%d  ·  %s" % [result.id, result.customer]
	for child in lines.get_children():
		lines.remove_child(child)
		child.queue_free()
	var tip: int = result.get("tip", 0)
	if not paid:
		add_line("Card still faulty", "$0")
	elif result.source == "tech":
		add_line("Posted pay", "$%d" % (result.amount - tip))
	else:
		for line in result.get("bill", {}).get("lines", []):
			add_line(line.label, "$%.2f" % (line.cents / 100.0))
	if tip > 0: add_line("Tip", "$%d" % tip)
	total.text = "+$%d" % result.amount if result.amount > 0 else "$0"
	var checks: Array[String] = []
	for check in result.get("quality", {}).get("checks", []):
		checks.append(("PASS " if check.passed else "FAIL ") + check.label)
	var stars: int = result.get("stars", 0)
	var rating := ""
	if stars > 0: rating = ("Tech rating %d/5" if result.source == "tech" else "Satisfaction %d/5") % stars
	verdict.text = "   ".join(checks) + ("\n" + rating if rating != "" else "") + "\n\"%s\"" % result.feedback
	receipt.modulate.a = 1.0
	receipt.show()
	receipt_left = RECEIPT_TIME
	if result.amount > 0: pop_gain(result.amount)

func add_line(label: String, amount: String) -> void:
	var name_label := Label.new()
	name_label.text = label
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var amount_label := Label.new()
	amount_label.text = amount
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for each in [name_label, amount_label]:
		each.add_theme_color_override("font_color", INK)
		each.add_theme_font_size_override("font_size", 13)
		lines.add_child(each)

## "+$25" beside the money, fading out.
func pop_gain(amount: int) -> void:
	if gain_motion != null: gain_motion.kill()
	gain.text = "+$%d" % amount
	gain.modulate.a = 1.0
	gain.show()
	gain_motion = create_tween()
	gain_motion.tween_property(gain, "modulate:a", 0.0, GAIN_TIME * 0.5).set_delay(GAIN_TIME * 0.5)
	gain_motion.tween_callback(gain.hide)
