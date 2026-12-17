extends RefCounted
## Geometry-only v1 combat adapter. Inputs come from a validated immutable loadout.
const VERSION := "signature_geometry_v1"
const COUNTER := "counterpulse"
const TRAP := "trap_fan"
const RULES := [COUNTER, TRAP]
const PULSE_RANGE := 352
const FAN_RANGE := 144
const FAN_ARM_TICKS := 18

static func normalize(origin: String, equipped: Variant) -> Dictionary:
	if origin not in ["counter","trapper"] or typeof(equipped) != TYPE_ARRAY or equipped.size() > RULES.size():
		return {"ok":false}
	var ids: Array = []
	for rule: Variant in equipped:
		if typeof(rule) != TYPE_STRING or rule not in RULES or rule in ids:
			return {"ok":false}
		ids.append(rule)
	ids.sort()
	var candidate := COUNTER if origin == "counter" else TRAP
	return {"ok":true,"rule_ids":ids,"active":candidate if candidate in ids else ""}

## Inclusive triangle angle and circular range (integer world coordinates).
static func pulse_contains(dx: int, dy: int, ax: int, ay: int) -> bool:
	var along := dx*ax + dy*ay
	var across := absi(dx*ay - dy*ax)
	return along >= 0 and across*2 <= along and dx*dx+dy*dy <= PULSE_RANGE*PULSE_RANGE

## Two open-centred forward lobes. Same lobe bounds for cardinal or diagonal aim.
static func fan_contains(dx: int, dy: int, ax: int, ay: int) -> bool:
	var along := dx*ax + dy*ay
	var across := absi(dx*ay - dy*ax)
	return along > 0 and across*2 >= along and across <= along*2 and dx*dx+dy*dy <= FAN_RANGE*FAN_RANGE
