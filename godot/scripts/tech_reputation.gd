extends RefCounted
## The shop's standing with the repair techs who refer work. Techs post a fixed price, so the
## bill does not move them; they judge each card on its quality report (`repair_quality.gd`):
## did it come back working, and did it come back quickly. They want cards faster than
## households do, so each day late costs them double. One reputation pool is shared by every
## tech for now: each good repair (every quality check passed: working and on time) adds to it,
## and every GOOD_PER_TECH points another tech shop joins the network, adding a request slot to
## the job board. Joined techs never leave.
## Tech shops in the order they join the network: [signature, shop].
const NETWORK := [["Ravi", "Volt & Solder"], ["Dana", "PixelFix Kiosk"], ["Kofi", "ByteBench"],
	["Ines", "Circuit Clinic"], ["Hal", "Retro Rescue"]]
## Techs referring work from the start.
const STARTING := 2
const GOOD_PER_TECH := 5
## A tech's rating out of 5: a working card on time scores full marks; each day late costs this
## many (a household's costs one).
const LATE_PENALTY := 2

## The shared pool.
var points := 0
## Tech cards returned, and how many of them were good repairs.
var returned := 0
var good := 0

## Reputation a returned card earns. The single place the pool's rule lives: for now a good
## repair earns one and anything else nothing.
static func earned(report: Dictionary) -> int:
	return 1 if report.get("good", false) else 0

## A tech's rating out of 5 for a returned card, and what they say about it.
static func rate(report: Dictionary) -> Dictionary:
	if not report.fixed: return {"stars": 1, "remarks": ["Still broken. That's going back to my customer like this?"]}
	var late: int = report.late_days
	var remark: String = "Spot on, and quick. Cheers." if late == 0 else "Works, but %d day%s late. My customer was waiting." % [late, "" if late == 1 else "s"]
	return {"stars": clampi(5 - LATE_PENALTY * late, 1, 5), "remarks": [remark]}

## Techs in the network now.
func joined() -> int:
	return mini(NETWORK.size(), STARTING + points / GOOD_PER_TECH)

func network() -> Array:
	return NETWORK.slice(0, joined())

## Request slots the joined techs add to the board beyond the starting ones.
func extra_slots() -> int:
	return joined() - STARTING

## A tech in the network to send the next referral.
func pick(rng: RandomNumberGenerator) -> Array:
	var techs := network()
	return techs[rng.randi_range(0, techs.size() - 1)]

static func title(tech: Array) -> String:
	return "%s @ %s" % tech

## A tech's card went back with quality `report`. Returns the techs this brought into the
## network, in order.
func record(report: Dictionary) -> Array:
	var before := joined()
	returned += 1
	if report.get("good", false): good += 1
	points += earned(report)
	return NETWORK.slice(before, joined())

## The pool and its counts, for a saved game; who has joined follows from the points.
func save_state() -> Dictionary:
	return {"points": points, "returned": returned, "good": good}

func load_state(data: Dictionary) -> void:
	points = maxi(0, data.get("points", points))
	returned = maxi(0, data.get("returned", returned))
	good = maxi(0, data.get("good", good))

## What brings the next tech in, for the map's progress line; empty once every tech has joined.
func next_unlock() -> Dictionary:
	if joined() >= NETWORK.size(): return {}
	var tech: Array = NETWORK[joined()]
	return {"name": title(tech), "signature": tech[0], "have": points, "need": (joined() - STARTING + 1) * GOOD_PER_TECH}
