extends "./public_gear_repair.gd"
## Runs unmodified Host and ordinary journal, then branches only a pure replay.
const Source:=preload("res://training/expedition_v1_steady_playable/ordinary_source.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const Gate:=preload("res://training/expedition_v1_live_journal/admission.gd")
var scratch:=""
var search:Array=[]
var risk_search:Array=[]

func _offer(seed:int)->Dictionary:
	var folder:=scratch.path_join("material_%d"%seed)
	if DirAccess.make_dir_absolute(folder)!=OK:return {}
	var co:Variant=open_case(folder)
	if co==null or not co.view().owned.is_empty():return {}
	var launched:=launch(co,"repair_acquire_%d"%seed,seed)
	if not launched.ok or not enter(co,launched.choices[0].id).ok or not fight(co,false).get("ok",false):return {}
	var v:=enter(co,"beacon")
	if not v.ok:return {}
	var row:={"seed":seed,"offers":[]}
	var material:Dictionary={}
	for i:Dictionary in v.offers:
		var steady:=Source._roll(i.explicit_rolls)
		row.offers.append({"base":i.base_id,"steady":steady,"instance":i.instance_id})
		if material.is_empty() and i.base_id=="echo_seal" and steady==1:material=i
	search.append(row)
	if material.is_empty():return {"miss":true}
	var secured:Dictionary=co.dispatch({"kind":"secure","run_id":v.run_id,"node":"beacon","choice":material.instance_id})
	var home:=enter(co,"lift")
	if not secured.ok or not home.ok or home.outcome!="evacuated" or home.owned.get(material.instance_id)!=material:
		return {}
	return {"co":co,"folder":folder,"item":material,"seed":seed}

func _real_wear(q:Dictionary)->Dictionary:
	var co:Co=q.co
	var item:Dictionary=q.item
	var selection:={"relic_1":item.instance_id}
	for seed:int in range(207101,207133):
		var v:=A.M.preview(raw,co._state.profile,{"seed":seed,"selection":selection,"insured":""})
		if not v.ok:return {}
		risk_search.append({"seed":seed,"forecast":v.risk})
		if v.risk.get("affix_id")!="steady" or v.risk.get("from")!=1 or v.risk.get("to")!=0:continue
		var active:=launch(co,"repair_matched_death",seed,selection)
		if not active.ok or active.receipts[0].outcome.risk!=v.risk or not enter(co,active.choices[0].id).ok:return {}
		var dead:=fight(co,true)
		if not dead.ok or dead.outcome!="dead" or dead.wear!={item.instance_id:v.risk} or dead.repair.charges!=1 \
			or dead.owned.get(item.instance_id)!=item or co._route_seq!=11:return {}
		return {"dir":q.folder,"tip":co._tip_file_sha,"item":item,"first_seed":q.seed,"risk_seed":seed,
			"wear":v.risk,"files":files(q.folder),"receipt":dead.receipts.back()}
	return {}

func _tap(button:JoyButton)->void:
	for pressed:bool in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.pressed=pressed
		e.button_index=button
		root.push_input(e,true)

func _contains(events:Array,kind:String,skill:String,amount:=-1)->bool:
	return events.any(func(e:Dictionary)->bool:
		return e.kind==kind and e.skill_id==skill and (amount==-1 or e.amount==amount))

func _wal_inputs(file:String,expected_frames:int)->PackedByteArray:
	var bytes:=FileAccess.get_file_as_bytes(file)
	if bytes.size()!=Co.Progress.ROW*expected_frames:return PackedByteArray()
	var payload:=PackedByteArray()
	for i:int in range(expected_frames):
		var offset:=i*Co.Progress.ROW
		payload.append_array(bytes.slice(offset,offset+Co.Progress.FIELDS))
	return payload

func _actual_combat(home:Host,ticket:Dictionary,dir:String,early:bool)->Dictionary:
	if not action(home.desk,"fight"):return {}
	var duel:Control=home.active_duel
	if not yes(is_instance_valid(duel),"ordinary mounted Host accepted its genuine fresh fixture"):return {}
	duel.set_physics_process(false)
	var frames:Array=[]
	var contact:Array=[]
	var terminal:Dictionary={}
	for _i:int in range(420):
		if not is_instance_valid(home.active_duel):break
		var before:Dictionary=duel.snapshot
		var t:int=before.tick+1
		var z:=C.hazard(before)
		if (t==37 and early) or t==52 or (t>53 and not z.is_empty() and z.from_tick==t):
			_tap(JOY_BUTTON_X)
		elif t==53 or (t>53 and t<before.riposte_until):
			_tap(JOY_BUTTON_A)
		if duel.advance_seconds(duel.DT)!=1:return {}
		frames.append(duel.last_frame.duplicate())
		terminal=duel.snapshot.duplicate(true)
		if t<=53:contact.append({"state":terminal,"events":duel.last_events.duplicate(true)})
	var co:Co=home.session
	var state:=co.view()
	var ordinary:=Co.Progress.read(Co.Store._root(dir),ticket)
	var wrote:=Gate._record(DirAccess.open(dir),Gate._name(co._route_seq,"event"))
	if not yes(not is_instance_valid(home.active_duel) and home.last_submission.get("ok",false) and state.last_battle=="victory" \
		and terminal.outcome=="victory" and ordinary.ok and R.Typed._typed_equal(ordinary.frames,frames) \
		and R.Typed._typed_equal(ordinary.state,terminal) and wrote.data.command.kind=="battle" \
		and R.Typed._typed_equal(wrote.data.command.frames,frames),
		"unmodified real Host win: exact current viewport input WAL and committed ordinary outcome"):
		return {}
	var wal_file:=dir.path_join(Co.Progress.FOLDER).path_join(Co.Progress._name(ticket))
	var inputs:=_wal_inputs(wal_file,frames.size())
	if inputs.is_empty():return {}
	return {"frames":frames,"contact":contact,"terminal":terminal,"command":wrote.data.command,
		"wal_sha":FileAccess.get_sha256(wal_file),"payload_sha":Co.Progress._sha(inputs).hex_encode()}

func _shadow(binding:Variant,frames:Array)->Array:
	var rows:Array=[]
	for i:int in range(53):
		var out:Dictionary=binding.step(frames[i])
		if not out.ok:return []
		rows.append({"state":out.state,"events":out.events})
	return rows

func _damaged_death_wal(source_dir:String,pin:Dictionary)->bool:
	var parent:=scratch.path_join("negative_past_wal")
	if DirAccess.make_dir_absolute(parent)!=OK:return false
	var copy:=parent.path_join("early_repaired")
	if not copy_case(source_dir,copy) or not Source.open(copy,parent,pin).ok:return false
	# Event 10 is the actual death battle's prior opening, not its
	# completion nor the fresh next-fight checkpoint.
	var old:=Gate._record(DirAccess.open(copy),Gate._name(10,"event"))
	if old.get("data",{}).get("command",{}).get("kind")!="battle_open":return false
	var path:=copy.path_join(Co.Progress.FOLDER).path_join(Co.Progress._name(old.data.command))
	var out:=FileAccess.open(path,FileAccess.READ_WRITE)
	if not out or out.get_length()<30:return false
	out.seek(out.get_length()-1)
	var byte:=out.get_8()
	out.seek(out.get_length()-1)
	out.store_8(byte^1)
	out.close()
	var after:=files(copy)
	return Source.open(copy,parent,pin).get("error")=="repair_probe_old_wal" and files(copy)==after

# An engineering-only precombat observer. Default has no effect; the
# versioned trial uses it to retain a private read-only source copy.
func capture_verified_opening(_dir:String,_pin:Dictionary)->bool:
	return true

func _scope(name:String,original:Dictionary)->Dictionary:
	var dir:=scratch.path_join(name)
	if not copy_case(original.dir,dir):return {}
	var home:=Host.new()
	home.data_dir_override=dir
	root.add_child(home)
	await process_frame
	var co:Co=home.session
	var desk:Control=home.desk
	var current:=co.view()
	var id:String=original.item.instance_id
	var paid:=name.ends_with("_repaired")
	var before:=files(dir)
	if not yes(co._tip_file_sha==original.tip and before==original.files \
		and current.outcome=="dead" and current.wear.get(id)==original.wear,
		"cold original Host reads byte-identical actual wear history"):
		return {}
	var cost:Dictionary={}
	if paid:
		var cmd:=request(current,id)
		var prev:=Co.Store.load(dir.path_join("ledger"))
		if not action(desk,"camp") or not action(desk,"gear") or not action(desk,"repair_"+id):return {}
		if not yes(desk._confirm.cmd==cmd and "1 заряд" in desk._confirm.text and "0 → 1" in desk._confirm.text,
			"ordinary repair shows exact cost and affected timing roll, no synthetic repair"):return {}
		if not action(desk,"cancel") or not yes(files(dir)==before,"ordinary cancel keeps all prior bytes"):return {}
		if not action(desk,"repair_"+id) or not action(desk,"accept") or not actual_meta(dir,prev,cmd):return {}
		if not expect_error(co,dir,cmd,"repair_already_applied"):return {}
		cost=Co.Store.load(dir.path_join("ledger")).receipt
	current=co.view()
	if not yes(current.repair.charges==(0 if paid else 1) and current.owned.get(id)==original.item \
		and current.wear==({} if paid else {id:original.wear}) and old_same(before,files(dir)),
		"single commit wins no item identity/outcome changes; old history byte-identical"):
		return {}
	var next:=launch(co,Source.NEXT_ID,Source.NEXT_SEED,{"relic_1":id})
	if not next.ok:return {}
	desk.refresh()
	var room:Dictionary=next.choices[0]
	if not action(desk,"room_"+room.id):return {}
	var ticket:=co.challenge_ticket()
	var opened:=co.resume_battle(ticket)
	if not opened.ok or not opened.frames.is_empty():return {}
	var pin:={"format":Source.FORMAT,"seq":co._route_seq,"tip":co._tip_file_sha,"paid":paid,
		"genesis":FileAccess.get_sha256(dir.path_join("genesis"))}
	var empty_checkpoint:=files(dir)
	var issue:=Source.open(dir,scratch,pin)
	var bad:=pin.duplicate()
	bad.tip="f".repeat(64)
	if not yes(issue.ok and issue.record.ticket==ticket and R.Typed._typed_equal(issue.initial,opened.state) \
		and issue.record.effective==(1 if paid else 0) and issue.record.repair_receipt==cost \
		and not issue.record.can_settle and not Source.open(dir,scratch,bad).ok and files(dir)==empty_checkpoint,
		"exact ASCII pinned scope, actual genuine final committed kit and no shadow writer"):
		return {}
	if paid and name=="early_repaired" and not yes(_damaged_death_wal(dir,pin) and files(dir)==empty_checkpoint,
		"tampered actual death WAL fails closed even with same current tip and restored item"):
		return {}
	var untrusted_frame:={"tick":1,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0,"steady":3}
	if not yes(not issue.binding.step(untrusted_frame).ok and R.Typed._typed_equal(issue.binding.view(),opened.state),
		"untrusted numeric input cannot set Guard timing or advance state"):return {}
	if not capture_verified_opening(dir,pin) or files(dir)!=empty_checkpoint:return {}
	var actual:=_actual_combat(home,ticket,dir,name.begins_with("early"))
	if actual.is_empty():return {}
	var committed:=files(dir)
	var sample:=_shadow(issue.binding,actual.frames)
	if not yes(sample.size()==53 and not Source.open(dir,scratch,pin).ok and old_same(before,committed) \
		and files(dir)==committed,"accepted original frames replayed without changing source; old opening refuses once used"):
		return {}
	var result:={"paid":paid,"receipt":cost,"at_open":issue.record,"ordinary":actual,"experimental":sample}
	home.free()
	return result

func _comparison(worn:Dictionary,repaired:Dictionary,early:bool)->bool:
	if worn.is_empty() or repaired.is_empty():return false
	# Authority commits loadout in the challenge, which seeds the rolling
	# WAL hash. Preserve those distinct envelope identities. Compare the
	# exact accepted inputs, raw payload bytes and combat outputs instead.
	var pre_ticket:Dictionary=worn.at_open.ticket.duplicate()
	var post_ticket:Dictionary=repaired.at_open.ticket.duplicate()
	pre_ticket.erase("challenge")
	post_ticket.erase("challenge")
	if not yes(R.Typed._typed_equal(worn.ordinary.frames,repaired.ordinary.frames) \
		and R.Typed._typed_equal(worn.ordinary.contact,repaired.ordinary.contact) \
		and R.Typed._typed_equal(worn.ordinary.terminal,repaired.ordinary.terminal) \
		and worn.ordinary.payload_sha==repaired.ordinary.payload_sha and worn.ordinary.wal_sha!=repaired.ordinary.wal_sha \
		and worn.at_open.item==repaired.at_open.item and worn.at_open.initial_sha==repaired.at_open.initial_sha \
		and worn.at_open.wear_receipt==repaired.at_open.wear_receipt and R.Typed._typed_equal(pre_ticket,post_ticket) \
		and worn.at_open.ticket.challenge!=repaired.at_open.ticket.challenge \
		and worn.at_open.effective==0 and repaired.at_open.effective==1 \
		and R.Typed._typed_equal(worn.ordinary.contact,worn.experimental),
		"same real Host combat inputs, raw payload and outcomes, with distinct lawful loadout-bound WAL identities"):
		return false
	var wd:Dictionary=worn.experimental[51]
	var rp:Dictionary=repaired.experimental[51]
	var r53:Dictionary=repaired.experimental[52]
	if early:
		return yes(worn.experimental[36].state.guard_ready==53 and repaired.experimental[36].state.guard_ready==52 \
			and wd.state.hp==6 and rp.state.hp==12 and C.hazard(wd.state)==C.hazard(rp.state) \
			and _contains(rp.events,"parry","guard") and _contains(r53.events,"damage","riposte",6) \
			and _contains(worn.experimental[52].events,"damage","light",1),
			"repair experiment changes real Guard availability, blocks same actual hit and keeps real riposte")
	return yes(wd.state.hp==12 and rp.state.hp==12 and _contains(wd.events,"parry","guard") \
		and _contains(rp.events,"parry","guard") and _contains(worn.experimental[52].events,"damage","riposte",6) \
		and _contains(r53.events,"damage","riposte",6) and worn.experimental[52].state.enemy_hp==r53.state.enemy_hp,
		"free timely ordinary Guard yields exactly same contact, health and damage without paying")

func _receipt(data:Dictionary,path:String)->bool:
	var f:=FileAccess.open(scratch.path_join(path),FileAccess.WRITE)
	if not f:return false
	f.store_string(JSON.stringify(data,"",true,true))
	f.close()
	return true

func _exercise()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not argv[0].is_absolute_path() or not DirAccess.dir_exists_absolute(argv[0]) \
		or not DirAccess.get_files_at(argv[0]).is_empty() or not DirAccess.get_directories_at(argv[0]).is_empty():
		quit(2);return
	root.gui_disable_input=false
	root.size=Vector2i(960,640)
	scratch=argv[0]
	var q:Dictionary={}
	for i:int in range(207001,207065):
		var trial:=_offer(i)
		if trial.is_empty():quit(1);return
		if not trial.get("miss",false):
			q=trial
			break
	if not yes(not q.is_empty(),"first genuine qualifying roll found in predefined naked offers"):
		_receipt({"search":search,"risk":risk_search},"materials.json");quit(1);return
	var original:=_real_wear(q)
	if not yes(not original.is_empty(),"ordinary accepted death produces genuine same-relic timing wear"):
		_receipt({"search":search,"risk":risk_search},"materials.json");quit(1);return
	q.clear() # No writable source session participates in the matched branch tests.
	var all:={}
	for name:String in ["early_worn","early_repaired","timely_worn","timely_repaired"]:
		var x:=await _scope(name,original)
		if x.is_empty():quit(1);return
		all[name]=x
	if not _comparison(all.early_worn,all.early_repaired,true) or not _comparison(all.timely_worn,all.timely_repaired,false) \
		or not yes(files(original.dir)==original.files,"one shared authentic pre-repair source was never edited after sealing"):
		quit(1);return
	var evidence:={"search":search,"risk":risk_search,"first_seed":original.first_seed,"risk_seed":original.risk_seed,
		"wear":original.wear,"source_tip":original.tip,"checks":checked,"failures":failed,
		"ordinary_numeric_effect":false,"shadow_settles":false,"cases":all}
	if not _receipt(evidence,"repair-combat-proof.json"):quit(1);return
	print("REPAIR NEXT COMBAT PASS checks=",checked," failures=",failed,
		" material_attempts=",search.size()," risk_attempts=",risk_search.size())
	quit(int(failed!=0))
