extends Control
## The first-person HUD: the shop bar (money, clock, the job on the bench, the board and the
## hatch), the action prompt under the crosshair (hud.gd writes it as `interaction_hint`), what
## each hand holds with the keys that work on it, and a receipt when a card goes back. The layout
## lives in scenes/hud_overlay.tscn so it can be arranged in the editor; this script only fills
## it in from the bench's controllers.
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
## What the mouse does with each tool in the right hand.
const TOOL_USE := {
	"screwdriver": "[Click] board or screw: focus",
	"electric-screwdriver": "[Click] board or screw: focus (3x speed)",
	"screw-plate": "[Click] GPU, then fan shroud: all 4 screws",
	"air-blower": "[Hold LMB] blow   [Click] part: focus",
	"dev-blower": "[Hold LMB] blow   [Click] part: focus",
	"thermal-camera": "[Hold RMB] thermal view",
	"spudger": "[Click] GPU or heatsink: scrape",
	"ipa-wipe": "[Click] die, heatsink or fan: wipe",
	"paste-syringe": "[Click] clean die, then hold: paste",
	"fan-oiler": "[Click] detached fan: oil",
	"loupe": "[Click] GPU: gold fingers",
	"heat-gun": "[Click] GPU, then hold: heat glue",
	"suction-pen": "[Click] GPU, then hold: lift glue",
	"spray-gun": "[Click] detached fan, then hold: spray",
}

@onready var shop_bar: PanelContainer = %ShopBar
@onready var money: Label = %Money
@onready var funds_tag: Label = %FundsTag
@onready var clock: Label = %Clock
@onready var job_label: Label = %Job
@onready var job_detail: Label = %JobDetail
@onready var board: Label = %Board
@onready var hatch: Label = %Hatch
@onready var gain: Label = %Gain
@onready var prompt: Label = %Prompt
@onready var hands: PanelContainer = %Hands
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
	bench.jobs.returned.connect(show_receipt)
	if bench.delivery_window != null:
		bench.delivery_window.arrived.connect(refresh_bar)
	refresh()

func _process(delta: float) -> void:
	if receipt_left > 0.0:
		receipt_left -= delta
		receipt.modulate.a = clampf(receipt_left / RECEIPT_FADE, 0.0, 1.0)
		if receipt_left <= 0.0: receipt.hide()
	elapsed += delta
	if bench == null or elapsed < REFRESH: return
	elapsed = 0.0
	refresh()

func refresh() -> void:
	# Build view has its own panel and status line.
	visible = bench.build_view == null or not bench.build_view.active
	if not visible: return
	refresh_bar()
	refresh_hands()

# --- Shop bar -----------------------------------------------------------------------------------

func refresh_bar() -> void:
	var jobs: Node = bench.jobs
	money.text = "$%d" % jobs.balance
	funds_tag.visible = bench.shop != null and bench.shop.unlimited_funds
	clock.text = RepairJobs.clock_text(jobs.shop_minutes)
	var job: Dictionary = jobs.active()
	if not jobs.checkout.is_empty():
		job_label.text = "Payment due   $%d" % jobs.checkout.result.amount
		job_detail.text = "%s  ·  %s" % [jobs.checkout.result.customer, jobs.checkout.method.to_upper()]
	elif job.is_empty():
		job_label.text = "No job on the bench"
		job_detail.text = "Take one at the shop computer"
	else:
		job_label.text = "#%d  %s" % [job.id, job_title(job)]
		job_detail.text = "%s  ·  %s  ·  %s" % [job.customer, pay_text(job), jobs.due_text(job)]
	board.text = board_text()
	hatch.text = hatch_text()
	hatch.visible = hatch.text != ""

## What the card is in for: a tech's tagged faults, a respray's colour, or a customer's
## mystery (their note does not say what is wrong).
func job_title(job: Dictionary) -> String:
	if job.get("exterior_clean", false): return "Exterior fan clean"
	if RepairJobs.is_respray(job): return "Respray, " + Paint.paint_label(job.get("paint", ""), job.get("finish", "gloss")).to_lower()
	if bench.jobs.is_tech(job): return ", ".join(RepairJobs.fault_labels(job.faults))
	return "Diagnose and repair"

func pay_text(job: Dictionary) -> String:
	if bench.jobs.is_tech(job): return "$%d" % job.pay
	var quoted := "quote $%d" % job.get("quote", 0)
	return quoted + (", $%d billed" % bench.jobs.bill(job).dollars if job.state == "bench" else "")

func board_text() -> String:
	var jobs: Node = bench.jobs
	var equipped := 0
	for offer in jobs.offers:
		if jobs.missing_equipment(offer).is_empty(): equipped += 1
	return "Board: %d job%s, %d you have the tools for" % [jobs.offers.size(), "" if jobs.offers.size() == 1 else "s", equipped]

## Someone at the window: a parcel to fetch, a customer walking up, or one collecting.
func hatch_text() -> String:
	var window: Node3D = bench.delivery_window
	if window == null: return ""
	if not bench.jobs.checkout.is_empty():
		return "Use the register left of the hatch" if bench.jobs.checkout_ready() else "Customer coming to pay"
	var job: Dictionary = bench.jobs.active()
	var location: String = bench.delivery_box.location
	if location == "sill" and not job.is_empty():
		return "Parcel waiting at the " + ("trade slot" if bench.jobs.is_tech(job) else "hatch")
	if location == "outside" and window.visitor_coming(): return "%s is walking up to the hatch" % job.get("customer", "A customer")
	if location == "outside" and window.state in ["handing", "sliding"] and not job.get("person", {}).is_empty():
		return "A family is at the hatch" if job.person.has("child") else "A customer is at the hatch"
	if location == "outside" and not job.is_empty(): return "Courier on the way to the trade slot"
	if window.collecting(): return "A customer is collecting at the hatch"
	return ""

# --- Hands --------------------------------------------------------------------------------------

## The left hand holds the card or a lifted part, the right a tool; a parcel takes both. Q empties
## the tool hand first, so it is only offered on the left when the right is empty.
func refresh_hands() -> void:
	hands.visible = bench.camera_rig.captured and not bench.computer.in_use
	if not hands.visible: return
	if bench.carrying_parcel():
		set_hand(left_item, left_keys, "Empty box" if bench.carrying_empty_box() else "Parcel", "[E] set down   [Q] put back")
		set_hand(right_item, right_keys, "(both hands)", "")
		return
	var tool: String = bench.tools.equipped_tool
	var held: String = bench.service.held_part
	var part: String = "GPU" if bench.inspection.held else PART_NAMES.get(held, held.capitalize())
	if part == "":
		set_hand(left_item, left_keys, "Empty", "[E] pick up")
	else:
		var keys := "[R] focus   [RMB] rotate   [F] flip"
		if tool == "": keys += "   [Q] " + ("put back" if bench.inspection.held else "refit")
		set_hand(left_item, left_keys, part, keys)
	if tool == "":
		set_hand(right_item, right_keys, "Empty", "[T] tool bag")
		return
	var title: String = bench.tools.NAMES.get(tool, tool)
	title = title.left(1).to_upper() + title.substr(1)
	if tool == "spray-gun": title += " (%s)" % Paint.paint_label(bench.paint.gun_colour, bench.paint.gun_finish).to_lower()
	set_hand(right_item, right_keys, title, TOOL_USE.get(tool, "") + "\n[Q] put away   [T] swap")

func set_hand(item: Label, keys: Label, title: String, text: String) -> void:
	item.text = title
	keys.text = text
	keys.visible = text != ""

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
