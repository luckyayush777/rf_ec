extends RefCounted
## Drive the same till commands as the interactive register in larger job flows.
static func settle(jobs: Node, result: Dictionary) -> Dictionary:
	if jobs.checkout.is_empty(): return result
	var deadline := Time.get_ticks_msec() + 20000
	while not jobs.checkout_ready():
		if Time.get_ticks_msec() > deadline:
			push_error("Customer failed to reach the register")
			return result
		await jobs.get_tree().process_frame
	var sale: Dictionary = jobs.checkout
	jobs.register_action("take")
	if sale.method == "cash":
		for note in sale.incoming.duplicate(): jobs.register_action("note", note)
		for note in jobs.bills_for(sale.tender - sale.result.amount): jobs.register_action("note", note)
	else:
		jobs.register_action("swipe")
		for digit in str(sale.result.amount): jobs.register_action("digit", int(digit))
	if not jobs.register_action("confirm"): push_error("The register refused exact payment")
	return jobs.last_result
