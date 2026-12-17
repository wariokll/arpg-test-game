extends RefCounted
## Pure route planner. No combat outcomes, inventory mutation, save or shared RNG.
const Builtin = preload("res://core/world/builtin_catalog.gd")
const VERSION := "sluice_v1"
const INGRESS := ["floodgate", "gallery", "gantry"]
const ELITES := ["gantry_elite", "sluice_elite"]

static func _token(v: Variant) -> bool:
	if not v is String or v.length() < 1 or v.length() > 96:
		return false
	for c in v:
		if "abcdefghijklmnopqrstuvwxyz0123456789-_".find(c) < 0:
			return false
	return true

static func _draw(domain: String, run_id: String, seed_value: int, label: String) -> String:
	# Fields cannot include '|'; no engine version-dependent RNG or shared cursor.
	return ("%s|%s|%s|%d|%s" % [VERSION, domain, run_id, seed_value, label]).sha256_text()

static func _ordered(ids: Array, domain: String, run_id: String, seed_value: int, label: String) -> Array:
	var copy := ids.duplicate()
	copy.sort_custom(func(a,b):
		var x := _draw(domain,run_id,seed_value,label + "_" + a)
		var y := _draw(domain,run_id,seed_value,label + "_" + b)
		return x < y if x != y else a < b)
	return copy

static func _catalog_ok(c: Dictionary) -> bool:
	if c.get("version") != VERSION or not c.get("profiles") is Dictionary:
		return false
	for key in INGRESS + ELITES + ["landing","beacon","spillway","breach","lift"]:
		var p: Variant = c.profiles.get(key)
		if not p is Array or p.size() != 4:
			return false
		for s in p:
			if not s is String or s.strip_edges().is_empty():
				return false
	return true

static func _policy(role: String) -> String:
	return {"landmark":"secure_one_of_two","elite":"pending","boss":"pending_then_complete",
		"evac":"extract"}.get(role,"none")

static func _slots(id: String, role: String) -> Array:
	match role:
		"landmark": return ["w1_landmark_a","w1_landmark_b"]
		"elite","boss": return ["w1_" + id]
	return []

static func _node(c: Dictionary, g: Dictionary, id: String, role: String, profile: String, dest: Array) -> void:
	var p: Array = c.profiles[profile]
	g.nodes[id] = {"id":id,"role":role,"profile":profile,"terrain":p[0],"pressure":p[1],
		"response":p[2],"hint":p[3],"reward":_policy(role),"drop_ids":_slots(id,role),
		"next":_ordered(dest,"topology",g.run_id,g.seed,"sign_" + id)}

static func for_run(run_id: String, seed_value: int) -> Dictionary:
	return build(Builtin.DATA,run_id,seed_value)

static func build(c: Dictionary, run_id: String, seed_value: int) -> Dictionary:
	if not _catalog_ok(c) or not _token(run_id) or seed_value < 0 or seed_value > 2147483647:
		return {}
	var g := {"version":VERSION,"contract_id":"close_sluice","biome_id":"sluice",
		"run_id":run_id,"seed":seed_value,"start":"landing","nodes":{}}
	var rooms := _ordered(INGRESS,"topology",run_id,seed_value,"entry").slice(0,2)
	var elite: String = _ordered(ELITES,"topology",run_id,seed_value,"elite")[0]
	var has_bypass := _draw("topology",run_id,seed_value,"breach_open").left(2).hex_to_int() % 2 == 1
	_node(c,g,"landing","start","landing",rooms)
	for room in rooms:
		_node(c,g,room,"approach",room,["beacon"])
	_node(c,g,"beacon","landmark","beacon",["lift","gate","spillway" if has_bypass else "breach"])
	if has_bypass:
		_node(c,g,"spillway","traversal","spillway",["breach"])
	_node(c,g,"gate","elite",elite,["lift","breach"])
	_node(c,g,"breach","boss","breach",[])
	_node(c,g,"lift","evac","lift",[])
	return g

## Rank validated eligible Items base IDs without replacement. No item is granted.
## Returned pairs supply Items.roll(catalog, g.seed, slot.drop_id, slot.base_id, g.run_id).
static func offer_bases(g: Dictionary, node_id: String, eligible: Array) -> Array:
	if not g.nodes.has(node_id):
		return []
	var slots: Array = g.nodes[node_id].drop_ids
	if eligible.size() < slots.size():
		return []
	var available := {}
	for id in eligible:
		if not _token(id) or available.has(id): return []
		available[id] = true
	var out := []
	for slot in slots:
		var ids: Array = available.keys()
		ids.sort_custom(func(a,b):
			var x := loot_rank(g.run_id,g.seed,slot,a)
			var y := loot_rank(g.run_id,g.seed,slot,b)
			return x < y if x != y else a < b)
		out.append({"drop_id":slot,"base_id":ids[0]})
		available.erase(ids[0])
	return out

## Public loot-domain slot draw. For base selection only, NEVER override Items.roll's run seed.
## The two landmark slots have different purposes (e.g. counter vs trap pool).
static func loot_rank(run_id: String, seed_value: int, drop_id: String, base_id: String) -> String:
	if not _token(run_id) or not _token(drop_id) or not _token(base_id) or seed_value < 0 or seed_value > 2147483647:
		return ""
	# Delimiter differs from valid ID grammar, to avoid tuple aliasing.
	return _draw("loot_base",run_id,seed_value,drop_id + "/" + base_id)

## For a trusted, built graph, inspect the next room WITHOUT moving or rolling loot.
static func preview(g: Dictionary, at: String) -> Array:
	var out := []
	if not g.has("nodes") or not g.nodes.has(at):
		return out
	for id in g.nodes[at].next:
		var n: Dictionary = g.nodes[id]
		out.append({"id":id,"role":n.role,"terrain":n.terrain,"pressure":n.pressure,
			"response":n.response,"hint":n.hint,"reward":n.reward})
	return out

## Replay only edges that really exist; not evidence any combat was won. [] = at start.
static func follow(g: Dictionary, entered: Array) -> String:
	var at: String = g.start
	for next in entered:
		if next not in g.nodes[at].next:
			return ""
		at = next
	return at

## Checks structural invariants before a consumer uses external or mutated graph data.
## Do not use as authorization. To check seed identity, rebuild with the pinned catalog.
static func validate(c: Dictionary, g: Dictionary) -> String:
	if not _catalog_ok(c) or g.get("version") != VERSION or g.get("contract_id") != "close_sluice" or g.get("biome_id") != "sluice" or g.get("start") != "landing":
		return "header"
	if not _token(g.get("run_id")) or not g.get("seed") is int or g.seed < 0 or g.seed > 2147483647 or not g.get("nodes") is Dictionary:
		return "header"
	var nodes: Dictionary = g.nodes
	if nodes.size() < 7 or nodes.size() > 8:
		return "node_count"
	var required := {"landing":"start","lift":"evac","beacon":"landmark","gate":"elite","breach":"boss"}
	for key in required:
		if not nodes.get(key) is Dictionary or nodes[key].get("role") != required[key]:
			return "required_node"
	var drops := {}
	for id in nodes:
		var n: Variant = nodes[id]
		if not _token(id) or not n is Dictionary or n.get("id") != id or not n.get("profile") is String:
			return "node_identity"
		var profile: String = n.profile
		var role: Variant = n.get("role")
		if id in INGRESS:
			if role != "approach" or profile != id: return "approach"
		elif id == "spillway":
			if role != "traversal" or profile != id: return "traversal"
		elif id == "gate":
			if profile not in ELITES: return "elite"
		elif not required.has(id) or profile != id:
			return "unknown_node"
		var p: Array = c.profiles[profile]
		if [n.get("terrain"),n.get("pressure"),n.get("response"),n.get("hint")] != p:
			return "profile"
		if n.get("reward") != _policy(role) or n.get("drop_ids") != _slots(id,role):
			return "reward"
		for drop in n.drop_ids:
			if drops.has(drop): return "duplicate_drop"
			drops[drop] = true
		if not n.get("next") is Array: return "edges"
		var unique := {}
		for dest in n.next:
			if not dest is String or not nodes.has(dest) or unique.has(dest):
				return "bad_edge"
			unique[dest] = true
		var targets: Array = unique.keys()
		targets.sort()
		match role:
			"start":
				if targets.size() != 2 or targets[0] not in INGRESS or targets[1] not in INGRESS:
					return "bad_ingress"
			"approach":
				if targets != ["beacon"]: return "bypassed_landmark"
			"landmark":
				if targets != ["breach","gate","lift"] and targets != ["gate","lift","spillway"]:
					return "bad_landmark"
			"traversal":
				if targets != ["breach"]: return "no_exit"
			"elite":
				if targets != ["breach","lift"]: return "no_elite_exit"
			"boss","evac":
				if not targets.is_empty(): return "terminal_exit"
	var seen := {}
	var todo := ["landing"]
	while not todo.is_empty():
		var key: String = todo.pop_back()
		if seen.has(key): continue
		seen[key] = true
		todo.append_array(nodes[key].next)
	if seen.size() != nodes.size(): return "unreachable"
	return ""
