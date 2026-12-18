extends "./study_repair_next_actual_combat.gd"
## Real ordinary history producer, then separate ephemeral versioned UI/state.
const Private:=preload("res://training/expedition_v1_steady_playable/authority.gd")
const QuietScene:=preload("res://training/expedition_v1_steady_playable/host.tscn")
var frozen:=""
var sources:Dictionary={}

func capture_verified_opening(dir:String,pin:Dictionary)->bool:
	var label_:String=dir.get_file()
	var destination:=frozen.path_join(label_)
	if not copy_case(dir,destination) or files(dir)!=files(destination):return false
	sources[label_]={"path":destination,"pin":pin.duplicate(),"files":files(destination)}
	return true

func _key(k:Key)->void:
	for down:bool in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down
		e.keycode=k
		e.physical_keycode=k
		root.push_input(e,true)

func _fighting_key(pad:bool,guard:bool)->void:
	if pad:_tap(JOY_BUTTON_X if guard else JOY_BUTTON_A)
	else:_key(KEY_Q if guard else KEY_F)

func _forged(d:Dictionary)->Dictionary:
	var copy:=d.duplicate(true)
	copy.tip="f".repeat(64)
	return copy

func _legacy_boundary(scope:Dictionary,private_ticket:Dictionary)->bool:
	# Use another clone; default Coordinator never opens the immutable proof
	# folder through this independent test. Deny a versioned battle ticket.
	var target:=scratch.path_join("ordinary_control_copy")
	if not copy_case(scope.path,target):return false
	var direct:Variant=open_case(target)
	if direct==null:return false
	var old:Dictionary=direct.challenge_ticket()
	var previous:=files(target)
	var forbidden:Dictionary=direct.resume_battle(private_ticket)
	var good:Dictionary=direct.resume_battle(old)
	return yes(not forbidden.ok and forbidden.error=="wrong_challenge" and good.ok and good.frames.is_empty() \
		and files(target)==previous and good.state.guard_ready==1 \
		and old.get("challenge")!=private_ticket.challenge,
		"normal read-only history doesn't acquire this private versioned ticket")

func _authentic_gallery_control(original:Dictionary)->Dictionary:
	# Same admitted basename and exact ordinary launch as the positive.
	# Nothing is spliced or edited: the normal desk chooses Gallery and
	# Coordinator writes its own fresh tip, challenge and original sidecar.
	var parent:=scratch.path_join("ordinary_alternate")
	if DirAccess.make_dir_absolute(parent)!=OK:return {}
	var dir:=parent.path_join("early_worn")
	if not copy_case(original.dir,dir):return {}
	var home:=Host.new()
	home.data_dir_override=dir
	root.add_child(home)
	await process_frame
	var co:Co=home.session
	var gantry:Dictionary=sources.early_worn
	var other:=Source.open(gantry.path,frozen,gantry.pin)
	if not other.ok:return {}
	var original_launch:=Gate._record(DirAccess.open(gantry.path),Gate._name(12,"tip"))
	var launched:=launch(co,Source.NEXT_ID,Source.NEXT_SEED,{"relic_1":original.item.instance_id})
	if not launched.ok:return {}
	var offered:Array=launched.choices.map(func(room:Dictionary)->String:return room.id)
	offered.sort()
	if not yes(R.Typed._typed_equal(offered,["gallery","gantry"]) and co._route_seq==12 \
		and co._tip_file_sha==original_launch.get("file_sha") and old_same(original.files,files(dir)),
		"ordinary same-seed launch offers both nodes and matches Gantry opening through launch"):return {}
	home.desk.refresh()
	if not action(home.desk,"room_gallery"):return {}
	var ticket:=co.challenge_ticket()
	var opened:=co.resume_battle(ticket)
	var pin:={"format":Source.FORMAT,"seq":co._route_seq,"tip":co._tip_file_sha,"paid":false,
		"genesis":FileAccess.get_sha256(dir.path_join("genesis"))}
	var before:=files(dir)
	var ledger:=Co.Store.load(dir.path_join("ledger"))
	var event:=Gate._record(DirAccess.open(dir),Gate._name(pin.seq-1,"event"))
	home.free()
	var cold:Variant=open_case(dir)
	if cold==null:return {}
	var resumed:Dictionary=cold.resume_battle(ticket)
	var counterpart:Dictionary=other.record.ticket.duplicate()
	counterpart.node=ticket.node
	counterpart.challenge=ticket.challenge
	if not yes(opened.ok and resumed.ok and R.Typed._typed_equal(opened,resumed) \
		and opened.frames.is_empty() and opened.state.tick==0 and ticket.node=="gallery" \
		and R.Typed._typed_equal(cold._state.path,["gallery"]) and event.data.command.to=="gallery" \
		and other.record.ticket.node=="gantry" and R.Typed._typed_equal(counterpart,ticket) \
		and pin.seq==gantry.pin.seq and pin.genesis==gantry.pin.genesis and pin.tip!=gantry.pin.tip \
		and pin.tip==cold._tip_file_sha and ticket.challenge!=other.record.ticket.challenge \
		and ledger.ok and R.Typed._typed_equal(ledger.head,other.record.heads) \
		and R.Typed._typed_equal(opened.state,other.initial) and files(dir)==before,
		"authentic Gallery tip and unplayed WAL cold-resume as ordinary, same kit/fixture but different committed node and challenge"):
		return {}
	var negative:=Source.open(dir,parent,pin)
	var issued:=Private.issue(dir,parent,pin,Private.VERSION)
	var room:=QuietScene.instantiate()
	var configured:bool=room.configure_private(dir,parent,pin,Private.VERSION)
	room.free()
	if not yes(negative.get("error")=="repair_probe_route" and issued.get("error")=="repair_probe_route" \
		and not configured and files(dir)==before and files(gantry.path)==gantry.files,
		"valid newly pinned Gallery rejected at source, versioned issue and Host without writes (source %s, issued %s, configured %s)" \
		% [negative.get("error","accepted"),issued.get("error","accepted"),str(configured)]):return {}
	return {"seed":Source.NEXT_SEED,"offered":offered,"launch_tip":original_launch.file_sha,
		"gantry":{"node":"gantry","pin":gantry.pin,"challenge":other.record.ticket.challenge},
		"gallery":{"node":ticket.node,"path":cold._state.path,"pin":pin,"challenge":ticket.challenge,
			"cold_wal_frames":resumed.frames.size(),"ledger_heads":ledger.head,"source_rejection":negative.error,
			"private_rejection":issued.error,"configured":configured,"unchanged":files(dir)==before}}

func _play(name:String,pad:bool)->Dictionary:
	var path:Dictionary=sources[name]
	var room:=QuietScene.instantiate()
	var repaired:=name.ends_with("_repaired")
	var early:=name.begins_with("early")
	if not yes(not room.configure_private(path.path,frozen,path.pin,null) \
		and not room.configure_private(path.path,frozen,path.pin,int(1)) \
		and not room.configure_private(path.path,frozen,_forged(path.pin),Private.VERSION) \
		and room.configure_private(path.path,frozen,path.pin,Private.VERSION),
		"explicit authorized version required, no fallback on missing/unknown version or wrong source pin"):return {}
	var notified:Array=[]
	room.accepted.connect(func(result:Dictionary):notified.append(result))
	root.add_child(room)
	await process_frame
	if not yes(room._begin.is_visible_in_tree() and room._begin.has_focus(),"private Start shown after real immutable ordinary opening"):
		return {}
	_key(KEY_ENTER)
	var duel:Control=room.active_duel
	if not yes(is_instance_valid(duel) and duel.snapshot.tick==0 and duel.snapshot.active_signature=="counterpulse",
		"actual ordinary Duel HUD plus separate one-encounter authority, no Ward input"):return {}
	duel.set_physics_process(false)
	await process_frame
	var match_:Private.Fight=room._source
	var t:=match_.ticket()
	if name=="early_repaired" and not _legacy_boundary(path,t):return {}
	var injected:={"tick":1,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0,"steady":3}
	if not yes(not match_.record(injected,t).ok and match_.view().tick==0,"no numerical UI/frame injection"):return {}
	var capture:Dictionary={}
	for i:int in range(1,430):
		if not room.last_receipt.is_empty():break
		var b:Dictionary=duel.snapshot
		var tick:int=b.tick+1
		var z:=C.hazard(b)
		if (tick==37 and early) or tick==52 or (tick>53 and not z.is_empty() and z.from_tick==tick):
			_fighting_key(pad,true)
		elif tick==53 or (tick>53 and tick<b.riposte_until):
			_fighting_key(pad,false)
		if duel.advance_seconds(duel.DT)!=1:return {}
		if tick==1:
			var short:=match_.finish({"kind":"battle","run_id":t.run_id,"node":t.node,"challenge":t.challenge,
				"frames":[duel.last_frame.duplicate()]})
			if not yes(short.get("error")=="steady_finish_nonterminal" and match_.view().tick==1 and room.transcript().is_empty(),
				"real one-row record cannot claim an unfinished result"):return {}
		if tick in [37,51,52,53]:
			capture[str(tick)]={"state":duel.snapshot.duplicate(true),"events":duel.last_events.duplicate(true),
				"hud_guard":duel.hud.cards[2].ready.text,"mode":duel.hud.pad_mode,"frame":duel.last_frame.duplicate()}
	var receipt:Dictionary=room.last_receipt.duplicate(true)
	var transcript:Dictionary=room.transcript()
	if not yes(receipt.get("ok",false) and receipt.outcome=="victory" and receipt.rewards.is_empty() \
		and not receipt.ordinary_settlement and notified==[receipt] and "Результат принят" in room._end.text \
		and transcript.version==Private.VERSION and transcript.frames.size()==receipt.tick \
		and R.Typed._typed_equal(match_.view(),duel.snapshot) and A.digest(duel.snapshot)==receipt.state_sha \
		and match_.finish(room.last_payload).get("error")=="steady_already_accepted" and notified.size()==1,
		"actual terminal submission accepts once using same versioned replay; no rewards or normal settlement"):return {}
	var a:=Private.audit(path.path,frozen,path.pin,transcript)
	var changed:=transcript.duplicate(true)
	changed.context.record.effective=1-int(changed.context.record.effective)
	var legacy:=transcript.duplicate(true)
	legacy.erase("version")
	var edited:=transcript.duplicate(true)
	edited.frames[51].action_bits=C.LIGHT
	if not yes(R.Typed._typed_equal(a,receipt) and not Private.audit(path.path,frozen,path.pin,changed).ok \
		and not Private.audit(path.path,frozen,path.pin,legacy).ok and not Private.audit(path.path,frozen,path.pin,edited).ok \
		and files(path.path)==path.files,
		"fresh immutable-source reexecution matches, while flipped stat / missing version / edited frame refuses without writes"):
		return {}
	var out:={"capture":capture,"transcript":transcript,"receipt":receipt}
	room.free()
	return out

func _play_comparison(worn:Dictionary,repaired:Dictionary,early:bool)->bool:
	if worn.is_empty() or repaired.is_empty():return false
	var a:Dictionary=worn.capture
	var b:Dictionary=repaired.capture
	var f:Array=worn.transcript.frames
	var g:Array=repaired.transcript.frames
	var overlap:=mini(f.size(),g.size())
	if not yes(overlap>=53 and R.Typed._typed_equal(f.slice(0,overlap),g.slice(0,overlap)) \
		and worn.transcript.ticket.run_id==repaired.transcript.ticket.run_id \
		and worn.transcript.ticket.challenge!=repaired.transcript.ticket.challenge \
		and worn.transcript.context.record.item==repaired.transcript.context.record.item \
		and worn.transcript.context.record.effective==0 and repaired.transcript.context.record.effective==1,
		"same live actor and raw tape through earliest terminal, distinct versioned loadout identities"):return false
	if early:
		return yes(a["37"].state.guard_ready==53 and b["37"].state.guard_ready==52 \
			and "◷" in a["51"].hud_guard and "Готово" in b["51"].hud_guard \
			and a["52"].state.hp==6 and b["52"].state.hp==12 and C.hazard(a["52"].state)==C.hazard(b["52"].state) \
			and _contains(a["53"].events,"damage","light",1) and _contains(b["53"].events,"damage","riposte",6) \
			and a["52"].mode and b["52"].mode and worn.receipt.tick==215 and repaired.receipt.tick==134,
			"same live ordinary HUD reads true readiness, actual parry and earlier accepted repaired victory after premature Guard")
	return yes("Готово" in a["51"].hud_guard and "Готово" in b["51"].hud_guard \
		and a["52"].state.hp==12 and b["52"].state.hp==12 and _contains(a["53"].events,"damage","riposte",6) \
		and _contains(b["53"].events,"damage","riposte",6) and not a["52"].mode and not b["52"].mode \
		and worn.receipt.tick==134 and repaired.receipt.tick==134,
		"timely keyboard Guard is just as effective with no repair")

func _exercise()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not argv[0].is_absolute_path() or not DirAccess.dir_exists_absolute(argv[0]) \
		or not DirAccess.get_files_at(argv[0]).is_empty() or not DirAccess.get_directories_at(argv[0]).is_empty():
		quit(2);return
	root.gui_disable_input=false
	root.size=Vector2i(960,640)
	scratch=argv[0]
	frozen=scratch.path_join("immutable_openings")
	if DirAccess.make_dir_absolute(frozen)!=OK:quit(2);return
	var q:Dictionary={}
	for seed:int in range(207001,207065):
		var got:=_offer(seed)
		if got.is_empty():quit(1);return
		if not got.get("miss",false):
			q=got
			break
	if not yes(not q.is_empty(),"natural offered material with predeclared seed block"):quit(1);return
	var original:=_real_wear(q)
	q.clear()
	if not yes(not original.is_empty(),"ordinary accepted death baseline"):quit(1);return
	var old:={}
	var live:={}
	for label_:String in ["early_worn","early_repaired","timely_worn","timely_repaired"]:
		var here:=await _scope(label_,original)
		if here.is_empty():quit(1);return
		old[label_]=here
	if not _comparison(old.early_worn,old.early_repaired,true) or not _comparison(old.timely_worn,old.timely_repaired,false):
		quit(1);return
	var alternate:=await _authentic_gallery_control(original)
	if alternate.is_empty():quit(1);return
	for label_:String in sources:
		var frame:=await _play(label_,label_.begins_with("early"))
		if frame.is_empty():quit(1);return
		live[label_]=frame
	if not _play_comparison(live.early_worn,live.early_repaired,true) \
		or not _play_comparison(live.timely_worn,live.timely_repaired,false) or files(original.dir)!=original.files:
		quit(1);return
	var result:={"version":Private.VERSION,"baseline":{"source_tip":original.tip,"wear":original.wear,
		"first_seed":original.first_seed,"risk_seed":original.risk_seed},"accepted":live,"scope_control":alternate,
		"checks":checked,"failures":failed}
	if not _receipt(result,"steady-versioned-proof.json"):quit(1);return
	print("STEADY VERSIONED PASS checks=",checked," failures=",failed,
		" early_worn=",live.early_worn.receipt.tick," early_repair=",live.early_repaired.receipt.tick," timely=134/134")
	quit(int(failed!=0))
