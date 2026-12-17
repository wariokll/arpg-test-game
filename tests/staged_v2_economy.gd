extends "staged_v2_route.gd"
const E:=preload("res://training/expedition_v2_route/route_economy.gd")
const FIRST:="8149aa4ff9e28f8940512cfde900d723a287c6bddc85e88ffd8ae05ff7ca21e8"
const SECOND:="5281916cb55a5243704a5a063e9f5a90d13878668e86df8d2db04f4f64f6fbe3"
const BOSS:="01e4250d601e8a5410d43d9f6a7a64ce4fee07e5e76fbaa1aeac550db7374016"

func _feed(r:RefCounted,t:Dictionary,raw:PackedByteArray)->Dictionary:
	var ack:Dictionary=r.begin_stream(t)
	for i in range(0,raw.size(),7):
		if not ack.ok:
			return ack
		ack=r.append_frame(t,ack.head,raw.slice(i,i+7))
	return ack

func _beacon(origin:String)->Dictionary:
	var r:=E.new()
	var slots:=["","guard","","stone_debt"] if origin=="counter" else ["","mine","","return_thread"]
	expect(r.initial_launch(R.FORMAT,"econ_"+origin,"quarry-v2-golden",0,origin,slots,"explicit_fixture_no_gear").get("error")=="economy_launch_contract","old fixture mode cannot enter new economy")
	var route:=r.initial_launch(E.EconomyFormat,"econ_"+origin,"quarry-v2-golden",0,origin,slots,"explicit_fixture_no_gear")
	expect(route.ok,"fresh economy")
	if not route.ok: return route
	var initial:=r.economy_view()
	expect(initial.profile.revision==1 and initial.run.revision==1 and initial.profile.payload.owned.is_empty(),"known empty launch")
	var inside:=r.enter(route.route_head,route.next[0].id)
	var tape:PackedByteArray=make_base(inside.scope).tape
	var ack:=_feed(r,inside.scope,tape)
	if not ack.ok: return ack
	var ended:=r.close_stream(inside.scope,ack.head)
	expect(ended.ok and ended.receipt.outcome=="victory" and r.economy_view().run.revision==1,"ordinary clear does not roll")
	var b:=r.enter(r.view().route_head,"beacon")
	var ready:=r.economy_view()
	expect(ready.offers.size()==2 and ready.offers[0].instance_id==FIRST and ready.offers[1].instance_id==SECOND,
		"actual pinned catalog offer IDs: "+str(ready.offers.map(func(x):return x.instance_id)))
	expect(r.leave_beacon(b.route_head).get("error")=="landmark_choice_required","no bypass by leaving beacon")
	expect(not r.secure(b.route_head,"b".repeat(64)).ok and r.economy_view()==ready,"cannot wear or pick a synthetic item")
	var picked:=r.secure(b.route_head,FIRST)
	expect(picked.ok,"choice with issued ID")
	var meta:=r.economy_view()
	expect(meta.profile.revision==2 and meta.run.revision==2 and meta.profile.payload.owned.keys()==[FIRST]
		and meta.run.payload.seen.has(FIRST) and meta.run.payload.seen.has(SECOND)
		and meta.run.payload.pending.is_empty(),"exactly one secured, both consumed")
	expect(not r.secure(b.route_head,SECOND).ok and r.economy_view()==meta,"choice cannot repeat")
	return {"ok":true,"route":r}

func complete(origin:String)->void:
	var r0:=_beacon(origin)
	if not r0.ok: expect(false,"beacon "+str(r0)); return
	var r:RefCounted=r0.route
	var b:Dictionary=r.enter(r.view().route_head,"breach")
	var label:="debt" if origin=="counter" else "thread"
	var path:String=get_script().resource_path.get_base_dir().path_join("fixtures/staged_route/"+label+".hex")
	var witness:=FileAccess.get_file_as_string(path).strip_edges().hex_decode()
	var prefix:=_feed(r,b.scope,witness.slice(0,witness.size()-7))
	if not prefix.ok: expect(false,"boss prefix "+str(prefix)); return
	var before:Dictionary=r.economy_view()
	expect(r.close_stream(b.scope,prefix.head).get("error")=="nonterminal" and r.economy_view()==before,"no unfinished loot")
	var done:Dictionary=r.append_frame(b.scope,prefix.head,witness.slice(witness.size()-7))
	if not done.ok: expect(false,"boss terminal"); return
	var no_op:Dictionary=r.economy_view()
	expect(r.close_stream({},done.head).get("error")=="wrong_frontier" and r.economy_view()==no_op,"no forged terminal ticket")
	var won:Dictionary=r.close_stream(b.scope,done.head)
	expect(won.ok and won.receipt.outcome=="victory","real boss victorious")
	var result:Dictionary=r.economy_view()
	expect(result.run.revision==4 and result.profile.revision==3 and result.run.payload.stage=="evacuated"
		and result.profile.payload.owned.has(BOSS) and result.profile.payload.owned.has(FIRST)
		and result.profile.payload.owned.size()==2 and result.run.payload.pending.is_empty(),"award + evacuated together, exact canonical IDs")
	expect(result.receipts.size()==2 and result.receipts[0].kind=="found" and result.receipts[1].kind=="evacuate"
		and result.receipts[0].op_id!=result.receipts[1].op_id,"two economic operations but one visible state")
	expect(r.close_stream(b.scope,done.head).get("duplicate",false) and r.economy_view()==result,"same close never adds another drop")
	print("ECONOMY V2 ",origin," ",result.run.payload.stage," profile/run=",result.profile.revision,"/",result.run.revision)

func other_paths()->void:
	var r0:=_beacon("counter")
	if not r0.ok: expect(false,"beacon"); return
	var r:RefCounted=r0.route
	var lift:Dictionary=r.enter(r.view().route_head,"lift")
	var out:Dictionary=r.economy_view()
	expect(lift.ok and out.run.payload.stage=="evacuated" and out.profile.payload.owned.keys()==[FIRST] and out.receipts.size()==1,"lift does not grant boss item")
	var dead0:=_beacon("counter")
	if not dead0.ok: expect(false,"beacon"); return
	var q:RefCounted=dead0.route
	var gate:Dictionary=q.enter(q.view().route_head,"gate")
	var elite:Dictionary=make_base(gate.scope)
	var elite_ack:=_feed(q,gate.scope,elite.tape)
	expect(elite_ack.ok and q.close_stream(gate.scope,elite_ack.head).get("receipt",{}).get("outcome")=="victory","real elite victory finds pending drop")
	if not elite_ack.ok or q.view().phase!="choose": return
	var pending:Dictionary=q.economy_view()
	expect(pending.run.payload.pending.size()==1 and pending.profile.payload.owned.keys()==[FIRST],"elite item pending, landmark already secured")
	var pending_id:String=pending.run.payload.pending.keys()[0]
	var b:Dictionary=q.enter(q.view().route_head,"breach")
	var raw:=PackedByteArray()
	for t in range(1,140): raw.append_array(PackedByteArray([2,t&255,t>>8,1,49,0,0]))
	var d:=_feed(q,b.scope,raw)
	expect(d.ok and q.close_stream(b.scope,d.head).get("receipt",{}).get("outcome")=="death","genuine boss death")
	if not d.ok:return
	var loss:Dictionary=q.economy_view()
	expect(loss.run.payload.stage=="dead" and loss.profile.payload.owned.keys()==[FIRST] and loss.profile.payload.wear.is_empty()
		and loss.receipts.size()==1 and loss.run.payload.pending.is_empty()
		and loss.receipts[0].outcome.lost==[pending_id],"secure item survives, pending lost, empty equipment has nothing to wear")
	var dr:=E.new()
	var a:=dr.initial_launch(E.EconomyFormat,"econ_draw","quarry-v2-golden",0,"counter",["","guard","","stone_debt"],"explicit_fixture_no_gear")
	var g:=dr.enter(a.route_head,a.next[0].id)
	var before:=dr.economy_view()
	var ack:=_feed(dr,g.scope,idle(true,3600))
	expect(ack.ok and dr.close_stream(g.scope,ack.head).get("receipt",{}).get("outcome")=="draw","genuine V2 draw")
	var after:=dr.economy_view()
	expect(after.profile==before.profile and after.run==before.run and after.receipts.is_empty(),"draw does not mutate meta ledger or revisions")

func _initialize()->void:
	complete("counter")
	complete("trapper")
	other_paths()
	print("V2 ROUTE ECONOMY checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 1)
