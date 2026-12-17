extends SceneTree
const W = preload("res://core/world/expedition_graph.gd")
var failures := 0
var assertions := 0
func check(v: bool, label: String):
	assertions += 1
	if not v:
		printerr("FAIL ",label)
		failures += 1

func paths(g: Dictionary, cur: String, prefix: Array = []) -> Array:
	var out := []
	var trail := prefix + [cur]
	if g.nodes[cur].next.is_empty(): return [trail]
	for id in g.nodes[cur].next:
		out.append_array(paths(g,id,trail))
	return out

func _initialize():
	if OS.get_cmdline_user_args().size() != 1:
		printerr("Pass absolute path to data/world/sluice_v1.json after --")
		quit(2)
		return
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var keys: Array = c.profiles.keys()
	keys.reverse()
	var reverse := {"profiles":{},"version":c.version}
	for k in keys: reverse.profiles[k] = c.profiles[k]
	var orders := {}
	var shapes := {}
	var map_types := {}
	var elite_profiles := {}
	var route_count := 0
	for s in range(256):
		var g := W.build(c,"test_run",s)
		check(W.validate(c,g) == "", "valid seed %d" % s)
		check(g == W.build(reverse,"test_run",s), "stable catalog order")
		check(g == W.build(c,"test_run",s) and g == W.for_run("test_run",s), "replay and bundled catalog")
		var offers := W.offer_bases(g,"beacon",["iron","glass","ash"])
		check(offers.size()==2 and offers[0].base_id != offers[1].base_id and offers[0].drop_id!=offers[1].drop_id, "two unique options for Meta.landmark")
		check(offers == W.offer_bases(g,"beacon",["ash","glass","iron"]),"stable offers despite input order")
		check(W.offer_bases(g,"beacon",["iron","iron"]).is_empty() and W.offer_bases(g,"beacon",["iron"]).is_empty(),"reject impossible alternative pair")
		check(W.offer_bases(g,"landing",["iron","glass"]).is_empty(),"no early reward")
		var signs := W.preview(g,"landing")
		check(signs.size() == 2 and signs[0].response != signs[1].response and signs[0].pressure != signs[1].pressure and signs[0].terrain != signs[1].terrain,"tactical distinction")
		var order: String = signs[0].id + "/" + signs[1].id
		orders[order] = true
		var types: Array = [signs[0].id,signs[1].id]
		types.sort()
		shapes[str(types)] = true
		map_types[g.nodes.has("spillway")] = true
		elite_profiles[g.nodes.gate.profile] = true
		var all := paths(g,g.start)
		var extract := false
		var boss := false
		var optional := false
		var elite_exit := false
		for path in all:
			route_count += 1
			check(path.count("beacon") == 1 and path[2] == "beacon" and W.follow(g,path.slice(1)) == path.back(), "every real path reaches choice, no repeat")
			check(g.nodes[path[1]].drop_ids.is_empty(), "no first combat loot")
			check(path.back() in ["lift","breach"],"valid terminal")
			if path.back() == "lift": extract = true
			if path.back() == "breach":
				boss = true
				if "gate" not in path: optional = true
			if path.back() == "lift" and "gate" in path: elite_exit = true
		check(extract and boss and optional and elite_exit, "cashout at both stakes or finish directly")
		var before := JSON.stringify(g)
		var t := W.loot_rank("test_run",s,"w1_gate","base")
		check(t != W.loot_rank("test_run",s,"w1_breach","base") and t != W.loot_rank("test_run",s+1,"w1_gate","base") and t != W.loot_rank("other_run",s,"w1_gate","base"),"separate reward identities")
		W.loot_rank("test_run",s,"w1_extra","base")
		check(before == JSON.stringify(W.build(c,"test_run",s)) and t == W.loot_rank("test_run",s,"w1_gate","base"),"loot reads cannot perturb topology or subsequent loot")
		# Changing the topology namespace or number of topology draws must not perturb this slot.
		check(t != W._draw("topology","test_run",s,"w1_gate/base"),"explicit domain separation")
	check(orders.size()==6 and shapes.size()==3 and map_types.size()==2 and elite_profiles.size()==2,"actually generated all ordered choices, connectivity types and elite encounters; static alphabetical doors fail")
	var g := W.build(c,"original",5)
	var ng := W.build(c,"new_run",5)
	check(g.run_id != ng.run_id and W.loot_rank(g.run_id,5,"x","y") != W.loot_rank(ng.run_id,5,"x","y"),"new run on same seed")
	check(W.loot_rank("r",5,"x_a","b") != W.loot_rank("r",5,"x","a_b"),"unambiguous field encoding")
	check(W.build(c,"bad|id",0).is_empty() and W.build(c,"ok",-1).is_empty(),"refuse invalid seeds/id")
	var bad := g.duplicate(true)
	bad.nodes.beacon.next = ["gate","lift","lift"]
	check(W.validate(c,bad) != "","duplicate next")
	bad = g.duplicate(true)
	bad.nodes.gate.next = ["lift"]
	bad.nodes.beacon.next = ["gate","lift"]
	check(W.validate(c,bad) != "","boss unreachable")
	bad = g.duplicate(true)
	bad.nodes.gate.next[0] = "gate"
	check(W.validate(c,bad) != "","cycle")
	bad = g.duplicate(true)
	bad.nodes.breach.drop_ids = ["w1_gate"]
	check(W.validate(c,bad) != "","duplicate reward")
	bad = g.duplicate(true)
	bad.nodes.landing.next[0] = "lift"
	check(W.validate(c,bad) != "","cannot skip milestone")
	bad = g.duplicate(true)
	bad.nodes.breach.id = "gate"
	check(W.validate(c,bad) != "","duplicate node ID")
	bad = g.duplicate(true)
	bad.nodes.beacon.next = ["gate","lift","absent"]
	check(W.validate(c,bad) != "","dangling node")
	check(W.follow(g,["beacon"]) == "" and W.follow(g,["lift"]) == "" and W.follow(g,[])=="landing","no arbitrary travel, empty trail valid")
	print("World graph: %d assertions; 256 seeds, %d routes, %d ingress orders, %d connectivity variants, failures=%d" % [assertions,route_count,orders.size(),map_types.size(),failures])
	quit(1 if failures else 0)
