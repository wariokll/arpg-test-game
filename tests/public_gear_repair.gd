extends SceneTree
# Ordinary system integration: real equipment earned by an authoritative fight,
# then an actual death; the unmodified host's gear UI repairs just that item.
const A:=preload("res://core/expedition/authority.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Co:=preload("res://core/expedition/coordinator.gd")
const Cat:=preload("res://core/items/item_resource.gd")
const Host:=preload("res://ui/expedition_host/host.gd")

var checked:=0
var failed:=0
var raw:=Cat.copy_v1()

func _initialize()->void: call_deferred("_exercise")

func yes(value:bool,why:String)->bool:
	checked+=1
	if not value:
		failed+=1
		printerr("FAIL ",why)
	return value

func files(path:String)->Dictionary:
	var all:={}
	for file:String in DirAccess.get_files_at(path):
		all[file]=FileAccess.get_sha256(path.path_join(file))
	for sub:String in DirAccess.get_directories_at(path):
		var more:=files(path.path_join(sub))
		for rel:String in more:
			all[sub.path_join(rel)]=more[rel]
	return all

func copy_case(src:String,dst:String)->bool:
	if DirAccess.make_dir_absolute(dst)!=OK:return false
	for f:String in DirAccess.get_files_at(src):
		if DirAccess.copy_absolute(src.path_join(f),dst.path_join(f))!=OK:return false
	for sub:String in DirAccess.get_directories_at(src):
		if not copy_case(src.path_join(sub),dst.path_join(sub)):return false
	return true

func old_same(old:Dictionary, now:Dictionary)->bool:
	for k in old:
		if now.get(k)!=old[k]:return false
	return true

func open_case(dir:String)->Variant:
	var co:=Co.new()
	return co if co.open_session(dir,raw,"local_player",[]).ok else null

func launch(co:Variant,id:String,seed:int,gear:Dictionary={},insured:String="")->Dictionary:
	return co.dispatch({"kind":"launch","run_id":id,"seed":seed,"archetype":"counter","selection":gear,"insured":insured})

func enter(co:Variant,room:String)->Dictionary:
	var v:Dictionary=co.view()
	return co.dispatch({"kind":"enter","run_id":v.run_id,"from":v.node,"to":room})

func fight(co:Variant, lose:bool)->Dictionary:
	var t:Dictionary=co.challenge_ticket()
	var opened:Dictionary=co.resume_battle(t)
	if not opened.get("ok",false) or not opened.frames.is_empty():return {}
	var s:Dictionary=opened.state
	var frames:Array=[]
	while s.outcome=="running" and s.tick<400:
		var action:=0
		var z:=C.hazard(s)
		if not lose:
			if not z.is_empty() and z.from_tick==s.tick+1: action=C.GUARD
			elif s.riposte_until>s.tick+1: action=C.LIGHT
		var f:={"tick":s.tick+1,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":action}
		var step:=C.step(s,f)
		if not step.ok or not co.record_battle_frame(f,t).ok:return {}
		s=step.state
		frames.append(f)
	if s.outcome!=("death" if lose else "victory"):return {}
	var confirmed:Dictionary=co.resume_battle(t)
	if not confirmed.ok or confirmed.frames!=frames or confirmed.state!=s:return {}
	return co.dispatch({"kind":"battle","run_id":t.run_id,"node":t.node,"challenge":t.challenge,"frames":frames})

func seed_case(dir:String,insured:bool)->bool:
	if DirAccess.make_dir_absolute(dir)!=OK:return false
	var co:Variant=open_case(dir)
	if co==null or not co.view().owned.is_empty():return false
	var first:=launch(co,"q3_prep_01",186001)
	if not first.ok or not enter(co,first.choices[0].id).ok or not fight(co,false).get("ok",false):return false
	var beacon:=enter(co,"beacon")
	if not beacon.ok or beacon.offers[0].base_id!="echo_seal":return false
	var id:String=beacon.offers[0].instance_id
	var earned:Dictionary=co.dispatch({"kind":"secure","run_id":beacon.run_id,"node":"beacon","choice":id})
	if not earned.ok or not enter(co,"lift").ok or not co.view().owned.has(id):return false
	var risk:=launch(co,"q3_wear_00",186005,{"relic_1":id},id if insured else "")
	if not risk.ok or not enter(co,risk.choices[0].id).ok:return false
	var done:=fight(co,true)
	return done.get("ok",false) and done.outcome=="dead" and done.wear.has(id)!=insured

func action(desk:Variant,id:String)->bool:
	var b:Button=desk._buttons.get(id)
	if not yes(is_instance_valid(b) and not b.disabled and b.is_visible_in_tree(),"visible ordinary gear action "+id):
		return false
	b.grab_focus()
	for down:bool in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.pressed=down
		e.button_index=JOY_BUTTON_A
		root.push_input(e,true)
	return true

func expect_error(co:Variant,dir:String,cmd:Dictionary,error:String)->bool:
	var before:=files(dir)
	var actual:Dictionary=co.dispatch(cmd)
	return yes(not actual.get("ok",false) and actual.get("error")==error and files(dir)==before,
		"no bytes changed on "+error+" (got "+str(actual.get("error"))+")")

func request(v:Dictionary,id:String)->Dictionary:
	return {"kind":"repair","run_id":v.run_id,"expected_profile_revision":v.repair.profile_revision,"instance_id":id}

func echo(v:Dictionary)->String:
	for id:String in v.owned:
		if v.owned[id].base_id=="echo_seal" and v.owned[id].run_id=="q3_prep_01":return id
	return ""

func actual_meta(dir:String,prior:Dictionary,cmd:Dictionary)->bool:
	var ledger:=dir.path_join("ledger")
	var after:=Co.Store.load(ledger)
	var op:={"id":"rt_"+A.digest([A.ADAPTER,A.digest(cmd),"repair"]),"kind":"repair",
		"body":{"instance_id":cmd.instance_id},"profile_id":prior.profile.payload.id,
		"run_id":cmd.run_id,"profile_rev":prior.profile.revision,"run_rev":prior.run.revision}
	var expected:=A.M.propose(raw,prior.profile,prior.run,op)
	return yes(after.ok and expected.ok and after.profile==expected.profile and after.run==expected.run \
		and after.receipt==expected.receipt and after.generation==prior.generation+1 \
		and after.receipt.outcome=={"repaired":cmd.instance_id,"cost":1},"one exact Meta checkpoint/receipt, with original prior revisions")

func ui_scope(dir:String)->bool:
	var old_files:=files(dir)
	var home:=Host.new()
	home.data_dir_override=dir
	root.add_child(home)
	await process_frame
	var co:Variant=home.session
	var v:Dictionary=co.view()
	if not yes(v.get("ok",false) and v.phase=="finished" and v.wear.size()==1 \
			and v.repair.charges==1 and files(dir)==old_files,"existing normal journey opens unchanged"):return false
	var id:=echo(v)
	if not yes(not id.is_empty() and v.wear.has(id),"real previously earned Echo is worn"):return false
	var cmd:=request(v,id)
	var old_projection:=Co.Store.load(dir.path_join("ledger"))
	var event_before:int=co._route_seq
	var wrong:=cmd.duplicate(true)
	wrong["score"]=100
	if not expect_error(co,dir,wrong,"repair_shape"):return false
	wrong=cmd.duplicate(true)
	wrong.expected_profile_revision=float(cmd.expected_profile_revision)
	if not expect_error(co,dir,wrong,"repair_shape"):return false
	wrong=cmd.duplicate(true)
	wrong.expected_profile_revision-=1
	if not expect_error(co,dir,wrong,"repair_stale"):return false
	wrong=cmd.duplicate(true)
	wrong.run_id="different_run"
	if not expect_error(co,dir,wrong,"repair_stale"):return false
	wrong=cmd.duplicate(true)
	wrong.instance_id="e".repeat(64)
	if not expect_error(co,dir,wrong,"repair_item"):return false
	# Actual viewport A on the ordinary Gear UI; Cancel is initially focused.
	var desk:Variant=home.desk
	if not action(desk,"camp") or not action(desk,"gear") or not action(desk,"repair_"+id):return false
	if not yes(desk._confirm.cmd==cmd and desk._confirm.text.contains("1 заряд") \
		and desk._confirm.text.contains("%d → %d"%[v.wear[id].to,v.wear[id].from]) \
		and desk._buttons["cancel"].has_focus() and files(dir)==old_files,"exact item, cost and restored value shown with safe initial focus"):
		return false
	if not action(desk,"cancel"):return false
	if not yes(desk._buttons["repair_"+id].has_focus() and files(dir)==old_files,"cancel preserves focus and all bytes"):return false
	if not action(desk,"repair_"+id) or not action(desk,"accept"):return false
	var after:Dictionary=co.view()
	if not yes(after.repair.charges==0 and after.repair.profile_revision==v.repair.profile_revision+1 \
		and after.wear.is_empty() and after.owned==v.owned and after.loadout==v.loadout \
		and after.contract_wins==v.contract_wins and after.outcome==v.outcome and after.node==v.node \
		and after.phase=="finished" and after.last_battle==v.last_battle and after.pending==v.pending, \
		"only exact item's wear and budget change; never rewrite acquired items, outcomes or last deployed loadout"):return false
	if not yes(not desk._buttons.has("repair_"+id) and desk._notice.contains("Починено"),"clear confirmed result and no second repair button"):return false
	var now:=files(dir)
	var route:=bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join("%06d.event"%(event_before+1)))) as Dictionary
	if not yes(co._route_seq==event_before+1 and now.size()==old_files.size()+5 and old_same(old_files,now) \
		and route.data.command==cmd,"one new route event/tip and three Meta files, not a byte of old history changed") \
		or not actual_meta(dir,old_projection,cmd):return false
	if not expect_error(co,dir,cmd,"repair_already_applied"):return false
	var reopened:Variant=open_case(dir)
	if not yes(reopened!=null and reopened.view()==after and files(dir)==now,"cold reopen preserves repair, charge and all bytes"):return false
	if not expect_error(reopened,dir,cmd,"repair_already_applied"):return false
	var deployed:=launch(co,"repair_budget_test_again",186005,{"relic_1":id})
	if not yes(deployed.get("ok",false) and deployed.loadout.effective_rolls[id]==v.owned[id].explicit_rolls
		and deployed.loadout.equipped.relic_1==v.owned[id],"next ordinary run actually deploys canonical restored numeric rolls"):return false
	if not expect_error(co,dir,cmd,"repair_stale"):return false
	var active:=cmd.duplicate()
	active.run_id=deployed.run_id
	if not expect_error(co,dir,active,"repair_in_hub_only"):return false
	if not enter(co,deployed.choices[0].id).ok:return false
	var dead:=fight(co,true)
	if not yes(dead.get("ok",false) and dead.outcome=="dead" and dead.wear.has(id) \
		and dead.repair.charges==0,"another real death may wear same item but does not refill charge"):return false
	if not expect_error(co,dir,request(dead,id),"repair_unavailable"):return false
	desk.refresh()
	if not action(desk,"camp") or not action(desk,"gear"):return false
	if not yes(not desk._buttons.has("repair_"+id),"depleted repair shown without selectable payment"):return false
	home.queue_free()
	await process_frame
	return true

func insured_scope(dir:String)->bool:
	var old:=files(dir)
	var co:Variant=open_case(dir)
	if not yes(co!=null and files(dir)==old,"cold insured profile unchanged"):return false
	var v:Dictionary=co.view()
	var id:=echo(v)
	if not yes(v.repair.charges==1 and not id.is_empty() and v.wear.is_empty(),"actual insured item intact with its original charge"):return false
	return expect_error(co,dir,request(v,id),"repair_unavailable")

func interrupted(dir:String)->bool:
	var co:Variant=open_case(dir)
	if co==null:return false
	var v:Dictionary=co.view()
	var cmd:=request(v,echo(v))
	var old:=files(dir)
	var before:=Co.Store.load(dir.path_join("ledger"))
	co._stop_after_event_for_test=true
	var lost:Dictionary=co.dispatch(cmd)
	var mid:=files(dir)
	if not yes(lost.get("error")=="injected_after_route_commit" and mid.size()==old.size()+2 and old_same(old,mid),
		"simulated lost ACK after immutable command/tip, before Meta projection"):return false
	if not yes(Co.Store.load(dir.path_join("ledger")).head==before.head,"before reopen Meta unchanged"):return false
	var cold:Variant=open_case(dir)
	if not yes(cold!=null,"cold existing Coordinator finishes pending repair"):return false
	return actual_meta(dir,before,cmd) and yes(cold.view().repair.charges==0 and cold.view().wear.is_empty(),"repair projected once") \
		and expect_error(cold,dir,cmd,"repair_already_applied")

func _exercise()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,3] or not args[0].is_absolute_path() or DirAccess.make_dir_absolute(args[0])!=OK:
		quit(2);return
	root.size=Vector2i(960,640)
	var worn:=args[0].path_join("worn")
	var insured:=args[0].path_join("insured")
	var recover:=args[0].path_join("recover")
	var made:=false
	if args.size()==1:
		made=seed_case(worn,false) and seed_case(insured,true)
	else:
		made=copy_case(args[1],worn) and copy_case(args[2],insured)
	if not yes(made and copy_case(worn,recover),"disposable real worn/insured cases"):
		quit(1);return
	if not await ui_scope(worn) or not insured_scope(insured) or not interrupted(recover):
		quit(1);return
	print("PUBLIC GEAR REPAIR ",checked-failed,"/",checked," durable normal command, no double spend")
	quit(0 if failed==0 else 1)
