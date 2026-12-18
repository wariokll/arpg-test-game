extends "./study_retension_private_room.gd"
const Journal:=preload("res://training/expedition_v1_knowledge_actions/room_journal.gd")
const Co:=Journal.Co
const Cat:=preload("res://core/items/item_resource.gd")
const ID:="knowledge_lab_persist"
const EVIDENCE:="supervisor.bin"
var base:=""
var wal:=""

func _copy_tree(from:String,to:String)->bool:
	if DirAccess.make_dir_absolute(to)!=OK:return false
	for f:String in DirAccess.get_files_at(from):
		if DirAccess.copy_absolute(from.path_join(f),to.path_join(f))!=OK:return false
	for d:String in DirAccess.get_directories_at(from):
		if not _copy_tree(from.path_join(d),to.path_join(d)):return false
	return true

func _start()->bool:
	if DirAccess.make_dir_absolute(path)!=OK or DirAccess.make_dir_absolute(wal)!=OK:return false
	host=Trial.new()
	if not host.configure_private_review(path,ID) or not yes(not host.enable_private_retension_journal(wal,null) \
		and not host.enable_private_retension_journal(path,Journal.VERSION) \
		and host.enable_private_retension_journal(wal,Journal.VERSION),"fresh isolated namespace and exact version only"):
		return false
	root.add_child(host)
	await process_frame
	if not pick("origin_trapper",true) or not pick("launch",true) or not win_first() or not pick("room_beacon",true):return false
	var kept:Dictionary=host.session.view().offers[0]
	if not pick("item_"+kept.instance_id,true) or not pick("accept",true) or not pick("room_lift",true):return false
	press_key(KEY_ESCAPE)
	host._open_retension_room({"ok":true,"role":"trapper","returned_by_lift":true})
	if not yes(not is_instance_valid(host._room) and snapshot(wal).is_empty(),"known-but-unreturned creates no journal"):return false
	if not pick("room_lift",true) or not pick("accept",true) or not pick("camp",true) or not pick("retension_review",true):return false
	accepted=Gate.inspect(host.session)
	saved=snapshot(path)
	return yes(accepted.ok and accepted.role=="trapper" and host.session._route_seq==7,"ordinary verified first return")

func _case_copy(lab:String)->bool:
	return DirAccess.make_dir_absolute(lab)==OK and _copy_tree(path,lab.path_join("camp")) \
		and _copy_tree(wal,lab.path_join(Journal.ROOT_NAME))

func _cold_case(lab:String)->Co:
	var c:=Co.new()
	var location:=lab.path_join("camp")
	var before:=snapshot(location)
	var r:=c.open_session(location,Cat.copy_v1(),ID,[])
	if not r.ok or snapshot(location)!=before or not R.Typed._typed_equal(Gate.inspect(c),accepted):return null
	return c

func _fault(lab:String,pin:Dictionary,phase:String)->bool:
	var co:=_cold_case(lab)
	if co==null:return false
	var local:=lab.path_join(Journal.ROOT_NAME)
	var node:=RoomScene.instantiate()
	if not node.prepare_persisted(co,accepted,0,true,local,Journal.VERSION,pin):return false
	root.add_child(node)
	await process_frame
	var last:Dictionary=node.observation()
	node._binding._rules._phase_for_test=func(p:String,name:String)->bool:return p==phase and name=="000010.frame"
	_press_c(phase=="renamed")
	press_key(KEY_N)
	var after:Dictionary=node.observation()
	var seen:bool=yes(last.state.combat.tick==9 and last.state.remaining==1 and after.state==last.state \
		and after.input==last.input and node.journal_pin()==pin and node._binding.blocked() \
		and "не подтверждена" in after.feedback,"fault "+phase+" never ACKs or displays/advances pending spend")
	node.free()
	var staged:=snapshot(local)
	return seen and yes(staged.has("route.pending")== (phase=="flushed") and staged.has("000010.frame")== (phase=="renamed") \
		and not Journal.open(co,accepted,local,Journal.VERSION,pin).ok \
		and not Journal.open(co,accepted,local,Journal.VERSION,null).ok and snapshot(local)==staged,
		"uncertain "+phase+" stays fail-closed; no retry, repair or reset of confirmed history")

func _live()->bool:
	if not await _start() or not pick("retension_room",true):return false
	var node:Control=host._room
	if not yes(is_instance_valid(node) and node.observation().state.combat.tick==0 and node.journal_pin().seq==0 \
		and "ЛОКАЛЬНЫЙ ЖУРНАЛ" in _room_label("RetensionRoomScope"),"explicit persisted live viewport"):
		return false
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,1)
	press_pad(JOY_BUTTON_Y)
	for t:int in range(1,11):
		if t==2:axis(JOY_AXIS_LEFT_X,1)
		if t==10:
			axis(JOY_AXIS_LEFT_X,0)
			for phase:String in ["flushed","renamed"]:
				if not _case_copy(base.path_join(phase)):return false
			_press_c(false)
		var proof:=_step(false)
		if proof.state.combat.tick!=t or node.journal_pin().seq!=t:return false
	var paid:Dictionary=node.observation()
	var pin:Dictionary=node.journal_pin()
	var spend:=Journal.Gate._record(DirAccess.open(wal),"000010.frame")
	var pre:=Journal.Gate._record(DirAccess.open(wal),"000009.frame")
	var pin9:={"seq":9,"tip":pre.digest}
	if not yes(pin.seq==10 and pin.tip==spend.digest and paid.input==spend.data.frame \
		and paid.input.action_bits==Study.RETENSION and paid.study.status=="rearmed" \
		and paid.state.remaining==0 and paid.state.mine.armed_tick==18 and paid.state.mine.expires_tick==131,
		"actual keyboard C accepted only after recorded relocated mine, with original expiry and charge 0"):return false
	var old_wal:=snapshot(wal)
	if not await _close(false) or not pick("retension_room",true):return false
	node=host._room
	var reopened:Dictionary=node.observation()
	if not yes(reopened.state==paid.state and reopened.input==paid.input \
		and reopened.study==paid.study and node.journal_pin()==pin and snapshot(wal)==old_wal,
		"Back/Esc remount replays the same one-use attempt without writes or a new charge"):return false
	for t:int in range(11,36):
		if t==11:axis(JOY_AXIS_LEFT_X,-1)
		if t==19:axis(JOY_AXIS_LEFT_X,0)
		if t==22:_press_c(true)
		var now:=_step(t>=19)
		if now.state.combat.tick!=t or now.state.remaining!=0:return false
		if t==22 and not yes(now.input.action_bits==Study.RETENSION and now.study.status=="unavailable" \
			and now.study.preview.reason=="spent_or_held","actual RB after remount cannot spend a second charge"):return false
		if t==32 and not yes(_damage(now.events,6),"same real Core mine contact +6 in persisted arena"):return false
	var last:Dictionary=node.observation()
	var final_pin:Dictionary=node.journal_pin()
	var final_wal:=snapshot(wal)
	if not await _close(true) or not _case_copy(base.path_join("tamper")):return false
	host.free()
	for phase:String in ["flushed","renamed"]:
		if not await _fault(base.path_join(phase),pin9,phase):return false
	var f:=FileAccess.open(base.path_join(EVIDENCE),FileAccess.WRITE)
	if not f:return false
	f.store_var({"pin":final_pin,"camp":accepted,"camp_files":saved,"journal_files":final_wal,
		"state":last.state,"last_study":last.study,"last_events":last.events,"last_frame":last.input,
		"checks":checks,"early":paid.input},false)
	f.close()
	print("RETENSION PERSIST WRITE PASS checks=",checks," spent=0 tick=",final_pin.seq," tape_tip=",final_pin.tip)
	return true

func _cold()->bool:
	var f:=FileAccess.open(base.path_join(EVIDENCE),FileAccess.READ)
	if not f:return false
	var evidence:Dictionary=f.get_var(false)
	f.close()
	accepted=evidence.camp
	var co:=_cold_case(base)
	if co==null or snapshot(path)!=evidence.camp_files:return false
	var original:=snapshot(wal)
	var opened:=Journal.open(co,accepted,wal,Journal.VERSION,evidence.pin)
	if not yes(opened.ok and opened.journal.view()==evidence.state and opened.journal.receipt()==evidence.pin \
		and opened.last_frame==evidence.last_frame and opened.last_study==evidence.last_study \
		and opened.last_events==evidence.last_events and opened.journal.view().remaining==0 and original==evidence.journal_files,
		"new process replays exact independently pinned authoritative rows, no second charge"):
		return false
	var old:=Co.new()
	var early:=evidence.early as Dictionary
	var plain:=C.initial_state("trapper","quarry_boss",0,[])
	early=early.duplicate()
	early.tick=1
	if not yes(old.open_session(wal,Cat.copy_v1(),ID,[]).get("error")=="genesis_mismatch" and not C.step(plain,early).ok \
		and not Journal.open(co,accepted,wal,null,evidence.pin).ok \
		and not Journal.open(co,accepted,path,Journal.VERSION,evidence.pin).ok \
		and not Journal.open(co,accepted,wal,Journal.VERSION,null).ok and snapshot(wal)==original,
		"old Coordinator/Core reject private file/opcode; new version won't read ordinary path or reset a nonempty WAL"):return false
	var forged:=accepted.duplicate(true)
	forged.role="counter"
	if not yes(not Journal.open(co,forged,wal,Journal.VERSION,evidence.pin).ok \
		and not Journal.open(co,accepted,wal,Journal.VERSION,{"seq":35,"tip":"f".repeat(64)}).ok \
		and snapshot(wal)==original,"different asserted role or same length wrong head cannot open"):return false
	var tamper:=base.path_join("tamper")
	var tc:=_cold_case(tamper)
	if tc==null:return false
	var td:=tamper.path_join(Journal.ROOT_NAME)
	var d:=DirAccess.open(td)
	for t:int in range(10,36):
		if d.remove(Journal._name(t))!=OK:return false
	var cut:=snapshot(td)
	if not yes(not Journal.open(tc,accepted,td,Journal.VERSION,evidence.pin).ok \
		and snapshot(td)==cut and snapshot(wal)==original and snapshot(path)==evidence.camp_files,
		"truncating the whole paid tail cannot create an available charge under the confirmed external pin"):return false
	var gameplay:Array=[]
	for i:int in range(1,36):
		var data:Dictionary=Journal.Gate._record(DirAccess.open(wal),Journal._name(i)).data
		gameplay.append([data.frame,data.step_sha])
	print("RETENSION PERSIST COLD PASS checks=",checks," prior=",evidence.checks," spent=0 tick=",evidence.pin.seq,
		" same_tip=",opened.journal.receipt().tip," gameplay_sha=",A.digest(gameplay))
	return true

func _main()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not args[0].is_absolute_path() or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
	root.gui_disable_input=false
	root.size=Vector2i(960,640)
	base=args[0]
	path=base.path_join("camp")
	wal=base.path_join(Journal.ROOT_NAME)
	var ok:=false
	match args[1]:
		"write":
			if not DirAccess.get_files_at(base).is_empty() or not DirAccess.get_directories_at(base).is_empty():quit(2);return
			ok=await _live()
		"cold":ok=_cold()
		_:quit(2);return
	quit(0 if ok and failed==0 else 1)
