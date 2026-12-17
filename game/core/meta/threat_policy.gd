extends RefCounted
## Pure preflight, not a launch authority or a modifier of current Combat.
const AUTHORITY_PATH := "res://core/expedition/authority.gd"
const Meta := preload("res://core/meta/expedition.gd")
const Items := preload("res://core/items/items.gd")
const Boss := preload("res://core/combat/quarry_boss.gd")
const VERSION := "threat_policy_v1"
const FIRST_CONTRACT := "close_sluice"
const MIN_RATING := 5 # The mundane training staff can qualify; no required rare drop.
const MAX_COMMANDS := 4096 # Current expedition journal bound.
const PLAYER_HP_CAP := 3

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func normalize(requested: Variant) -> int:
	return Boss.resolve_threat(requested)

static func _heads(state: Dictionary) -> Array:
	return [state.profile.content_id,state.run.content_id]

# Replays only commands; there is no constructor accepting contract_wins,
# terminal status, or a loadout rating. 'committed_heads' must come from the
# already-verified journal + checkpoint pair, not from a launch widget.
static func evaluate(raw: Dictionary, profile_id: String, starting_items: Array,
		commands: Array, committed_heads: Array, selection: Variant, requested: Variant) -> Dictionary:
	var tier := normalize(requested)
	if tier < 0:
		return _bad("unknown_threat")
	if commands.size() > MAX_COMMANDS or committed_heads.size() != 2:
		return _bad("history_shape")
	var genesis := Meta.new_pair(raw,profile_id,starting_items)
	if not genesis.ok:
		return _bad("invalid_genesis")
	# Dynamic lookup avoids an Authority <-> ThreatPolicy preload cycle.
	var authority: Script = load(AUTHORITY_PATH)
	var state: Dictionary = authority.blank(genesis)
	for command in commands:
		if not command is Dictionary:
			return _bad("history_command")
		var result: Dictionary = authority.reduce(raw,state,command)
		if not result.ok:
			return _bad("history_rejected")
		state = result.state
	if committed_heads != _heads(state):
		return _bad("unconfirmed_heads")
	return from_verified_state(raw,state,selection,tier)

# Internal only: use a state produced by Authority replay under the route
# lock, not the public view or a client-assembled Dictionary.
static func from_verified_state(raw: Dictionary, state: Dictionary, selection: Variant, requested: Variant) -> Dictionary:
	var tier := normalize(requested)
	if tier < 0:
		return _bad("unknown_threat")
	if state.get("phase") not in ["hub","finished"]:
		return _bad("run_active")
	var clear: Dictionary = state.get("first_quarry_clear",{})
	var first_clear: String = clear.get("run_id","")
	var clear_event: String = clear.get("battle_digest","")

	var loadout := Items.select_loadout(raw,state.profile.payload.owned,selection,Meta.LIMITS)
	if not loadout.ok:
		return _bad(loadout.error)
	var unlocked: bool = not first_clear.is_empty() and loadout.rating >= MIN_RATING
	var status := "available" if unlocked else ("first_contract_not_cleared" if first_clear.is_empty() else "equipped_rating_too_low")
	# Items already applies the shared half-marginal soft knee and ceiling.
	# The adapter proposes only HP headroom; it cannot change damage,
	# invulnerability, mitigation, cooldowns or base enemy durability.
	@warning_ignore("integer_division")
	var reserve := mini(PLAYER_HP_CAP,int(loadout.rating)/4)
	var allowed: bool = tier == 0 or unlocked
	var pattern := {}
	if allowed:
		pattern = {"encounter":"quarry_boss","tier":tier,
			"key":"quarry_boss_v1:threat%d" % tier,"schedule":Boss.SCHEDULES[tier].duplicate(true),
			"other_encounters_tier":0}
	return {"ok":true,"policy":VERSION,"requested":tier,"allowed":allowed,
		"capability":{"base":{"available":true,"threat_id":0},
			"voluntary":{"available":unlocked,"threat_id":1,"reason":status,"min_rating":MIN_RATING}},
		"evidence":{"contract_id":FIRST_CONTRACT,"cleared":not first_clear.is_empty(),
			"run_id":first_clear,"battle_digest":clear_event},
		"gear":{"raw_rating":loadout.raw_rating,"rating":loadout.rating,"soft_knee":Meta.LIMITS.soft_knee,
			"rating_ceiling":Meta.LIMITS.ceiling,"selection_digest":JSON.stringify(selection,"",true,true).sha256_text()},
		"pattern":pattern,
		"scaling_proposal":{"player_max_hp_bonus":reserve,"player_max_hp_bonus_cap":PLAYER_HP_CAP,
			"player_damage_bonus":0,"enemy_hp_bonus":0,"enemy_damage_bonus":0}}
