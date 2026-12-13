extends Node
## The shop's work: repair requests on the computer's job board, the bench queue, the delivery
## box, and payment when a card goes back to its owner. Every card's faults are rolled when the
## request is posted (fault_odds() sets how many).
## Two kinds of client send cards. A referring tech has already diagnosed it: they describe the
## symptoms, tag the box with the faults they found, and pay the posted price. They rate the
## repair on its quality alone (`tech_reputation.gd`), and good repairs build the shared tech
## reputation that brings more techs into the network. A customer is a household on the
## neighbourhood map (neighbourhood.gd) and only leaves a note ("fix it"); the shop diagnoses
## it and bills a diagnosis fee, labour at the shop's rate and the materials used. The
## customer's satisfaction (`rate`) is their price satisfaction plus their time satisfaction,
## and it colours their household on the map.
## Every returned card gets a quality report (`repair_quality.gd`). A card goes back once it is
## reassembled and out of hand; nobody pays for a card that is still broken.
## Some customers want a mod rather than a repair: a respray of the fan shroud in a colour they
## name (`mod` "repaint", `paint` a gpu_paint.gd colour, `finish` gloss or matte), quoted at REPAINT_QUOTE with nothing to
## diagnose. Progression rolls them (MOD_SHARE) and opens with one.
## In first-person play a customer's card is walked to the hatch by a member of the household,
## rolled at random when the job is accepted (`job.person`), and the same person comes back to
## collect it, looking as pleased as their rating. A tech's card comes through the trade slot
## beside the hatch.
signal changed
signal notice(text: String)
## A card went back to its client; `result` is the ledger entry (the HUD's receipt reads it).
signal returned(result: Dictionary)

const RepairStatus = preload("res://scripts/repair_status.gd")
const Thermal = preload("res://scripts/gpu_thermal.gd")
const GpuStyle = preload("res://scripts/gpu_style.gd")
const Materials = preload("res://scripts/bill_of_materials.gd")
const Neighbourhood = preload("res://scripts/neighbourhood.gd")
const AudioMix = preload("res://scripts/audio_mix.gd")
const Visitor = preload("res://scripts/visitor.gd")
const Quality = preload("res://scripts/repair_quality.gd")
const TechReputation = preload("res://scripts/tech_reputation.gd")
const Paint = preload("res://scripts/gpu_paint.gd")
## A cash register rings up every paid return; a tip adds a short happy motif just after it.
const KACHING = preload("res://assets/sounds/payment_kaching.wav")
const TIP_SOUND = preload("res://assets/sounds/payment_tip.wav")
const KACHING_GAIN_DB := -6.0
const TIP_GAIN_DB := -8.0
const TIP_DELAY := 0.45
## Accepted cards not yet returned. One bench for now, so one card.
const MAX_QUEUE := 1
## Requests on the board with the first zone open; each further zone adds one.
const OFFER_COUNT := 3
const STARTING_BALANCE := 100
## Faults per card: P(k) = (1 - r) * r^(k - 1) / (1 - r^n) for k = 1..n, n = fault types. Each
## extra fault is r times as likely as one fewer, so adding fault types makes the worst cards
## rarer still. r = (1 + sqrt(37)) / 18 puts 3 of 3 faults at exactly 10%: 64.6% / 25.4% / 10%.
const FAULT_RATIO := 0.39348681
## A tech pays each diagnosed fault's price. A customer is billed this fee for diagnosis, plus
## labour and materials; the same fee plus the fault prices is their quote, what they expect
## to pay.
const DIAGNOSIS_FEE := 20
const DUST_ARTIFACTS := "After ten minutes of gaming I get coloured sparkles and blocks all over the screen."
const FAULTS := {
	"dust": {"pay": 40, "label": "Dust", "persists": "it still runs hot and the fan roars",
		"symptoms": ["It gets really hot and the fan roars as soon as a game starts.",
			DUST_ARTIFACTS,
			"The fan is loud under load and games start stuttering."]},
	"paste": {"pay": 60, "label": "Dried paste", "persists": "it still slows to a crawl once it warms up",
		"symptoms": ["Games run fine for a few minutes, then the frame rate falls off a cliff.",
			"It starts smooth but turns into a slideshow once it warms up.",
			"My benchmark score halves after the first run."]},
	"bearing": {"pay": 45, "label": "Dry bearing", "persists": "the fan still grinds",
		"symptoms": ["There's a grinding, rattling noise coming from the fan.",
			"The fan makes a scraping sound like a coffee grinder, worse when it spins up.",
			"It started making a gritty buzzing noise last week."]}}
## Faults the board does not roll yet (no repair exists) but a customer would still notice.
const UNROLLED := {"connector": {"persists": "the screen still cuts out"}}
## A mod left unfinished, as the customer puts it.
const UNFINISHED := {"paint": {"persists": "the fan isn't the paint I asked for"}}
## Share of progression's rolled requests that are resprays, and what one is quoted at: about a
## tagged dust job's pay. A respray bills labour and paint, with no diagnosis.
const MOD_SHARE := 0.2
const REPAINT_QUOTE := 40
const REPAINT_NOTES := ["Can you spray the fan shroud %s? Want it to match my case.", "Paint the fan %s please!",
	"My kid wants the fan %s. Can you respray it?", "Respray the fan cover %s, ta", "Fan shroud in %s. Make it look fast!"]
const MODEL := "710 2GB low-profile"
## Share of requests referred by techs. The opening board's first request is always one, so
## the first card arrives tagged with its faults: the soft tutorial.
const TECH_SHARE := 0.5
## A new game opens on its first customer (`welcome`): before anything else, someone from the
## shop's street walks a card with a dusty fan up to the hatch, saying what is wrong, for the
## blower the shop starts with. It is billed at a fixed price, and a same-day return always
## tips, so the first card ends with a smile.
const FIRST_PRICE := 30
const FIRST_NOTES := ["The fan roars like a hairdryer and it's caked in dust. Can you blow it clean?",
	"It gets really hot and the fan is full of fluff. Could you blow it out?",
	"The fan sounds like a jet engine and it's furry with dust. Can you clean it?"]
const NOTES := ["fix it", "pls fix", "It's broken. Fix it please!", "doesn't work right. fix?",
	"My son says it's the graphics card. Can you fix it?", "FIX ASAP!!", "Something is off with it. Thanks",
	"games are bad now. fix pls", "it's acting up, sort it out?"]
## Shop clock: play time runs at this many shop minutes per real second, from 09:00 on day 1,
## so the 09:00-21:00 working day takes 24 real minutes. Leaving through the front door skips
## to 09:00 on the next day (`start_next_day`); deadlines keep counting overnight.
const SHOP_MINUTES_PER_SECOND := 0.5
const OPENING_MINUTE := 9 * 60
const CLOSING_MINUTE := 21 * 60
## Labour is billed in started quarter hours at the shop's rate (set on the bench page). The
## default rate was rescaled with the clock (it used to run at 0.25), so a real minute of work
## bills the same as before.
const BILL_INCREMENT := 15
const DEFAULT_LABOR_RATE := 20
const LABOR_STEP := 5
const LABOR_RANGE := Vector2i(10, 150)
## Satisfaction is out of 5. Price: every full step of this fraction billed over the quote costs
## one. Time: every client expects the card back within this many shop days of accepting it
## (by the end of the next day); each day later costs a customer one (a tech two).
const OVERCHARGE_STEP := 0.10
const EXPECTED_DAYS := 1
## A same-day return either earns a tip (this share of the bill, rolled in the range) or raises
## satisfaction by one or two, half the time each.
const SAME_DAY_TIP_CHANCE := 0.5
const TIP_SHARE := Vector2(0.1, 0.25)
const MIN_TIP := 2
## How a customer remembers each fault after it was put right.
const REMEMBERED := {"dust": "clogged fan", "paste": "dried paste", "bearing": "grinding fan", "connector": "flaky connector", "paint": "fan respray"}
## Reproducible boards (`reseed`). Launched with `-- --seed=N`, every job roll comes from N: the
## board, faults, brands, symptoms, notes, households, people, tips and each card's dust.
## `-- --ladder` posts LADDER's cards first, easiest first, then rolls as usual; it seeds with
## LADDER_SEED unless --seed is given.
const LADDER_SEED := 1041
## Progressively harder cards: one fault, two, all three, then all three on a customer's
## megacorp card with its fan screws glued shut.
const LADDER := [
	{"faults": ["dust"], "source": "tech"},
	{"faults": ["dust", "paste"], "source": "tech"},
	{"faults": ["dust", "paste", "bearing"], "source": "tech"},
	{"faults": ["dust", "paste", "bearing"], "source": "customer", "glued": true}]

var bench: Node3D
var box: Node3D
var rng := RandomNumberGenerator.new()
var balance := STARTING_BALANCE
## Shop minutes since midnight of day 1.
var shop_minutes := float(OPENING_MINUTE)
## Dollars per hour billed to customers.
var labor_rate := DEFAULT_LABOR_RATE
var offers: Array[Dictionary] = []
## Accepted jobs. state: "boxed" (delivery box on the desk) or "bench" (card unpacked).
var queue: Array[Dictionary] = []
## Returned jobs, newest first.
var ledger: Array[Dictionary] = []
var last_result: Dictionary = {}
## Why the last return attempt was refused, shown on the portal until the next change.
var last_refusal := ""
var next_id := 1041
var busy := false
var brand_bag: Array[String] = []
var last_brand := ""
## The households the shop works for and how far its influence reaches.
var neighbourhood := Neighbourhood.new()
## The techs who refer work and the shop's shared standing with them.
var techs := TechReputation.new()
## Megacorp cards arrive glued shut only in progression play; fixtures opt in per job.
var megacorp_glue := false
## The last customer rolled, so the next one looks different.
var last_person := {}
## Frozen invoice and register inputs. No wallet or ledger entry until the till confirms.
var checkout := {}
const DENOMINATIONS := [1, 2, 5, 10, 20, 50]
## LADDER cards not posted yet; the board takes these before rolling.
var ladder_left: Array = []
var kaching_audio: AudioStreamPlayer
var tip_audio: AudioStreamPlayer
var muted := false

## Product play starts with an empty bench. Fixtures keep the original three-fault card on
## the bench as a walk-in job.
func configure(world: Node3D, delivery_box: Node3D, empty_bench: bool) -> void:
	bench = world
	box = delivery_box
	rng.randomize()
	var args := OS.get_cmdline_user_args()
	if "--ladder" in args: ladder_left = LADDER.duplicate(true)
	var seeded := LADDER_SEED if "--ladder" in args else -1
	for arg in args:
		if arg.begins_with("--seed=") and arg.get_slice("=", 1).is_valid_int(): seeded = arg.get_slice("=", 1).to_int()
	if seeded >= 0:
		rng.seed = seeded
		bench.cleaning.dust_rng.seed = seeded
	megacorp_glue = bench.progression_enabled
	kaching_audio = AudioStreamPlayer.new()
	kaching_audio.name = "PaymentSound"
	kaching_audio.stream = KACHING
	kaching_audio.volume_db = KACHING_GAIN_DB
	kaching_audio.bus = AudioMix.PAYMENT
	add_child(kaching_audio)
	tip_audio = AudioStreamPlayer.new()
	tip_audio.name = "TipSound"
	tip_audio.stream = TIP_SOUND
	tip_audio.volume_db = TIP_GAIN_DB
	tip_audio.bus = AudioMix.TIP
	add_child(tip_audio)
	post_board()
	if empty_bench:
		bench.gpu.visible = false
	else:
		var walk_in := make_job(FAULTS.keys(), "customer")
		walk_in.dusty = bench.cleaning.PARTS.duplicate()
		walk_in.customer = "Walk-in"
		walk_in.home = ""
		walk_in.glued = []
		walk_in.state = "bench"
		walk_in.accepted_at = shop_minutes
		walk_in.unboxed_at = shop_minutes
		queue.append(walk_in)
		bench.gpu_style.apply_brand(walk_in.brand)
	bench.paste.consumed.connect(record_use)
	bench.bearing.consumed.connect(record_use)
	bench.paint.consumed.connect(record_use)
	changed.emit()

## The opening board. Progression opens on the starter jobs (the blower-only clean, a tech's
## paste card that needs only its tools, and a customer's respray); otherwise the first request
## is a tech referral. A ladder replaces either with its cards.
func post_board() -> void:
	offers.clear()
	if bench.progression_enabled and ladder_left.is_empty():
		offers.append(make_exterior_job())
		# The early tech card needs only its tools: never glued, even on a megacorp card.
		var paste_card := make_job(["paste"], "tech")
		paste_card.glued = []
		offers.append(paste_card)
		var respray := make_repaint_job()
		offers.append(respray if not respray.is_empty() else make_job(["bearing"], "customer"))
	while offers.size() < offer_count():
		offers.append(make_job([], "tech" if offers.is_empty() and ladder_left.is_empty() else ""))

## Starts the board over from `value`: the same seed posts the same requests in the same order,
## and they come in with the same dust. With `ladder`, LADDER's cards come first. Only between
## jobs, so nothing on the bench is lost.
func reseed(value: int, ladder := false) -> bool:
	if not queue.is_empty() or not checkout.is_empty(): return false
	rng.seed = value
	bench.cleaning.dust_rng.seed = value
	brand_bag.clear()
	last_brand = ""
	last_person = {}
	next_id = 1041
	ladder_left = LADDER.duplicate(true) if ladder else []
	post_board()
	last_refusal = ""
	changed.emit()
	return true

## The next LADDER card as a request; `job.ladder` is its step, from 1. Only the last step comes
## glued, and on a megacorp card.
func next_rung() -> Dictionary:
	var rung: Dictionary = ladder_left.pop_front()
	var job := make_job(rung.faults, rung.source)
	job.ladder = LADDER.size() - ladder_left.size()
	job.glued = []
	if rung.get("glued", false):
		job.brand = Neighbourhood.MEGACORP
		job.model = job.brand + " " + MODEL
		job.glued = bench.service.fan_screws.duplicate()
	return job

func _process(delta: float) -> void:
	shop_minutes += delta * SHOP_MINUTES_PER_SECOND

## The shop closes for the night and opens again at the next 09:00. Cards, parcels and
## deadlines are left as they were.
func start_next_day() -> void:
	var opening := floorf(shop_minutes / 1440.0) * 1440.0 + OPENING_MINUTE
	if opening <= shop_minutes: opening += 1440.0
	shop_minutes = opening
	changed.emit()

## 1 on the first day.
func day() -> int:
	return floori(shop_minutes) / 1440 + 1

## Material a service controller used, charged to the card on the bench.
func record_use(item: String, quantity: float) -> void:
	var job := active()
	if job.is_empty() or job.state != "bench": return
	job.bom.add(item, quantity)

## P(k faults) for k = 1..n.
static func fault_odds(n: int) -> Array[float]:
	var odds: Array[float] = []
	var total := (1.0 - pow(FAULT_RATIO, n)) / (1.0 - FAULT_RATIO)
	for k in range(1, n + 1):
		odds.append(pow(FAULT_RATIO, k - 1) / total)
	return odds

func roll_faults() -> Array[String]:
	var kinds: Array = FAULTS.keys()
	var odds := fault_odds(kinds.size())
	var count := kinds.size()
	var roll := rng.randf()
	for k in range(odds.size()):
		roll -= odds[k]
		if roll < 0.0:
			count = k + 1
			break
	# Which faults is uniform: shuffle with the job RNG so a seed reproduces the board.
	var order := kinds.duplicate()
	for index in range(order.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var swap = order[index]
		order[index] = order[other]
		order[other] = swap
	var picked: Array[String] = []
	for kind in kinds:
		if order.find(kind) < count: picked.append(kind)
	return picked

func next_brand() -> String:
	if brand_bag.is_empty():
		brand_bag.assign(GpuStyle.BRANDS)
		for index in range(brand_bag.size() - 1, 0, -1):
			var other := rng.randi_range(0, index)
			var swap := brand_bag[index]
			brand_bag[index] = brand_bag[other]
			brand_bag[other] = swap
		if brand_bag.back() == last_brand:
			var swap := brand_bag[0]
			brand_bag[0] = brand_bag[-1]
			brand_bag[-1] = swap
	last_brand = brand_bag.pop_back()
	return last_brand

## A request. source: "tech" (diagnosed, tagged, fixed pay) or "customer" (a note, billed);
## empty rolls it with TECH_SHARE. `customer` is whoever the card goes back to. A customer card
## comes from a household in the shop's zone (`home`); a rolled customer becomes a tech
## referral when no household is free to call.
func make_job(faults: Array = [], source := "") -> Dictionary:
	if faults.is_empty() and source == "" and not ladder_left.is_empty(): return next_rung()
	if faults.is_empty() and source == "" and bench.progression_enabled and rng.randf() < MOD_SHARE:
		var respray := make_repaint_job()
		if not respray.is_empty(): return respray
	var kinds: Array[String] = []
	kinds.assign(faults if not faults.is_empty() else roll_faults())
	var rolled := source == ""
	if rolled: source = "tech" if rng.randf() < TECH_SHARE else "customer"
	var household: Dictionary = {}
	if source == "customer":
		household = neighbourhood.pick(busy_homes(), rng, true)
		if household.is_empty() and rolled: source = "tech"
	var fault_pay := 0
	var dusty: Array = bench.cleaning.pick_dusty() if "dust" in kinds else []
	var symptoms: Array[String] = []
	for kind in kinds:
		fault_pay += FAULTS[kind].pay
		var lines: Array = FAULTS[kind].symptoms
		if kind == "dust" and not Thermal.can_show_artifacts(dusty):
			lines = lines.duplicate()
			lines.erase(DUST_ARTIFACTS)
		symptoms.append(lines[rng.randi_range(0, lines.size() - 1)])
	var brand := next_brand()
	var glued: Array = []
	if megacorp_glue and brand == Neighbourhood.MEGACORP:
		glued = neighbourhood.glue_roll(rng, bench.service.fan_screws, bench.service.cooler_screws)
	var job := {"id": next_id, "source": source, "brand": brand, "model": brand + " " + MODEL, "faults": kinds,
		"state": "offer", "bom": Materials.new(), "accepted_at": -1.0, "unboxed_at": -1.0, "glued": glued, "home": ""}
	if not dusty.is_empty(): job.dusty = dusty
	if source == "tech":
		job.merge({"pay": fault_pay, "complaint": " ".join(symptoms)})
		refer(job, techs.pick(rng))
	else:
		job.merge({"customer": household.get("resident", "Walk-in"), "home": household.get("id", ""), "pay": 0,
			"complaint": NOTES[rng.randi_range(0, NOTES.size() - 1)], "quote": DIAGNOSIS_FEE + fault_pay}, true)
	next_id += 1
	return job

## A household wants its working card's fan shroud resprayed in a colour and finish from
## gpu_paint.gd, for the fixed REPAINT_QUOTE. Never glued: the owner has had it open before.
## Empty when no household is free to ask.
func make_repaint_job() -> Dictionary:
	var household := neighbourhood.pick(busy_homes(), rng, true)
	if household.is_empty(): return {}
	var colours: Array = Paint.COLOURS.keys()
	var paint: String = colours[rng.randi_range(0, colours.size() - 1)]
	var finishes: Array = Paint.FINISHES.keys()
	var finish: String = finishes[rng.randi_range(0, finishes.size() - 1)]
	var note: String = REPAINT_NOTES[rng.randi_range(0, REPAINT_NOTES.size() - 1)] % Paint.paint_label(paint, finish)
	var brand := next_brand()
	var none: Array[String] = []
	var job := {"id": next_id, "source": "customer", "mod": "repaint", "paint": paint, "finish": finish, "brand": brand, "model": brand + " " + MODEL,
		"faults": none, "state": "offer", "bom": Materials.new(), "accepted_at": -1.0, "unboxed_at": -1.0, "glued": [],
		"home": household.get("id", ""), "customer": household.get("resident", "Walk-in"), "pay": 0, "complaint": note, "quote": REPAINT_QUOTE}
	next_id += 1
	return job

static func is_respray(job: Dictionary) -> bool:
	return job.get("mod", "") == "repaint"

## Makes a tech job `tech`'s referral ([signature, shop] from `TechReputation.NETWORK`).
static func refer(job: Dictionary, tech: Array) -> void:
	job.customer = TechReputation.title(tech)
	job.signature = tech[0]

## Households with a card on the board or the bench already.
func busy_homes() -> Array:
	var ids: Array = []
	for job in offers + queue:
		if job.get("home", "") != "": ids.append(job.home)
	return ids

## Requests the board shows: more as the shop's zone grows and techs join its network.
func offer_count() -> int:
	return OFFER_COUNT + neighbourhood.unlocked - 1 + techs.extra_slots()

## Where a customer lives, for the board and bench pages; empty for techs and walk-ins.
func home_text(job: Dictionary) -> String:
	var household := neighbourhood.home(job.get("home", ""))
	return "" if household.is_empty() else neighbourhood.zone_name(household.zone)

func is_tech(job: Dictionary) -> bool:
	return job.get("source", "") == "tech"

## Fault names as a tech writes them on the tag.
static func fault_labels(faults: Array) -> Array[String]:
	var labels: Array[String] = []
	for kind in faults: labels.append(FAULTS[kind].label if FAULTS.has(kind) else String(kind).capitalize())
	return labels

func active() -> Dictionary:
	return queue[0] if not queue.is_empty() else {}

func slots_used() -> int:
	return queue.size() + int(not checkout.is_empty())

func bench_full() -> bool:
	return slots_used() >= MAX_QUEUE

## The first customer's card (FIRST_PRICE): a household's exterior fan clean, needing only the
## starter blower, at a fixed price that is also the quote.
func make_first_customer() -> Dictionary:
	var job := make_job(["dust"], "customer")
	job.erase("dusty")
	job.merge({"exterior_clean": true, "glued": [], "first": true, "fixed_price": FIRST_PRICE, "quote": FIRST_PRICE,
		"complaint": FIRST_NOTES[rng.randi_range(0, FIRST_NOTES.size() - 1)]}, true)
	return job

## A new game's opening: the first customer is already coming up the garden path with their card,
## accepted for the player. Only on an empty bench with nothing returned yet.
func welcome() -> void:
	if not queue.is_empty() or not ledger.is_empty() or not checkout.is_empty(): return
	var job := make_first_customer()
	job.state = "boxed"
	job.accepted_at = shop_minutes
	queue.append(job)
	send_for(job)
	# After the refresh, so the room's status line keeps this greeting.
	changed.emit()
	var from := home_text(job)
	notice.emit("Your first customer: %s%s is bringing a card up the garden path. Meet them at the delivery hatch under the window." % [
		job.customer, " from " + from if from != "" else ""])

## A steady source of work that needs only the starter blower. Internal surfaces are clean.
func make_exterior_job() -> Dictionary:
	var job := make_job(["dust"], "tech")
	job.erase("dusty")
	job.exterior_clean = true
	# Nothing is opened, so a glued card would make no difference.
	job.glued = []
	job.pay = 25
	job.complaint = "Exterior fan clean only. Internals checked: no disassembly needed. Blow the dust off the fan and return it."
	return job

func missing_equipment(job: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	if bench.shop != null: missing.assign(bench.shop.missing_for(job))
	return missing

func accept(id: int) -> bool:
	if not checkout.is_empty():
		notice.emit("Finish the customer payment at the register first.")
		return false
	if bench_full():
		notice.emit("The bench is full. Return the current card before taking another job.")
		return false
	for index in range(offers.size()):
		if offers[index].id != id: continue
		var job: Dictionary = offers[index]
		var missing := missing_equipment(job)
		if not missing.is_empty():
			notice.emit("Job locked. Required: %s. Visit the PC shop." % ", ".join(missing))
			return false
		job.state = "boxed"
		job.accepted_at = shop_minutes
		queue.append(job)
		offers[index] = make_exterior_job() if job.get("exterior_clean", false) else make_job()
		last_refusal = ""
		var tech := is_tech(job)
		var regular := send_for(job)
		var hatch: Node3D = bench.get("delivery_window")
		notice.emit((("Job #%d accepted. %s's card is ready on the counter by the trade slot beside the delivery hatch." if tech else
			"Job #%d accepted. %s is bringing the card up the path to the delivery hatch under the window.") % [job.id, job.customer]
			if hatch != null else "Job #%d accepted. %s's card is boxed on the repair desk." % [job.id, job.customer])
			+ ("" if regular == "" else " " + regular))
		changed.emit()
		return true
	return false

## Sends for an accepted card: a customer's household picks who walks it up to the hatch saying
## their note, a tech's comes through the trade slot. First-person play receives it at the
## window; legacy fixtures keep the desk drop. Returns how a regular is greeted ("" otherwise).
func send_for(job: Dictionary) -> String:
	var tech := is_tech(job)
	var regular := regular_text(job)
	if not tech: roll_person(job)
	var hatch: Node3D = bench.get("delivery_window")
	pack(job, hatch == null)
	if hatch != null: hatch.receive({} if tech else job.person, "" if tech else speech(job.complaint, regular != ""))
	return regular

## Packs the card's box: its label and paperwork (the tech's tag or the customer's note). With
## `drop` it falls onto its desk spot; a loaded game sets it there at once.
func pack(job: Dictionary, drop := true) -> void:
	var tech := is_tech(job)
	box.deliver("JOB #%d  /  %s\n710  /  2GB DDR3\nANTI-STATIC PACKED" % [job.id, job.customer], job.brand,
		fault_labels(job.faults) if tech else [], "" if tech else job.complaint, job.get("signature", ""), drop)

## The welcome family and a third of the other homes come as a pair. Keep the same
## pair for repeat business. Give the child a separate RNG so it doesn't reroll jobs.
func roll_person(job: Dictionary) -> void:
	var household := neighbourhood.home(job.get("home", ""))
	job.person = Visitor.roll_person(rng, household.get("family", ""), last_person)
	if household.has("parent"):
		job.person = household.parent.duplicate(true)
	elif not household.is_empty() and (job.get("first", false) or household.id.hash() % 3 == 0):
		job.person.child = Visitor.school_child(job.person)
		household.parent = job.person.duplicate(true)
	last_person = job.person
	if not household.is_empty(): job.customer = job.person.name

## A note as the customer says it at the window; regulars say hello first.
static func speech(note: String, regular := false) -> String:
	var said := note.left(1).to_upper() + note.substr(1)
	return ("Hi again! " if regular else "") + said

## How a household that has been before is greeted: who came last time and what happened to
## their card, or empty for a first visit.
func regular_text(job: Dictionary) -> String:
	var household := neighbourhood.home(job.get("home", ""))
	var visits: Array = household.get("visits", [])
	if visits.is_empty(): return ""
	var last: Dictionary = visits.back()
	var ago: int = day() - last.day
	var when: String = "today" if ago <= 0 else "yesterday" if ago == 1 else "%d days ago" % ago
	if last.faults == ["paint"]:
		return "%s again: you resprayed %s's card %s." % [household.resident, last.name, when] if last.fixed else \
			"%s again: %s's card went back without the paint they asked for %s." % [household.resident, last.name, when]
	if not last.fixed: return "%s again: %s's card went back still broken %s." % [household.resident, last.name, when]
	var what: Array[String] = []
	for kind in last.faults: what.append(REMEMBERED.get(kind, String(kind)))
	return "%s again: you fixed %s's %s %s." % [household.resident, last.name, " and ".join(what), when]

## The face a customer pulls when they collect: from the job and their rating.
static func mood_for(paid: bool, stars: int) -> String:
	if not paid or stars <= 2: return "grumpy"
	return "neutral" if stars == 3 else "happy"

## One click opens the box; the card lifts out into the holder carrying its rolled faults.
func unbox() -> void:
	var job := active()
	if busy or job.is_empty() or job.state != "boxed" or box.location != "desk" or box.moving: return
	busy = true
	changed.emit()
	await box.open()
	bench.gpu_style.apply_brand(job.brand)
	apply_faults(job.faults, job.get("exterior_clean", false), job.get("glued", []), job.get("paint", ""), job.get("finish", "gloss"), dusty_parts(job))
	var gpu: Node3D = bench.gpu
	var home: Transform3D = gpu.get_parent().global_transform * bench.inspection.home
	var bounds: AABB = home * preload("res://scripts/asset_contract.gd").bounds_in(gpu)
	var cradle: Vector3 = box.cradle_point()
	var offset := cradle - bounds.get_center()
	offset.y = cradle.y - bounds.position.y
	var start := Transform3D(home.basis, home.origin + offset)
	gpu.global_transform = start
	gpu.visible = true
	var motion := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(gpu, "global_transform", Transform3D(home.basis, start.origin + Vector3(0, box.box_size.y + 0.5, 0)), 0.35)
	motion.tween_property(gpu, "global_transform", home, 0.5)
	await motion.finished
	gpu.global_transform = home
	bench.inspection.play_set_down()
	await bench.park_delivery_box()
	job.state = "bench"
	job.unboxed_at = shop_minutes
	busy = false
	notice.emit("Card unboxed and in the holder. " + ("%s found: %s. \"%s\"" % [job.customer, ", ".join(fault_labels(job.faults)), job.complaint]
		if is_tech(job) else "%s's note says: \"%s\"" % [job.customer, job.complaint]))
	changed.emit()

## Preserve the posted pattern. An older boxed referral may already promise artifacts.
func dusty_parts(job: Dictionary) -> Array:
	if "dust" not in job.faults or job.get("exterior_clean", false): return []
	if not job.has("dusty"):
		job.dusty = ["fan-assembly", "cooler-assembly"] if DUST_ARTIFACTS in job.complaint else bench.cleaning.pick_dusty()
	return job.dusty

## Lays out the card's faults; everything not rolled starts healthy. `glued` lists the screws a
## megacorp sealed under glue; `paint` and `finish` are what a respray asked for (else the shroud
## keeps its brand plastic); `dusty` the parts a dust fault coats (every part when empty). The
## brand must already be applied.
func apply_faults(faults: Array, exterior_only := false, glued: Array = [], paint := "", finish := "gloss", dusty: Array = []) -> void:
	bench.glue.set_sealed(glued)
	bench.paint.set_job(paint, finish)
	bench.cleaning.reset_dust("dust" in faults, exterior_only, dusty)
	if "paste" in faults: bench.paste.reset_dried()
	else: bench.paste.set_fresh()
	if "bearing" in faults: bench.bearing.set_dry()
	else: bench.bearing.set_oiled()
	bench.connector.set_state("ok")
	for reading in ["memory_c", "core_c", "cooler_c"]:
		bench.thermal.set(reading, Thermal.AMBIENT)

## What the customer would still find wrong, in FAULTS order.
func problems() -> Array[String]:
	var found: Array[String] = []
	if not bench.cleaning.celebrated: found.append("dust")
	var paste: Node = bench.paste
	if paste.dried or not paste.seated or paste.quality < RepairStatus.GOOD_CONTACT: found.append("paste")
	if bench.bearing.dry or not bench.bearing.opened.is_empty(): found.append("bearing")
	if bench.connector.state != "ok": found.append("connector")
	if not bench.paint.satisfied(): found.append("paint")
	return found

## How a client describes a problem still there when the card comes back.
static func persists(kind: String) -> String:
	for table in [FAULTS, UNROLLED, UNFINISHED]:
		if table.has(kind): return table[kind].persists
	return "it's still not right"

## Empty when the card can go back; otherwise what still has to happen first.
func return_block() -> String:
	var job := active()
	if not checkout.is_empty(): return "Finish the payment at the register."
	if job.is_empty(): return "There is no card on the bench."
	if job.state != "bench": return "Unbox the card first."
	if busy: return "Wait for the card to settle."
	if bench.testing_station.installed or bench.testing_station.moving: return "Take the card off the test board first."
	var service: Node = bench.service
	if service.busy or not service.turns.is_empty(): return "Finish tightening every screw before returning the card."
	if service.held_part != "" or not service.removed.is_empty() or not service.cable_connected:
		return "Reassemble the card and reconnect the fan cable first."
	if bench.inspection.held or bench.inspection.moving: return "Set the card down first."
	return ""

## The courier collects the card. A tech pays the posted price and a customer pays the bill,
## each only if it works. The repair's quality report is kept with the result; a customer rates
## price and time, a tech rates quality and adds good repairs to the shop's tech reputation.
func return_card() -> Dictionary:
	var reason := return_block()
	if reason != "":
		last_refusal = reason
		notice.emit(reason)
		changed.emit()
		return {}
	var labor := labor_minutes(active())
	var turnaround := delivery_minutes(active())
	var days := days_taken(active())
	var invoice := {} if is_tech(active()) else bill(active())
	var job: Dictionary = queue.pop_front()
	var left := problems()
	var paid := left.is_empty()
	var amount: int = (job.pay if is_tech(job) else invoice.dollars) if paid else 0
	var complaints: Array[String] = []
	for kind in left: complaints.append(persists(kind))
	var said := " and ".join(complaints)
	var feedback: String = "Works perfectly, thanks!" if paid else said.left(1).to_upper() + said.substr(1) + "."
	var quality := Quality.assess(left, days, EXPECTED_DAYS)
	var stars := 0
	var tip := 0
	var joined: Array = []
	if is_tech(job):
		var verdict := TechReputation.rate(quality)
		stars = verdict.stars
		if paid: feedback = " ".join(verdict.remarks)
		joined = techs.record(quality)
	else:
		var rating := rate(paid, invoice.dollars, job.quote, days, rng, job.get("first", false))
		stars = rating.stars
		tip = rating.tip
		if paid: feedback = ("Looks brilliant! " if is_respray(job) else "Works perfectly! ") + " ".join(rating.remarks)
	amount += tip
	var result := {"id": job.id, "source": job.source, "customer": job.customer, "brand": job.brand, "model": job.model,
		"paid": paid, "amount": amount, "tip": tip, "left": left, "faults": job.faults, "feedback": feedback, "stars": stars,
		"bill": invoice, "materials": job.bom.lines(), "labor_minutes": labor, "turnaround": turnaround, "days": days,
		"home": job.get("home", ""), "quality": quality}
	last_refusal = ""
	bench.cleaning.end()
	bench.gpu.visible = false
	box.take_away()
	# The customer who brought it comes back for it; otherwise the courier takes it.
	var collecting := false
	var hatch: Node3D = bench.get("delivery_window")
	if hatch != null and not is_tech(job) and not job.get("person", {}).is_empty():
		if paid and amount > 0:
			# Keep tender selection independent of board and tip rolls.
			var roll := ("%s/%d/%s" % [rng.seed, job.id, job.customer]).hash()
			var cash := roll % 2 == 0
			var unit: int = [5, 10, 20, 50][(roll >> 1) % 4]
			var tender := amount + unit - amount % unit if cash else 0
			checkout = {"result": result, "person": job.person, "first": job.get("first", false),
				"day": day(), "respray": is_respray(job), "method": "cash" if cash else "card",
				"tender": tender, "taken": false, "incoming": bills_for(tender), "stored": [],
				"change": [], "swiped": false, "digits": ""}
			changed.emit()
			notice.emit("%s is coming to pay $%d. Meet them at the register left of the hatch." % [job.customer, amount])
			return {"pending": true, "id": job.id, "paid": false}
		collecting = hatch.collect(job.person, mood_for(paid, stars), "Hm. " + feedback, job.brand)
	return post_return(result, job.get("person", {}), day(), is_respray(job), job.get("first", false), joined, collecting)

func checkout_ready() -> bool:
	return not checkout.is_empty() and bench.delivery_window.pickup == "paying"

static func bills_for(amount: int) -> Array:
	var notes := []
	for i in range(DENOMINATIONS.size() - 1, -1, -1):
		var bill: int = DENOMINATIONS[i]
		while amount >= bill:
			notes.append(bill)
			amount -= bill
	return notes

func change_total() -> int:
	var total := 0
	for note in checkout.get("change", []): total += note
	return total

## A slot receives the bill in hand first. Once all bills are filed the same slot
## supplies change. Only the net payment ever reaches the wallet.
func register_action(action: String, value := 0) -> bool:
	if not checkout_ready(): return false
	var sale := checkout
	if action == "take":
		if sale.taken: return false
		sale.taken = true
		bench.delivery_window.tender.hide()
		return true
	if not sale.taken: return false
	if sale.method == "cash":
		if not sale.incoming.is_empty():
			if action != "note" or value != sale.incoming.front(): return false
			sale.stored.append(sale.incoming.pop_front())
			return true
		match action:
			"note":
				if value not in DENOMINATIONS or change_total() >= sale.tender: return false
				sale.change.append(value)
			"undo": sale.change.pop_back()
			"clear": sale.change.clear()
			"confirm":
				if change_total() != sale.tender - sale.result.amount: return false
			_: return false
	else:
		if action == "swipe" and not sale.swiped:
			sale.swiped = true
			bench.delivery_window.play_swipe()
			return true
		if not sale.swiped: return false
		match action:
			"digit":
				if value < 0 or value > 9 or sale.digits.length() >= 8: return false
				sale.digits += str(value)
			"undo": sale.digits = sale.digits.left(-1)
			"clear": sale.digits = ""
			"confirm":
				if sale.digits.to_int() != sale.result.amount: return false
			_: return false
	if action == "confirm":
		last_refusal = ""
		checkout = {}
		sale.result.method = sale.method
		if sale.method == "cash":
			sale.result.received = sale.stored
			sale.result.change = sale.change
		bench.delivery_window.finish_payment(sale.result)
		post_return(sale.result, sale.person, sale.day, sale.respray, sale.first, [], false)
	return true

func post_return(result: Dictionary, person: Dictionary, visit_day: int, respray: bool, first: bool, joined: Array, collecting: bool) -> Dictionary:
	var opened: Array[String] = []
	var paid: bool = result.paid
	var stars: int = result.stars
	var amount: int = result.amount
	var tip: int = result.tip
	if not is_tech(result) and result.home != "":
		opened = neighbourhood.record(result.home, stars, {"day": visit_day, "name": person.get("first", result.customer),
			"faults": ["paint"] if respray else result.faults, "fixed": paid, "stars": stars})
	balance += amount
	if amount > 0: play_payment(tip > 0)
	last_result = result
	ledger.push_front(last_result)
	var message := "Job #%d returned to %s. %s%s%s%s" % [result.id, result.customer,
		"Paid $%d." % amount if paid else "They say %s No payment." % result.feedback,
		" Tipped $%d." % tip if tip > 0 else "",
		(" Tech rating %d/5%s." % [stars, ", a good repair" if result.quality.good else ""]) if is_tech(result) else " Satisfaction %d/5." % stars if stars > 0 else "",
		" %s is coming to the hatch to collect it." % person.first if collecting else ""]
	for zone in opened:
		message += " Word gets around: %s now trusts your bench, and its households will call. %s is not pleased." % [zone, Neighbourhood.MEGACORP]
		while offers.size() < offer_count(): offers.append(make_job())
	# A tech joining the network opens a request slot with their own referral.
	for tech in joined:
		message += " Word gets around the trade: %s will send you work too." % TechReputation.title(tech)
		var referral := make_job([], "tech")
		refer(referral, tech)
		offers.append(referral)
	if first and paid: message += next_step()
	last_result.opened = opened
	last_result.joined = joined.map(func(tech): return TechReputation.title(tech))
	# After the refresh, so the room's status line keeps this news rather than its idle hint.
	changed.emit()
	notice.emit(message)
	returned.emit(last_result)
	return last_result

## Once the first customer has paid, where to go next: the board's respray, the cheapest new
## work to kit out for, and what it still needs from the shop.
func next_step() -> String:
	for offer in offers:
		if not is_respray(offer): continue
		var missing := missing_equipment(offer)
		return " First job done! Next on the job board: %s wants a respray%s." % [offer.customer,
			"" if missing.is_empty() else "; the PC shop (F4) sells the %s" % " and ".join(missing).to_lower()]
	return " First job done! The job board on the shop computer has more work."

## Ka-ching for the money; with a tip, the little motif follows as the register rings out.
func play_payment(tipped: bool) -> void:
	if muted: return
	kaching_audio.play()
	if tipped: get_tree().create_timer(TIP_DELAY).timeout.connect(func(): if not muted: tip_audio.play())

func set_muted(value: bool) -> void:
	muted = value
	if muted:
		kaching_audio.stop()
		tip_audio.stop()

# --- Time, bills and ratings -----------------------------------------------------------------

## Shop minutes the card has been on the bench (what labour bills for).
func labor_minutes(job: Dictionary) -> float:
	return 0.0 if job.is_empty() or job.unboxed_at < 0.0 else shop_minutes - job.unboxed_at

## Shop minutes since the job was accepted (what the customer waits).
func delivery_minutes(job: Dictionary) -> float:
	return 0.0 if job.is_empty() or job.accepted_at < 0.0 else shop_minutes - job.accepted_at

static func billed_minutes(minutes: float) -> int:
	return maxi(1, ceili(minutes / BILL_INCREMENT - 0.0001)) * BILL_INCREMENT

## A customer's itemised bill so far: diagnosis (none for a respray), labour at the current rate
## and the bill of materials; a fixed-price job (the first customer's) bills its price instead of
## diagnosis and labour. Lines and totals in cents; the customer pays whole dollars.
func bill(job: Dictionary) -> Dictionary:
	var lines: Array[Dictionary] = []
	if job.has("fixed_price"):
		lines.append({"label": "Exterior fan clean, fixed price", "cents": int(job.fixed_price) * 100})
	else:
		if not is_respray(job): lines.append({"label": "Diagnosis", "cents": DIAGNOSIS_FEE * 100})
		var minutes := billed_minutes(labor_minutes(job))
		lines.append({"label": "Labour %s @ $%d/h" % [duration_text(minutes), labor_rate], "cents": minutes * labor_rate * 100 / 60})
	for line in job.bom.lines():
		lines.append({"label": "%s, %s" % [line.name, Materials.amount_text(line)], "cents": line.cents})
	var total := 0
	for line in lines: total += line.cents
	return {"lines": lines, "cents": total, "dollars": roundi(total / 100.0)}

## Shop days from accepting the job to now: 0 for a same-day return.
func days_taken(job: Dictionary) -> int:
	if job.is_empty() or job.accepted_at < 0.0: return 0
	return day() - (floori(job.accepted_at) / 1440 + 1)

## How many satisfaction points a bill over the quote costs: one per full OVERCHARGE_STEP.
static func price_penalty(bill_dollars: int, quote: int) -> int:
	if bill_dollars <= quote: return 0
	return floori((bill_dollars - quote) / maxf(quote, 1.0) / OVERCHARGE_STEP + 0.0001)

## A customer's satisfaction out of 5: their price satisfaction plus their time satisfaction.
## Each full 10% billed over the quote costs one; each shop day past EXPECTED_DAYS costs one.
## A same-day return either earns a tip or raises satisfaction by one or two (rolled with
## `luck`; always a tip with `sure_tip`). A card that is still broken gets one and no tip.
static func rate(fixed: bool, bill_dollars: int, quote: int, days: int, luck: RandomNumberGenerator, sure_tip := false) -> Dictionary:
	if not fixed: return {"stars": 1, "tip": 0, "bonus": 0, "price_penalty": 0, "late_days": 0, "remarks": []}
	var pricey := price_penalty(bill_dollars, quote)
	var late := maxi(0, days - EXPECTED_DAYS)
	var tip := 0
	var bonus := 0
	if days <= 0:
		if sure_tip or luck.randf() < SAME_DAY_TIP_CHANCE: tip = maxi(MIN_TIP, roundi(bill_dollars * luck.randf_range(TIP_SHARE.x, TIP_SHARE.y)))
		else: bonus = luck.randi_range(1, 2)
	var remarks: Array[String] = []
	remarks.append("Same day! Here's a little extra." if tip > 0 else "Same day! Brilliant." if days <= 0 else
		"Back on time." if late == 0 else "A day late." if late == 1 else "%d days late." % late)
	if pricey == 0: remarks.append("Under the quote, too!" if bill_dollars < quote else "Right on the quote.")
	else: remarks.append(["Bit over the quote.", "Well over the quote.", "Way over the quote."][pricey - 1] if pricey <= 3 else "Daylight robbery.")
	return {"stars": clampi(5 - pricey - late + bonus, 1, 5), "tip": tip, "bonus": bonus, "price_penalty": pricey,
		"late_days": late, "remarks": remarks}

## Average customer stars and how many ratings it is from; 0.0 before the first.
func shop_rating() -> Vector2:
	var total := 0
	var count := 0
	for entry in ledger:
		if entry.source != "tech" and entry.get("stars", 0) > 0:
			total += entry.stars
			count += 1
	return Vector2(total / float(count) if count > 0 else 0.0, count)

## What the job is worth right now: the tech's posted price, or the customer's bill so far.
func value_text(job: Dictionary) -> String:
	return "$%d" % job.pay if is_tech(job) else "$%d billed" % bill(job).dollars if job.state == "bench" else "billed"

## The shop day by which the client expects their card back.
func due_day(job: Dictionary) -> int:
	var accepted: float = job.accepted_at if job.get("accepted_at", -1.0) >= 0.0 else shop_minutes
	return floori(accepted) / 1440 + 1 + EXPECTED_DAYS

## When the client expects the card back, from now.
func due_text(job: Dictionary) -> String:
	var left := due_day(job) - day()
	if left < 0: return "%d day%s late" % [-left, "" if left == -1 else "s"]
	if left == 0: return "by end of today"
	if left == 1: return "by end of tomorrow"
	return "by end of day %d" % due_day(job)

func set_labor_rate(rate_per_hour: int) -> void:
	labor_rate = clampi(rate_per_hour, LABOR_RANGE.x, LABOR_RANGE.y)
	changed.emit()

## "45m", "1h 15m".
static func duration_text(minutes: float) -> String:
	var whole := roundi(minutes)
	return "%dm" % whole if whole < 60 else "%dh %02dm" % [whole / 60, whole % 60]

## "DAY 1  09:45".
static func clock_text(minutes: float) -> String:
	var whole := floori(minutes)
	return "DAY %d  %02d:%02d" % [whole / 1440 + 1, whole % 1440 / 60, whole % 60]

## "****-" for four of five stars, in plain characters for the mono terminal font.
static func stars_text(stars: int) -> String:
	return "*".repeat(stars) + "-".repeat(5 - stars)

# --- Saved games (save_game.gd) ----------------------------------------------------------------

## The money, clock, board, bench queue and ledger, plus both RNGs so a seeded board carries on
## where it was. Jobs are stored as plain data (the bill of materials as its `used` amounts).
func save_state() -> Dictionary:
	var dust_rng: RandomNumberGenerator = bench.cleaning.dust_rng
	return {"balance": balance, "shop_minutes": shop_minutes, "labor_rate": labor_rate, "next_id": next_id,
		"offers": offers.map(stored_job), "queue": queue.map(stored_job), "ledger": ledger.duplicate(true),
		"last_result": last_result.duplicate(true), "brand_bag": brand_bag.duplicate(), "last_brand": last_brand,
		"last_person": last_person.duplicate(), "checkout": checkout.duplicate(true), "ladder_left": ladder_left.duplicate(true),
		"rng": [rng.seed, rng.state], "dust_rng": [dust_rng.seed, dust_rng.state]}

## Applies saved jobs over a fresh shop; every missing key keeps the fresh value. A scenario may
## give a `card` recipe instead of a saved `queue` ({faults, source, brand, glued: "fan"/"all",
## stage: "boxed"/"bench"}). Without saved `offers` the board is posted afresh, after the queue
## and the neighbourhood, so it counts their households and slots.
func load_state(data: Dictionary) -> void:
	balance = data.get("balance", balance)
	shop_minutes = float(data.get("shop_minutes", shop_minutes))
	labor_rate = clampi(data.get("labor_rate", labor_rate), LABOR_RANGE.x, LABOR_RANGE.y)
	next_id = data.get("next_id", next_id)
	brand_bag.assign(data.get("brand_bag", brand_bag).filter(func(brand): return brand in GpuStyle.BRANDS))
	last_brand = data.get("last_brand", last_brand)
	last_person = data.get("last_person", last_person)
	checkout = data.get("checkout", {}).duplicate(true)
	ladder_left = data.get("ladder_left", ladder_left)
	for pair in [["rng", rng], ["dust_rng", bench.cleaning.dust_rng]]:
		var saved: Array = data.get(pair[0], [])
		if saved.size() == 2:
			pair[1].seed = saved[0]
			pair[1].state = saved[1]
	ledger.assign(data.get("ledger", ledger))
	last_result = data.get("last_result", last_result)
	if data.has("queue"):
		queue.assign(data.queue.map(restored_job).slice(0, MAX_QUEUE))
	elif data.has("card"):
		queue.assign([card_from(data.card)])
	if data.has("offers"):
		offers.assign(data.offers.map(restored_job))
		while offers.size() < offer_count(): offers.append(make_job())
	else: post_board()
	last_refusal = ""
	changed.emit()

## A job as saved: plain data only.
func stored_job(job: Dictionary) -> Dictionary:
	var saved := job.duplicate(true)
	saved.bom = job.bom.used.duplicate()
	return saved

## A saved job made whole again: its bill of materials rebuilt, faults and glued screws the game
## no longer knows dropped, and anything missing given a fresh job's value.
func restored_job(saved: Dictionary) -> Dictionary:
	var job := saved.duplicate(true)
	var bom := Materials.new()
	var used: Dictionary = saved.get("bom", {})
	for item in used:
		if Materials.CATALOG.has(item): bom.add(item, float(used[item]))
	job.bom = bom
	var faults: Array[String] = []
	for kind in saved.get("faults", []):
		if FAULTS.has(kind): faults.append(kind)
	job.faults = faults
	# Before selective dust, an unboxed internal job coated all three parts.
	# Restore that layout before applying the save's completed parts.
	if saved.get("state") == "bench" and "dust" in faults and not saved.get("exterior_clean", false) and not saved.has("dusty"):
		job.dusty = bench.cleaning.PARTS.duplicate()
	var screws: Array = bench.service.fan_screws + bench.service.cooler_screws
	job.glued = saved.get("glued", []).filter(func(id): return id in screws)
	var brand: String = saved.get("brand", "")
	if brand not in GpuStyle.BRANDS: brand = GpuStyle.BRANDS[0]
	job.brand = brand
	job.model = brand + " " + MODEL
	if neighbourhood.home(saved.get("home", "")).is_empty(): job.home = ""
	# A respray in a colour this build no longer mixes goes on in the first one it does.
	if is_respray(job) and not Paint.COLOURS.has(job.get("paint", "")): job.paint = Paint.COLOURS.keys()[0]
	if is_respray(job) and not Paint.FINISHES.has(job.get("finish", "")): job.finish = "gloss"
	if not job.has("id"):
		job.id = next_id
		next_id += 1
	var fresh := {"state": "offer", "accepted_at": -1.0, "unboxed_at": -1.0, "complaint": "fix it", "customer": "Walk-in", "pay": 0}
	for key in fresh:
		if not job.has(key): job[key] = fresh[key]
	if job.get("source", "") not in ["tech", "customer"]: job.source = "tech"
	if not is_tech(job) and not job.has("quote"):
		job.quote = REPAINT_QUOTE if is_respray(job) else DIAGNOSIS_FEE + faults.reduce(func(total, kind): return total + FAULTS[kind].pay, 0)
	return job

## A scenario's card, rolled through `make_job` (or `make_repaint_job` for `mod` "repaint", in
## the recipe's `paint` colour and `finish`) and already accepted.
func card_from(recipe: Dictionary) -> Dictionary:
	var job := make_repaint_job() if recipe.get("mod", "") == "repaint" else {}
	if not job.is_empty():
		if Paint.COLOURS.has(recipe.get("paint", "")): job.paint = recipe.paint
		if Paint.FINISHES.has(recipe.get("finish", "")): job.finish = recipe.finish
		job.complaint = REPAINT_NOTES[0] % Paint.paint_label(job.paint, job.finish)
	if job.is_empty(): job = make_job(recipe.get("faults", []), recipe.get("source", ""))
	if recipe.get("brand", "") in GpuStyle.BRANDS:
		job.brand = recipe.brand
		job.model = job.brand + " " + MODEL
	var glued: String = recipe.get("glued", "")
	job.glued = bench.service.fan_screws.duplicate() if glued == "fan" else bench.service.fan_screws + bench.service.cooler_screws if glued == "all" else []
	job.state = "bench" if recipe.get("stage", "boxed") == "bench" else "boxed"
	job.accepted_at = shop_minutes
	if job.state == "bench": job.unboxed_at = shop_minutes
	if not is_tech(job): roll_person(job)
	return job
