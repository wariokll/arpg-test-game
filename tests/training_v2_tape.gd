extends SceneTree
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const Tape:=preload("res://training/action_registry/progress_rehearsal.gd")
var checks:=0
var fails:=0

func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		fails+=1
		printerr("FAIL: ",msg)

func frame(t:int,logical:int,edge:int)->Dictionary:
	return {"version":2,"tick":t,"actor_id":1,"move_x":0,"move_y":0,
		"aim_x":1,"aim_y":0,"action_slot":logical,"edge":edge}

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not args[0].is_absolute_path() or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var mode:=args[1]
	if mode not in ["producer","consumer"]:
		quit(2)
		return
	var file:=args[0].path_join("training-v2-process.tape")
	var ctx:={"profile_id":"training_local","origin":"counter","ticket_scope":"a".repeat(64),
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":R.rules_sha()}
	var slots:=["guard","shove","stone_debt","break_stride"]
	var stamp:=V.make_stamp(ctx,slots)
	var lock:=R.bind(stamp,ctx,stamp.sha)
	ck(lock!=null,"independent trusted fixture")
	if lock==null:
		quit(1)
		return
	var header:=Tape.header(ctx,lock)
	var chain:=Tape.initial_chain(header)
	var expected:=header.duplicate()
	var frames:=[]
	var state:=R.initial("counter",lock)
	for t in range(1,32):
		var f:=frame(t,4 if t==31 else 0,V.PRESS if t==31 else V.NONE)
		var raw:=V.encode(f,lock,t,state.pressed)
		var data:=Tape.row(chain,raw)
		ck(data.size()==Tape.ROW_BYTES,"row with actual valid frame "+str(t))
		expected.append_array(data)
		chain=data.slice(V.WIDTH)
		frames.append(raw)
		var step:=R.advance(state,lock,raw)
		if not step.ok:
			printerr(step.error)
			quit(1)
			return
		state=step.state
	var ack:={"tick":31,"chain":chain}
	var expected_replay:=R.replay("counter",lock,frames)
	ck(expected_replay.ok and state.pressed==4 and state.energy<R.initial("counter",lock).energy,
		"real press is accepted and changes budget")
	if mode=="producer":
		if fails>0 or FileAccess.file_exists(file):
			quit(1)
			return
		var out:=FileAccess.open(file,FileAccess.WRITE)
		if out==null:
			quit(1)
			return
		out.store_buffer(expected)
		out.flush()
		out.close()
		if FileAccess.get_file_as_bytes(file)!=expected:
			quit(1)
			return
		print("TRAINING V2 PRESS READY ",Tape.sha(expected).hex_encode())
		return # Supervisor must terminate this producer, not run the consumer in-process.
	var disk:=FileAccess.get_file_as_bytes(file)
	var got:=Tape.recover(disk,ctx,stamp,stamp.sha,ack)
	ck(got.ok and disk==expected,"fresh process reads the exact acknowledged bytes")
	if not got.ok:
		quit(1)
		return
	ck(got.frames==frames and var_to_bytes(got.state)==var_to_bytes(expected_replay.state),
		"fresh replay equals independent full registry replay")
	ck(got.state.pressed==4,"hold state exactly restored")
	var h:=V.encode(frame(32,4,V.HOLD),lock,32,4)
	var r:=V.encode(frame(33,4,V.RELEASE),lock,33,4)
	var added:=Tape.row(got.chain,h)
	var longer:=disk+added+Tape.row(added.slice(V.WIDTH),r)
	var combined:=Tape.recover(longer,ctx,stamp,stamp.sha,ack)
	var direct:=R.replay("counter",lock,frames+[h,r])
	ck(combined.ok and combined.state.pressed==0 and var_to_bytes(combined.state)==var_to_bytes(direct.state),
		"hold and release continue with exactly one press spend")
	ck(combined.ok and combined.state.energy>=got.state.energy,"held or released action never spends again")
	ck(Tape.recover(disk.slice(0,39),ctx,stamp,stamp.sha,ack).error=="header_incomplete","partial header is not a blank slate")
	var cut:=disk+added.slice(0,8)
	var torn:=Tape.recover(cut,ctx,stamp,stamp.sha,ack)
	ck(torn.ok and torn.tail==8 and torn.frames.size()==31,"only unacknowledged partial row can be ignored")
	var next_ack:={"tick":32,"chain":added.slice(V.WIDTH)}
	ck(Tape.recover(cut,ctx,stamp,stamp.sha,next_ack).error=="training_rollback","cannot erase an acknowledged row")
	var bad_row:=added.duplicate()
	bad_row[-1]=bad_row[-1]^1
	ck(Tape.recover(disk+bad_row,ctx,stamp,stamp.sha,ack).error=="training_checksum","full corruption is not a torn tail")
	var bad_edge:=h.duplicate()
	bad_edge[6]=V.PRESS
	ck(Tape.recover(disk+Tape.row(chain,bad_edge),ctx,stamp,stamp.sha,ack).error=="training_frame_edge",
		"correct hash does not legalize a repeated press")
	var fake:=V.make_stamp(ctx,["shove","guard","stone_debt","break_stride"])
	ck(Tape.recover(disk,ctx,fake,stamp.sha,ack).error=="training_lock","same profile does not authorize reordering")
	var alternate:=Tape.row(chain,V.encode(frame(32,4,V.RELEASE),lock,32,4))
	ck(Tape.recover(disk+alternate,ctx,stamp,stamp.sha,next_ack).error=="training_ack_chain",
		"second legal command at the same tick cannot replace acknowledged bytes")
	ck(FileAccess.get_file_as_bytes(file)==disk,"the rehearsal reader never modifies the tape")
	print("TRAINING V2 TAPE checks=%d failures=%d" % [checks,fails])
	quit(1 if fails else 0)
