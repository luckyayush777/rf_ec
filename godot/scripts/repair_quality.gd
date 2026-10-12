extends RefCounted
## How well a returned card was repaired, judged the same way for every client. A report is a
## list of checks, each passed or failed, and a repair is good when every check passes. For now
## there are two: the card works (no fault left) and it went back within the expected shop days.
## Further checks (paste coverage, thermals under load, damage done on the bench) are added to
## `assess` as more entries in `checks`; clients read `good`, `fixed`, `late_days` and the
## checks, so they pick new checks up without changing.
const WORKING := "working"
const ON_TIME := "on_time"

## `left`: the faults still present when the card went back (`repair_jobs.problems`). `days`:
## shop days from accepting the job to returning it; `expected_days` of them are allowed.
static func assess(left: Array, days: int, expected_days: int) -> Dictionary:
	var late := maxi(0, days - expected_days)
	var checks: Array[Dictionary] = [
		{"id": WORKING, "passed": left.is_empty(), "label": "Works" if left.is_empty() else "Still faulty"},
		{"id": ON_TIME, "passed": late == 0, "label": "On time" if late == 0 else "%d day%s late" % [late, "" if late == 1 else "s"]}]
	return {"checks": checks, "good": checks.all(func(check): return check.passed), "fixed": left.is_empty(),
		"left": left.duplicate(), "days": days, "late_days": late}

## Whether the check `id` passed; a check the report does not hold counts as passed.
static func passed(report: Dictionary, id: String) -> bool:
	for check in report.get("checks", []):
		if check.id == id: return check.passed
	return true

## The failed checks' labels, for notices and the ledger.
static func failures(report: Dictionary) -> Array[String]:
	var labels: Array[String] = []
	for check in report.get("checks", []):
		if not check.passed: labels.append(check.label)
	return labels
