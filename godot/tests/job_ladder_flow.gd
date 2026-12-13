extends SceneTree
## The seeded job ladder: the same seed posts the same board, and LADDER's cards come in order,
## each harder than the last (one fault, two, three, then glued shut). Each card arrives with
## exactly its faults, is fixed one fault at a time and goes back paid.
var failures: Array[String] = []
func expect(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)
func _initialize() -> void: call_deferred("run")
func capture(name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/" + name + ".png")
func settle(bench: Node3D) -> void:
	for step in range(80):
		await create_timer(0.05).timeout
		if not bench.jobs.busy and not bench.inspection.moving: return
## Parcels come in through the window hatch; carry this one to the box's authored desk spot.
func fetch_parcel(bench: Node3D) -> void:
	bench.delivery_window.arrival_delay = 0.1
	for frame in range(1200):
		if bench.delivery_box.location == "sill": break
		await process_frame
	expect(bench.delivery_box.location == "sill", "The parcel never reached the hatch")
	bench.pick_up_parcel()
	await create_timer(0.35).timeout
	bench.set_down_parcel(bench.parcel_spot)
	await create_timer(0.45).timeout
## What the board shows, without the live bill-of-materials objects.
func board(jobs: Node) -> Array:
	return jobs.offers.map(func(job: Dictionary):
		var shown := job.duplicate()
		shown.erase("bom")
		return shown)
func fix(bench: Node3D, kind: String) -> void:
	match kind:
		"dust": bench.debug_clean_gpu()
		"paste": bench.paste.debug_repaste()
		"bearing": bench.bearing.debug_oil()
func run() -> void:
	var Jobs = preload("res://scripts/repair_jobs.gd")
	var Neighbourhood = preload("res://scripts/neighbourhood.gd")
	var bench = load("res://scenes/workbench.tscn").instantiate()
	bench.job_flow = true
	root.add_child(bench)
	await process_frame
	var jobs: Node = bench.jobs

	# The same seed posts the same board, ladder or not; the rolled cards after it repeat too.
	expect(jobs.reseed(77), "A seed could not be set between jobs")
	var rolled := board(jobs)
	var next_rolls: Array = [jobs.make_job().faults, jobs.make_job().faults, jobs.make_job().faults]
	jobs.reseed(77)
	expect(board(jobs) == rolled, "Seed 77 posted a different board the second time")
	expect([jobs.make_job().faults, jobs.make_job().faults, jobs.make_job().faults] == next_rolls, "Seed 77 rolled different cards after the board")
	jobs.reseed(78)
	expect(board(jobs) != rolled, "Seeds 77 and 78 posted the same board")

	expect(jobs.reseed(Jobs.LADDER_SEED, true), "The ladder could not be posted")
	var ladder := board(jobs)
	jobs.reseed(Jobs.LADDER_SEED, true)
	expect(board(jobs) == ladder, "The ladder seed posted a different board the second time")
	expect(jobs.offers.size() == jobs.OFFER_COUNT, "The ladder board had %d requests" % jobs.offers.size())
	for index in range(jobs.offers.size()):
		var offer: Dictionary = jobs.offers[index]
		expect(offer.get("ladder") == index + 1 and offer.faults == Jobs.LADDER[index].faults and offer.glued.is_empty(),
			"Board slot %d was not ladder step %d: %s %s" % [index, index + 1, offer.get("ladder"), offer.faults])
	var fan_screws: Array = bench.service.fan_screws
	var paid := 0
	for step in range(Jobs.LADDER.size()):
		var rung: Dictionary = Jobs.LADDER[step]
		var found: Array = jobs.offers.filter(func(offer: Dictionary): return offer.get("ladder") == step + 1)
		expect(found.size() == 1, "Ladder step %d was not on the board once: %s" % [step + 1, jobs.offers.map(func(offer: Dictionary): return offer.get("ladder"))])
		if found.size() != 1: break
		var job: Dictionary = found[0]
		expect(jobs.is_tech(job) == (rung.source == "tech"), "Ladder step %d came from a %s" % [step + 1, job.source])
		expect(jobs.accept(job.id), "Ladder step %d could not be accepted" % (step + 1))
		# Taking the first card posts the last step in its place; after that the board rolls.
		if step == 0:
			expect(jobs.offers.any(func(offer: Dictionary): return offer.get("ladder") == Jobs.LADDER.size()), "Taking step 1 did not post the last step")
		await fetch_parcel(bench)
		await jobs.unbox()
		await settle(bench)
		expect(jobs.active().get("id") == job.id and jobs.active().state == "bench", "Ladder step %d did not reach the bench" % (step + 1))
		var faults: Array[String] = []
		faults.assign(rung.faults)
		expect(jobs.problems() == faults, "Ladder step %d arrived with %s, not %s" % [step + 1, jobs.problems(), faults])
		if rung.get("glued", false):
			expect(job.brand == Neighbourhood.MEGACORP and bench.glue.sealed == fan_screws, "The glued step arrived as %s sealed over %s" % [job.brand, bench.glue.sealed])
		else:
			expect(bench.glue.sealed.is_empty(), "Ladder step %d arrived glued" % (step + 1))
		await capture("ladder-step-%d" % (step + 1))
		# Fixed one fault at a time, the card's problems shrink in step.
		for kind in faults:
			fix(bench, kind)
			expect(kind not in jobs.problems(), "Fixing %s on ladder step %d left %s" % [kind, step + 1, jobs.problems()])
		expect(jobs.problems().is_empty(), "Ladder step %d still had %s" % [step + 1, jobs.problems()])
		bench.glue.set_sealed([])
		var result: Dictionary = await preload("res://tests/pay_customer.gd").settle(jobs, jobs.return_card())
		expect(result.get("paid", false) and result.amount > 0 and result.faults == job.faults, "Ladder step %d did not go back paid: %s" % [step + 1, result])
		paid += result.get("amount", 0)
		await settle(bench)
	expect(jobs.ladder_left.is_empty() and jobs.ledger.size() == Jobs.LADDER.size(), "The ladder was not worked through: %d left, %d returned" % [jobs.ladder_left.size(), jobs.ledger.size()])
	expect(jobs.balance == jobs.STARTING_BALANCE + paid, "The ladder paid %d but the balance was %d" % [paid, jobs.balance])
	# The rest of the board is rolled again, from the same seed.
	expect(jobs.offers.all(func(offer: Dictionary): return not offer.has("ladder")), "A ladder card was still on the board after the ladder")

	bench.queue_free()
	for frame in range(10): await process_frame
	if failures.is_empty(): print("PASS: job ladder flow")
	else: print("FAIL: %d job ladder flow check(s)" % failures.size())
	quit(1 if not failures.is_empty() else 0)
