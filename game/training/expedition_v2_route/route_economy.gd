extends "res://training/expedition_v2_route/route_stream.gd"
## Single-threaded copy-on-propose experiment. Only a fresh empty fixture,
## no equipment admitted, no profile IO, no visible launcher or legacy writes.
const M := preload("res://core/meta/expedition.gd")
const I := preload("res://core/items/items.gd")
const Items := preload("res://core/items/item_resource.gd")
const EconomyFormat := "quarry-v2-economy-rehearsal/1"
const EconomyDomain := "arpg/quarry-route-economy-rehearsal/1\n"
const ECONOMY_SHA := "8de44ff82f6e13092032e22c108d3ebc7399d32378418473c4482e7d52d59d0d"
const CATALOG_SEMANTIC_SHA := "b34ae9b1df883653d961b75d90ba5ca8f68048b9cbe207d9fcb093b67eed4ef3"

var _economy:Dictionary={}
var _catalog:Dictionary={}
var _last_economic_receipts:Array=[]
var _landmark_plan:Dictionary={}

func _op(pair:Dictionary, profile_id:String, run_id:String, op_kind:String, body:Dictionary,
		scope:String, ordinal:=0)->Dictionary:
	var fingerprint:=(EconomyDomain+JSON.stringify([ECONOMY_SHA,profile_id,run_id,scope,op_kind,ordinal],"",true,true)).sha256_text()
	return M.propose(_catalog,pair.profile,pair.run,{"id":"v2econ_"+fingerprint,"kind":op_kind,
		"body":body,"profile_id":profile_id,"run_id":run_id,"profile_rev":pair.profile.revision,
		"run_rev":pair.run.revision})

func initial_launch(format:Variant,profile:Variant,run_id:Variant,seed_value:Variant,origin:Variant,
		slots:Variant,gear_mode:Variant)->Dictionary:
	if not _economy.is_empty() or typeof(format)!=TYPE_STRING or format!=EconomyFormat or not M._id(profile) \
		or not M._id(run_id) or typeof(seed_value)!=TYPE_INT or gear_mode!="explicit_fixture_no_gear":
		return _bad("economy_launch_contract")
	_catalog=Items.copy_v1()
	if JSON.stringify(_catalog,"",true,true).sha256_text()!=CATALOG_SEMANTIC_SHA:
		return _bad("items_catalog_drift")
	var fresh:=M.new_pair(_catalog,profile,[])
	if not fresh.ok:
		return fresh
	var offer:=_op(fresh,profile,run_id,"launch",{"seed":seed_value,"selection":{},"insured":""},ECONOMY_SHA)
	if not offer.ok:
		return offer
	var chosen:=super.initial_launch(FORMAT,profile,run_id,seed_value,origin,slots,gear_mode)
	if not chosen.ok:
		return chosen
	# Lift the accepted base launch into this new authority's namespace before
	# any room is admitted. No inherited legacy scope can be accepted here.
	_launch_sha=_hash("economy_launch",[_launch_sha,ECONOMY_SHA,CATALOG_SEMANTIC_SHA])
	_head=_hash("economy_begin",[_launch_sha,offer.profile.content_id,offer.run.content_id])
	_economy={"profile":offer.profile,"run":offer.run}
	_last_economic_receipts=[offer.receipt]
	return view()

func economy_view()->Dictionary:
	var p:Dictionary=_economy.get("profile",{})
	var r:Dictionary=_economy.get("run",{})
	if p.is_empty() or r.is_empty():
		return _bad("economy_not_launched")
	return {"ok":true,"route":view(),"profile":p.duplicate(true),"run":r.duplicate(true),
		"receipts":_last_economic_receipts.duplicate(true),"offers":_landmark_plan.get("items",[]).duplicate(true),
		"durable":false}

func _drops(node_id:String, expected_count:int)->Dictionary:
	var ids: Array=[]
	for base in _catalog.bases:
		ids.append(base.id)
	var base_offers:=W.offer_bases(_graph,node_id,ids)
	if base_offers.size()!=expected_count:
		return _bad("offer_count")
	var items:Array=[]
	for offer in base_offers:
		var result:=I.roll(_catalog,_graph.seed,offer.drop_id,offer.base_id,_graph.run_id)
		if not result.ok:
			return _bad("roll_rejected")
		items.append(result.item)
	return {"ok":true,"items":items}

func enter(expected_head:Variant,next:Variant)->Dictionary:
	if _economy.is_empty() or _phase!="choose" or typeof(expected_head)!=TYPE_STRING or expected_head!=_head \
		or typeof(next)!=TYPE_STRING or next not in _graph.nodes[_node].next:
		return _bad("route_edge")
	var which:String=_graph.nodes[next].role
	var out:Dictionary={}
	if which=="landmark":
		out=_drops(next,2)
	elif which=="evac":
		out=_op(_economy,_profile,_graph.run_id,"evacuate",{},_hash("lift",[_head,next]))
	if not out.is_empty() and not out.ok:
		return out
	var changed:=super.enter(expected_head,next)
	if not changed.ok:
		return changed
	if which=="landmark":
		_landmark_plan={"head":_head,"items":out.items}
	elif which=="evac":
		_economy={"profile":out.profile,"run":out.run}
		_last_economic_receipts=[out.receipt]
		_phase="evacuated_fixture"
		_head=_hash("economic_exit",[_head,out.profile.content_id,out.run.content_id])
	return view()

func leave_beacon(_expected_head:Variant)->Dictionary:
	return _bad("landmark_choice_required")

func secure(expected_head:Variant,choice:Variant)->Dictionary:
	if _phase!="beacon_no_rewards" or typeof(expected_head)!=TYPE_STRING or expected_head!=_head \
		or _landmark_plan.get("head")!=_head or typeof(choice)!=TYPE_STRING or not B._sha(choice):
		return _bad("landmark_scope")
	var out:=_op(_economy,_profile,_graph.run_id,"landmark",{"options":_landmark_plan.items,"choice":choice},_head)
	if not out.ok:
		return out
	var moved:=super.leave_beacon(expected_head)
	if not moved.ok:
		return moved
	_economy={"profile":out.profile,"run":out.run}
	_last_economic_receipts=[out.receipt]
	_landmark_plan={}
	_head=_hash("secured",[_head,out.profile.content_id,out.run.content_id])
	return view()

func _terminal_plan(outcome:String)->Dictionary:
	var pair:=_economy
	var receipts:Array=[]
	var role:String=_graph.nodes[_node].role
	if outcome=="death":
		var death:=_op(pair,_profile,_graph.run_id,"die",{},_scope.challenge)
		if not death.ok:
			return death
		return {"ok":true,"pair":{"profile":death.profile,"run":death.run},"receipts":[death.receipt]}
	if outcome!="victory" or role not in ["elite","boss"]:
		return {"ok":true,"pair":pair,"receipts":receipts}
	var drops:=_drops(_node,1)
	if not drops.ok:
		return drops
	var found:=_op(pair,_profile,_graph.run_id,"found",{"item":drops.items[0]},_scope.challenge)
	if not found.ok:
		return found
	pair={"profile":found.profile,"run":found.run}
	receipts.append(found.receipt)
	if role=="boss":
		var evac:=_op(pair,_profile,_graph.run_id,"evacuate",{},_scope.challenge,1)
		if not evac.ok:
			return evac
		pair={"profile":evac.profile,"run":evac.run}
		receipts.append(evac.receipt)
	return {"ok":true,"pair":pair,"receipts":receipts}

func close_stream(ticket:Variant,final_head:Variant)->Dictionary:
	if _phase!="battle":
		# Exact already accepted duplicate passes only through Stream's strict
		# existing scope and digest check. Do not recalculate/reapply awards.
		return super.close_stream(ticket,final_head)
	if _cursor.is_empty() or not B._sha(final_head) or final_head!=_cursor.head or not _same(ticket,_scope):
		return _bad("wrong_frontier")
	var trusted:=observe(ticket,_cursor.raw)
	if not trusted.ok or trusted.state!=_cursor.stage.boss or trusted.pressed!=_cursor.stage.pressed:
		return _bad("independent_replay_mismatch")
	var outcome:String=trusted.state.outcome
	if outcome not in ["victory","death","draw"]:
		return _bad("nonterminal")
	var candidate:=_terminal_plan(outcome)
	if not candidate.ok:
		return candidate
	var accepted:=super.close_stream(ticket,final_head)
	if not accepted.ok:
		return accepted
	# The trusted parent performed all route validation. This is a synchronous
	# publication in one object, without callbacks or disk claims.
	_economy=candidate.pair
	_last_economic_receipts=candidate.receipts
	if not candidate.receipts.is_empty():
		_head=_hash("economic_result",[_head,_economy.profile.content_id,_economy.run.content_id])
		if outcome=="death":
			_phase="dead_fixture"
		elif _graph.nodes[_node].role=="boss":
			_phase="evacuated_fixture"
	return accepted
