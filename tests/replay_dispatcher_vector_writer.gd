extends SceneTree
## Runs in a separate process against either pinned old or current sources.
## Never imports the dispatcher.
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const OLD:="combat_v1"
const LAB:="training-action-registry-v2"
var rows: Array=[]
var bad:=false

func _sha(data:PackedByteArray)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish().hex_encode()

func _legacy_frames(ctx:Dictionary)->Array:
	var s:=C.initial_state(ctx.origin,ctx.encounter,ctx.threat,ctx.rule_ids)
	var frames:=[]
	while s.outcome=="running" and s.tick<220:
		var t:int=s.tick+1
		var action:=0
		var my:=0
		if ctx.origin=="counter" and ctx.encounter!="fixture":
			if s.phase=="warning" and t==C.hazard(s).from_tick: action=C.GUARD
			elif t<s.riposte_until and s.phase!="active": action=C.LIGHT
		elif ctx.origin=="trapper" and ctx.encounter!="fixture":
			if t==1: action=C.PLACE
			if not ctx.rule_ids.is_empty() and t in [2,3,4,5,6]: my=1
		var dx:int=s.enemy_x-s.x
		var dy:int=s.enemy_y-s.y
		var dominant:=maxi(absi(dx),absi(dy))
		var ax:=signi(dx) if absi(dx)*10000>dominant*4142 else 0
		var ay:=signi(dy) if absi(dy)*10000>dominant*4142 else 0
		var f:={"tick":t,"actor_id":1,"move_x":0,"move_y":my,
			"aim_x":ax if ax!=0 or ay!=0 else 1,"aim_y":ay,"action_bits":action}
		var result:=C.step(s,f)
		if not result.ok:
			bad=true
			break
		frames.append(f)
		s=result.state
	return frames

func _lab_context(origin:String,kind:int)->Dictionary:
	var trusted:={"profile_id":"vector_writer","origin":origin,"ticket_scope":("%s_%d"%[origin,kind]).sha256_text(),
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":R.rules_sha()}
	var skills:=["guard","shove","stone_debt","break_stride"] if origin=="counter" else ["mine","return_thread","false_trail","draw_snare"]
	var stamp:=V.make_stamp(trusted,skills)
	return {"trusted_context":trusted,"stamp":stamp,"expected_sha":stamp.sha}

func _lab_frames(ctx:Dictionary,mode:int)->Array:
	var lock:=R.bind(ctx.stamp,ctx.trusted_context,ctx.expected_sha)
	if lock==null:
		bad=true
		return []
	var s:=R.initial(lock.origin_id(),lock)
	var frames:=[]
	while s.duel.outcome=="running" and s.duel.tick<(170 if mode==0 else 52):
		var t:int=s.duel.tick+1
		var mx:=0
		var my:=0
		var slot:=0
		var edge:=0
		if mode==1 and t in [31,32,33]:
			slot=4
			edge=t-30 # press, hold and release split across playback transport chunks.
		if mode==2 and t in [4,5,6]:
			slot=V.SHARED_DASH
			edge=t-3
			my=-1
		if mode==2 and t in [15,16,17]:
			slot=V.SHARED_LIGHT
			edge=t-14
			mx=1
		var f:={"version":V.VERSION,"tick":t,"actor_id":1,"move_x":mx,"move_y":my,
			"aim_x":1,"aim_y":0,"action_slot":slot,"edge":edge}
		var wire:=V.encode(f,lock,t,s.pressed)
		var r:=R.advance(s,lock,wire)
		if not r.ok:
			bad=true
			break
		frames.append(wire)
		s=r.state
	return frames

func _chunks(frames:Array)->Array:
	var start:=0
	var chunks:=[]
	for cut in [1,7,16,31,32,63,90]:
		if cut>=frames.size():
			break
		chunks.append({"start":start,"frames":frames.slice(start,cut)})
		start=cut
	if start<frames.size():
		chunks.append({"start":start,"frames":frames.slice(start)})
	return chunks

func _failure(reason:String)->Dictionary:
	return {"ok":false,"state":{},"trace":[],"error":reason}

func _record(id:String,protocol:String,ctx:Dictionary,frames:Array)->void:
	var native: Dictionary
	if protocol==OLD:
		native=C.replay(ctx.origin,frames,ctx.encounter,ctx.threat,ctx.rule_ids)
	elif protocol==LAB:
		var lock:=R.bind(ctx.stamp,ctx.trusted_context,ctx.expected_sha)
		native=_failure("protocol_lock") if lock==null else R.replay(lock.origin_id(),lock,frames)
	else:
		native=_failure("unsupported_protocol")
	var duel: Dictionary=native.state.get("duel",native.state)
	rows.append({"id":id,"protocol":protocol,"context":ctx,"chunks":_chunks(frames),
		"frame_count":frames.size(),"input_sha":_sha(var_to_bytes(frames)),"output_sha":_sha(var_to_bytes(native)),
		"accepted":native.trace.size(),"terminal":duel.get("outcome",""),"ok":native.ok,"error":native.error})

func _swap_chunks(frames:Array)->Array:
	return frames.slice(0,7)+frames.slice(16,31)+frames.slice(7,16)+frames.slice(31)

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or args[1].length()!=40:
		quit(2)
		return
	var legacy: Array=[]
	for origin in ["counter","trapper"]:
		for item: Array in [["fixture",0,false],["quarry_elite",0,false],["quarry_boss",0,false],
				["quarry_boss",1,false],["quarry_boss",0,true],["quarry_boss",1,true]]:
			var profile: Array=[]
			if item[2]: profile=[ "counterpulse" if origin=="counter" else "trap_fan" ]
			var ctx:={"origin":origin,"encounter":item[0],"threat":item[1],"rule_ids":profile}
			var f:=_legacy_frames(ctx)
			_record("v1_%s_%s_%d_%s"%[origin,item[0],item[1],str(item[2])],OLD,ctx,f)
			if origin=="counter" and item[0]=="fixture": legacy=[ctx,f]
	var practice: Array=[]
	for origin in ["counter","trapper"]:
		for mode in 3:
			var ctx:=_lab_context(origin,mode)
			var f:=_lab_frames(ctx,mode)
			_record("v2_%s_%d"%[origin,mode],LAB,ctx,f)
			if origin=="counter" and mode==1: practice=[ctx,f]
	var v1:Dictionary=legacy[0]
	var l:Array=legacy[1]
	var v2:Dictionary=practice[0]
	var u:Array=practice[1]
	var edits:=l.duplicate(true)
	edits.remove_at(7)
	_record("v1_missing_after_cut",OLD,v1,edits)
	edits=l.duplicate(true)
	edits[7]=u[7]
	_record("v1_v2_splice_after_cut",OLD,v1,edits)
	edits=l.duplicate(true)
	edits[0].erase("aim_y")
	_record("v1_bad_shape_first",OLD,v1,edits)
	edits=l.duplicate(true)
	var tail:Dictionary=l.back().duplicate()
	tail.tick+=1
	edits.append(tail)
	_record("v1_finished_with_tail",OLD,v1,edits)
	_record("v1_suffix_as_new",OLD,v1,l.slice(7))
	_record("v1_swapped_middle_chunks",OLD,v1,_swap_chunks(l))

	edits=u.duplicate(true)
	var raw:PackedByteArray=u[7].duplicate()
	raw[0]=1
	edits[7]=raw
	_record("v2_inner_version_at_cut",LAB,v2,edits)
	edits=u.duplicate(true)
	edits[7]=l[7]
	_record("v2_v1_splice_after_cut",LAB,v2,edits)
	for case:Array in [[5,7,"ordinal"],[6,3,"release_without_press"]]:
		edits=u.duplicate(true)
		raw=u[7].duplicate()
		raw[case[0]]=case[1]
		edits[7]=raw
		_record("v2_"+case[2],LAB,v2,edits)
	_record("v2_suffix_as_new",LAB,v2,u.slice(7))
	_record("v2_swapped_middle_chunks",LAB,v2,_swap_chunks(u))
	var impostor:=v2.duplicate(true)
	impostor.stamp=V.make_stamp(v2.trusted_context,["shove","guard","stone_debt","break_stride"])
	_record("v2_self_digest_replaced",LAB,impostor,u)
	_record("v2_unknown_outer",V.RULESET,v2,u)
	if bad or rows.size()!=32:
		printerr("invalid external vector generation")
		quit(1)
		return
	var bytes:=var_to_bytes({"base_tree":args[1],"manifest":R.rules_sha(),"vectors":rows})
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_buffer(bytes)
	file.close()
	print("EXTERNAL REPLAY VECTORS count=",rows.size()," sha256=",_sha(bytes))
	quit(0)
