extends SceneTree
const Study:=preload("res://training/expedition_v1_steady_wear/study.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Co:=preload("res://core/expedition/coordinator.gd")
const A:=preload("res://core/expedition/authority.gd")
const Items:=preload("res://core/items/item_resource.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")

var checks:=0
var failures:=0
var scratch:=""
var tried:Array=[]

func _initialize()->void:call_deferred("_exercise")

func yes(passed:bool,detail:String)->bool:
	checks+=1
	if not passed:
		failures+=1
		printerr("FAIL ",detail)
	return passed

func frame(t:int,op:=0)->Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":op}

func launch(session:RefCounted, id:String, seed:int, selected:Dictionary={}, insured:="")->Dictionary:
	return session.dispatch({"kind":"launch","run_id":id,"seed":seed,"archetype":"counter",
		"selection":selected,"insured":insured})

func enter(session:RefCounted, node:String)->Dictionary:
	var v:Dictionary=session.view()
	return session.dispatch({"kind":"enter","run_id":v.run_id,"from":v.node,"to":node})

func secure(session:RefCounted, choice:String)->Dictionary:
	var v:Dictionary=session.view()
	return session.dispatch({"kind":"secure","run_id":v.run_id,"node":v.node,"choice":choice})

func ordinary(session:RefCounted, path:String, lose:bool)->Dictionary:
	var ticket:Dictionary=session.challenge_ticket()
	if ticket.get("encounter")!="fixture":return {}
	var opened:Dictionary=session.resume_battle(ticket)
	if not opened.get("ok",false) or not opened.frames.is_empty():return {}
	var s:Dictionary=opened.state
	var tape:Array=[]
	while s.outcome=="running" and s.tick<400:
		var action:=0
		var z:=C.hazard(s)
		if not lose:
			if not z.is_empty() and z.from_tick==s.tick+1 and C.contains(z,s.x,s.y):action=C.GUARD
			elif s.riposte_until>s.tick+1:action=C.LIGHT
		var f:=frame(s.tick+1,action)
		var r:=C.step(s,f)
		if not r.ok or not session.record_battle_frame(f,ticket).ok:return {}
		s=r.state
		tape.append(f)
	if s.outcome!=("death" if lose else "victory"):return {}
	var same:Dictionary=session.resume_battle(ticket)
	if not same.ok or same.frames!=tape or same.state!=s:return {}
	var ended:Dictionary=session.dispatch({"kind":"battle","run_id":ticket.run_id,"node":ticket.node,
		"challenge":ticket.challenge,"frames":tape})
	if not ended.ok or ended.last_battle!=s.outcome:return {}
	return {"view":ended,"ticks":s.tick,"frames_sha":A.digest(tape),
		"wal_sha":FileAccess.get_sha256(path.path_join("battle_progress").path_join(ticket.challenge+".frames"))}

func new_scope(name:String)->Dictionary:
	var path:=scratch.path_join(name)
	if DirAccess.make_dir_absolute(path)!=OK:return {}
	var session:=Co.new()
	var started:=session.open_session(path,Items.copy_v1(),name,[])
	if not started.ok or not started.owned.is_empty():return {}
	return {"path":path,"session":session,"profile":name}

func first_offer(q:Dictionary,seed:int)->Dictionary:
	var sc:RefCounted=q.session
	var v:=launch(sc,"wear_find_%d"%seed,seed)
	if not v.get("ok",false) or not enter(sc,v.choices[0].id).get("ok",false) \
		or ordinary(sc,q.path,false).is_empty():return {}
	return enter(sc,"beacon")

func _acquire(q:Dictionary,seed:int)->Dictionary:
	var beacon:=first_offer(q,seed)
	if beacon.is_empty() or not beacon.get("ok",false):return {}
	var seen:Array=[]
	for i:Dictionary in beacon.offers:
		seen.append(i.base_id)
		if i.base_id!="echo_seal":continue
		for roll:Dictionary in i.explicit_rolls:
			if roll.affix_id!="steady":continue
			var pledged:=secure(q.session,i.instance_id)
			var evac:=enter(q.session,"lift")
			if not pledged.get("ok",false) or not evac.get("ok",false) or evac.outcome!="evacuated" \
				or not R.Typed._typed_equal(evac.owned.get(i.instance_id),i) or not evac.wear.is_empty():return {}
			return {"item":i,"original":int(roll.value),"seed":seed,"offers":seen}
	return {"miss":true,"offers":seen,"seed":seed}

func _pin(q:Dictionary)->Dictionary:
	var sc:RefCounted=q.session
	return {"format":Study.FORMAT,"profile":q.profile,"seq":sc._route_seq,"genesis":FileAccess.get_sha256(q.path.path_join("genesis")),
		"tip":sc._tip_file_sha,"store":("steady store "+q.profile).sha256_text(),"epoch":("steady epoch "+q.profile).sha256_text()}

func _wear_and_reach(q:Dictionary,gear:Dictionary,risk_seed:int,insured:bool)->Dictionary:
	var sc:RefCounted=q.session
	var i:Dictionary=gear.item
	var selection:={"relic_1":i.instance_id}
	var risky:=launch(sc,"wear_risk_contract",risk_seed,selection,i.instance_id if insured else "")
	if not risky.get("ok",false) or risky.receipts.size()!=1 or not risky.receipts[0].outcome.has("risk"):
		return {}
	var risk:Dictionary=risky.receipts[0].outcome.risk
	if (insured and not risk.is_empty()) or (not insured and (risk.get("affix_id")!="steady" \
		or risk.get("instance_id")!=i.instance_id or risk.get("from")!=gear.original or risk.get("to")!=gear.original-1)):
		return {}
	if not enter(sc,risky.choices[0].id).get("ok",false):return {}
	var death:=ordinary(sc,q.path,true)
	if death.is_empty() or not R.Typed._typed_equal(death.view.wear,{} if insured else {i.instance_id:risk}) \
		or death.view.owned.get(i.instance_id)!=i:
		return {}
	var v:=launch(sc,"wear_study_quarry",186001,selection)
	if not v.get("ok",false) or not enter(sc,v.choices[0].id).get("ok",false) or ordinary(sc,q.path,false).is_empty():
		return {}
	v=enter(sc,"beacon")
	if not v.get("ok",false) or v.offers.size()!=2:return {}
	v=secure(sc,v.offers[0].instance_id)
	if not v.get("ok",false):return {}
	var path:Array=["landing",A.W.for_run(v.run_id,v.seed).nodes.landing.next[0],"beacon"]
	if v.choices.any(func(x:Dictionary)->bool:return x.id=="spillway"):
		if not enter(sc,"spillway").get("ok",false) or ordinary(sc,q.path,false).is_empty():return {}
		path.append("spillway")
	v=enter(sc,"breach")
	if not v.get("ok",false):return {}
	path.append("breach")
	var ticket:Dictionary=sc.challenge_ticket()
	var opened:Dictionary=sc.resume_battle(ticket)
	if not opened.get("ok",false) or not opened.frames.is_empty() or opened.state.tick!=0:return {}
	return {"pin":_pin(q),"risk":risk,"death":death,"ticket":ticket,"path":path,"initial":opened.state}

func files(dir:String)->Dictionary:
	var out:={}
	for file:String in DirAccess.get_files_at(dir):
		out[file]=FileAccess.get_sha256(dir.path_join(file))
	for sub:String in DirAccess.get_directories_at(dir):
		out[sub]=files(dir.path_join(sub))
	return out

func _copy_tree(a:String,b:String)->bool:
	if DirAccess.make_dir_absolute(b)!=OK:return false
	for f:String in DirAccess.get_files_at(a):
		if DirAccess.copy_absolute(a.path_join(f),b.path_join(f))!=OK:return false
	for d:String in DirAccess.get_directories_at(a):
		if not _copy_tree(a.path_join(d),b.path_join(d)):return false
	return true

func _refuse_modified_past_wal(q:Dictionary,e:Dictionary)->bool:
	var dest:=scratch.path_join("copied_worn_control")
	if not _copy_tree(q.path,dest) or not Study.open(dest,e.pin).ok:return false
	var folder:=dest.path_join("battle_progress")
	for name:String in DirAccess.get_files_at(folder):
		var path:=folder.path_join(name)
		if FileAccess.get_sha256(path)!=e.death.wal_sha:continue
		var f:=FileAccess.open(path,FileAccess.READ_WRITE)
		if not f or f.get_length()<30:return false
		f.seek(f.get_length()-1)
		var prev:=f.get_8()
		f.seek(f.get_length()-1)
		f.store_8(prev^1)
		f.close()
		return Study.open(dest,e.pin).get("error")=="steady_past_tape"
	return false

func _effect(r:Dictionary, kind:String)->bool:
	return r.events.any(func(e:Dictionary)->bool:return e.kind==kind)

func _bare_case(early:int, until:int, unused:Dictionary)->Dictionary:
	var s:=unused
	var reader:Dictionary={}
	for i in range(1,until+1):
		var code:=C.GUARD if i in [early,until] else 0
		reader=C.step(s,frame(i,code))
		if not reader.ok:return {}
		s=reader.state
	return reader

func _case(q1:Dictionary,q2:Dictionary,u:Dictionary,v:Dictionary,early:int)->Dictionary:
	var a:=Study.open(q1.path,u.pin)
	var b:=Study.open(q2.path,v.pin)
	if not a.ok or not b.ok:return {}
	var left:Variant=a.binding
	var right:Variant=b.binding
	var last:Dictionary={}
	var warn:int=0
	var impact:int=0
	var setup:Dictionary={}
	for t in range(1,200):
		var ld:Dictionary=left.view()
		var rd:Dictionary=right.view()
		var x:=ld.duplicate(true)
		var y:=rd.duplicate(true)
		x.erase("guard_ready")
		y.erase("guard_ready")
		if not yes(x==y,"only guard readiness differs before impact"):return {}
		var code:=C.GUARD if t==early or (impact!=0 and t==impact) else 0
		var f:=frame(t,code)
		var ln:Dictionary=left.step(f)
		var rn:Dictionary=right.step(f)
		if not yes(ln.ok and rn.ok,"ordinary opcode accepted by both experimental scopes"):return {}
		if t==early:
			if not yes(_effect(ln,"guard") and _effect(rn,"guard") and ln.state.guard_until==rn.state.guard_until,
				"same real early Guard action; only recovery differs"):return {}
			setup={"fresh_ready":ln.state.guard_ready,"worn_ready":rn.state.guard_ready,"guard_end":ln.state.guard_until}
		if warn==0 and _effect(ln,"warning"):
			if not yes(R.Typed._typed_equal(C.hazard(ln.state),C.hazard(rn.state)),
				"same actual committed hazard"):return {}
			warn=t
			impact=C.hazard(ln.state).from_tick
		if t==impact:
			last={"fresh":ln,"worn":rn,"warn":warn,"impact":impact,"setup":setup,"zone":C.hazard(ln.state)}
			break
	return last

func _exercise()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not argv[0].is_absolute_path() or not DirAccess.dir_exists_absolute(argv[0]) \
		or not DirAccess.get_files_at(argv[0]).is_empty() or not DirAccess.get_directories_at(argv[0]).is_empty():
		quit(2);return
	scratch=argv[0]
	var recipe:Dictionary={}
	for seed in range(184001,184017):
		var discovery:=new_scope("steady_lab_find_"+str(seed))
		if discovery.is_empty():quit(1);return
		var found:=_acquire(discovery,seed)
		if found.is_empty():quit(1);return
		tried.append({"seed":seed,"miss":found.get("miss",false)})
		if not found.get("miss",false):
			recipe=found
			break
	if not yes(not recipe.is_empty(),"bounded real fresh acquisition found a naturally rolled steady"):quit(1);return
	var fresh:=new_scope("steady_lab_fresh")
	var worn:=new_scope("steady_lab_worn")
	var one:=_acquire(fresh,recipe.seed)
	var two:=_acquire(worn,recipe.seed)
	if not yes(not one.is_empty() and one==two and one==recipe and one.item.base_id=="echo_seal",
		"separately earned byte-identical same relic; no profile grants"):quit(1);return
	var risk_seed:=-1
	for n in range(185001,185017):
		var pre:=A.M._risk(n,{"relic_1":one.item},"",{})
		if pre.get("affix_id")=="steady":
			risk_seed=n
			break
	if not yes(risk_seed>0,"bounded Meta risk forecast, not an accepted death or stage"):quit(1);return
	var protected:=_wear_and_reach(fresh,one,risk_seed,true)
	var damaged:=_wear_and_reach(worn,two,risk_seed,false)
	if not yes(not protected.is_empty() and not damaged.is_empty() and protected.death.frames_sha==damaged.death.frames_sha \
		and protected.death.ticks==damaged.death.ticks and protected.initial==damaged.initial and \
		protected.path==damaged.path and protected.ticket.challenge!=damaged.ticket.challenge,
		"real matched death, only insured one's committed wear differs; identical subsequent boss context"):
		quit(1);return
	var before1:=files(fresh.path)
	var before2:=files(worn.path)
	var a:=Study.open(fresh.path,protected.pin)
	var b:=Study.open(worn.path,damaged.pin)
	if not yes(a.ok and b.ok and a.binding.view()==b.binding.view() and a.stamp.record.item==b.stamp.record.item \
		and a.stamp.record.original==b.stamp.record.original and a.stamp.record.effective==one.original \
		and b.stamp.record.effective==one.original-1 and a.stamp.record.instance_sha==b.stamp.record.instance_sha \
		and a.stamp.record.loadout_sha!=b.stamp.record.loadout_sha \
		and a.stamp.record.wear.is_empty() and b.stamp.record.wear==damaged.risk \
		and a.stamp.record.deaths.size()==1 and b.stamp.record.deaths.size()==1 and not b.settles and not b.default,
		"wear-stamped issuer reads exact committed effective rolls, death receipt and original item"):quit(1);return
	var old_pin:Dictionary=damaged.pin.duplicate()
	old_pin.tip=protected.pin.tip
	var numeric:Dictionary=damaged.pin.duplicate()
	numeric.effective=99
	var f:=frame(1,0)
	f.steady=99
	yes(not Study.open(worn.path,old_pin).ok and not Study.open(worn.path,numeric).ok \
		and not b.binding.step(f).ok and b.binding.view()==damaged.initial,
		"refuse supplied numeric, mixed pin and malformed wire before any effect")
	var external:Dictionary=b.binding.context()
	external.record.effective=3
	yes(b.binding.context().record.effective==one.original-1,"detached view cannot grant user timing")
	var probe:=_case(fresh,worn,protected,damaged,-1)
	if not yes(not probe.is_empty() and probe.impact==52 and probe.warn==34,"actual first real committed warning"):quit(1);return
	var early:int=probe.impact-(Study.ORDINARY_GUARD-one.original)
	var pair:=_case(fresh,worn,protected,damaged,early)
	var wrong:=_case(fresh,worn,protected,damaged,early+2)
	var exact:=_bare_case(early,probe.impact,protected.initial)
	var timely_exact:=_bare_case(-1,probe.impact,protected.initial)
	if not yes(not pair.is_empty() and not wrong.is_empty() and not exact.is_empty() and not timely_exact.is_empty(),
		"all matched real controls reached"):quit(1);return
	yes(pair.setup.fresh_ready==pair.impact and pair.setup.worn_ready==pair.impact+1 \
		and pair.fresh.state.hp==12 and pair.worn.state.hp==6 and _effect(pair.fresh,"parry") \
		and _effect(pair.worn,"damage") and exact.state.hp==6 and _effect(exact,"damage"),
		"one authentic wear point closes the same one-tick Guard recovery window")
	yes(probe.fresh.state.hp==12 and probe.worn.state.hp==12 and timely_exact.state.hp==12 \
		and _effect(probe.fresh,"parry") and _effect(probe.worn,"parry") and _effect(timely_exact,"parry"),
		"free timely ordinary Guard protects all three; no necessity or superiority claim")
	yes(wrong.fresh.state.hp==6 and wrong.worn.state.hp==6 and _effect(wrong.fresh,"damage") and _effect(wrong.worn,"damage"),
		"both versions lose on worse real trigger; freshness cannot buy an invulnerability shortcut")
	yes(R.Typed._typed_equal(exact.state,pair.worn.state) and R.Typed._typed_equal(exact.events,pair.worn.events),
		"effective zero precisely reduces to legacy combat on that matched tape")
	yes(_refuse_modified_past_wal(worn,damaged),
		"altered actual risk-death WAL refuses despite unchanged authority route tip/ledger")
	var again:=_case(fresh,worn,protected,damaged,early)
	yes(again==pair and files(fresh.path)==before1 and files(worn.path)==before2,
		"deterministic pair from same sealed journals; read-only evidence unchanged")
	print("EARNED STEADY WEAR ",checks-failures,"/",checks,
		" recipe=",recipe.seed," search=",tried.size()," risk_seed=",risk_seed," death_equal_tick=",protected.death.ticks,
		" affix=",one.original,"->",b.stamp.record.effective," early=",early," impact=",pair.impact,
		" readiness=",pair.setup.fresh_ready,"/",pair.setup.worn_ready,
		" paired_hp=",pair.fresh.state.hp,"/",pair.worn.state.hp," timely_hp=12/12/12 wrong_time_hp=6/6",
		" original_item=",a.stamp.record.instance_sha," rules=",Study.rule_hash()," default=false")
	quit(0 if failures==0 else 1)
