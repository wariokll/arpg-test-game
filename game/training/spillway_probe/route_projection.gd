extends RefCounted
## Engineering projection only: consumes a detached route fold, never a ticket or live command.
const W:=preload("res://core/world/expedition_graph.gd")
const Typed:=preload("res://core/expedition/signature_policy.gd")
const S:=preload("./spillway.gd")
const Replay:=preload("./replay.gd")
const MODE:="spillway-route-study/1"

static func observe(mode:Variant,folded:Variant)->Dictionary:
	if typeof(mode)!=TYPE_STRING or mode!=MODE or not folded is Dictionary:return {}
	if folded.get("phase")!="battle" or folded.get("node")!="spillway" or not folded.get("path") is Array or not folded.get("graph") is Dictionary:return {}
	var path:Array=folded.path
	var graph:Dictionary=folded.graph
	if path.size()<2 or path[-2]!="beacon" or path[-1]!="spillway":return {}
	for entry in path:
		if typeof(entry)!=TYPE_STRING:return {}
	if typeof(graph.get("run_id"))!=TYPE_STRING or typeof(graph.get("seed"))!=TYPE_INT:return {}
	if not Typed._typed_equal(W.for_run(graph.run_id,graph.seed),graph) or W.follow(graph,path)!="spillway":return {}
	var node:Dictionary=graph.nodes.spillway
	if node.role!="traversal" or node.profile!="spillway" or node.next!=["breach"] or not node.drop_ids.is_empty():return {}
	if typeof(folded.get("archetype"))!=TYPE_STRING or folded.archetype not in ["counter","trapper"] or typeof(folded.get("challenge"))!=TYPE_STRING:return {}
	var legacy:String=folded.challenge
	if legacy.length()!=64:return {}
	for ch in legacy:
		if not "0123456789abcdef".contains(ch):return {}
	return {"mode":MODE,"source":{"run":graph.run_id,"legacy_challenge":legacy,"origin":folded.archetype},"exit":"breach","arena":S.projection(S.initial(folded.archetype)),"authoritative":false}

static func project(mode:Variant,folded:Variant,request:Variant)->Dictionary:
	var view:=observe(mode,folded)
	if view.is_empty() or not request is Dictionary or request.size()!=2 or not request.has_all(["source","frames"]) or not Typed._typed_equal(request.source,view.source):
		return {"ok":false,"error":"projection_context","trace":[]}
	return Replay.replay(view.source.origin,request.frames)
