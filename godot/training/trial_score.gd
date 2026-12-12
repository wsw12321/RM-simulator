extends RefCounted
## Shared decision and display rules for a ranked driving time.

static func milliseconds(seconds: float) -> int:
	# The fixed-step clock and a config round trip can differ below 1 ms.
	return roundi(seconds * 1000.0)

static func clock(ms: int) -> String:
	@warning_ignore("integer_division")
	return "%02d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]

static func seconds_text(ms: int) -> String:
	@warning_ignore("integer_division")
	return String(TranslationServer.translate(&"%d.%03d s")) % [ms / 1000, ms % 1000]

static func medal_result(total_ms: int, gold_limit_ms: int, silver_limit_ms: int) -> Dictionary:
	if total_ms <= gold_limit_ms:
		return {"medal": "GOLD", "target": "", "gap_ms": gold_limit_ms - total_ms}
	if total_ms <= silver_limit_ms:
		return {"medal": "SILVER", "target": "GOLD", "gap_ms": total_ms - gold_limit_ms}
	return {"medal": "COMPLETE", "target": "SILVER", "gap_ms": total_ms - silver_limit_ms}
