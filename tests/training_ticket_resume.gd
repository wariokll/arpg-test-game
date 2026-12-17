extends SceneTree
# Test-only glue. Neither desk nor tape imports this script.
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const Tape:=preload("res://training/action_registry/progress_rehearsal.gd")
const Desk:=preload("res://training/expedition_trial/desk.gd")
const KIT:=["guard","break_stride","stone_debt","shove"]
const PRESS_TICK:=31
var checks:=0
var bad:=0

func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		bad+=1
		printerr("FAIL: ",what)
func fail(reason:String)->void:
	printerr("ERROR: ",reason)
	quit(1)
func frame(t:int,slot:int,edge:int)->Dictionary:
	return {"version":2,"tick":t,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_slot":slot,"edge":edge}

func setup()->Dictionary:
	var desk=Desk.create("rehearsal_local",17)
	if desk==null or not desk.select("counter",KIT).ok: return {}
	var issued:Dictionary=desk.issue()
	if not issued.ok: return {}
	var opened:Dictionary=desk.open(issued.ticket)
	if not opened.ok: return {}
	var lock:=R.bind(issued.ticket.stamp,opened.context,opened.expected_stamp)
	if lock==null: return {}
	return {"desk":desk,"ticket":issued.ticket,"opened":opened,"lock":lock}

func drive(run:Dictionary,state:Dictionary,chain:PackedByteArray,prefix_only:bool)->Dictionary:
	var lock:V.Lock=run.lock
	var rows:=PackedByteArray()
	var frames:Array=[]
	var edges:Array=[]
	var before_last:=chain
	while state.duel.outcome=="running" and state.duel.tick<(PRESS_TICK if prefix_only else 500):
		var s:Dictionary=state.duel
		var t:int=s.tick+1
		var slot:int=state.pressed
		var edge:int=V.RELEASE if slot!=0 else V.NONE
		if prefix_only and t==PRESS_TICK:
			slot=6
			edge=V.PRESS
			before_last=chain
		elif not prefix_only and t==PRESS_TICK+1:
			slot=6
			edge=V.HOLD
		elif not prefix_only and slot==0:
			if s.phase=="warning" and t==C.hazard(s).from_tick: slot=3
			elif t<s.riposte_until: slot=V.SHARED_LIGHT
			if slot!=0: edge=V.PRESS
		var raw:=V.encode(frame(t,slot,edge),lock,t,state.pressed)
		var advanced:=R.advance(state,lock,raw)
		if not advanced.ok: return {}
		var row:=Tape.row(chain,raw)
		rows.append_array(row)
		chain=row.slice(V.WIDTH)
		frames.append(raw)
		state=advanced.state
		if not prefix_only and t<=PRESS_TICK+2:
			edges.append({"edge":edge,"pressed":state.pressed,"energy":state.energy,"effects":advanced.effects})
	return {"state":state,"rows":rows,"frames":frames,"chain":chain,"before_last":before_last,"edges":edges}

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<2 or not args[0].is_absolute_path() or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var current:=setup()
	if current.is_empty():
		fail("school desk setup")
		return
	var header:=Tape.header(current.opened.context,current.lock)
	var prefix:=drive(current,current.opened.preview,Tape.initial_chain(header),true)
	if prefix.is_empty() or prefix.state.pressed!=6 or prefix.state.energy!=3:
		fail("fixed checkpoint must include real RB press and charge debit")
		return
	var expected_data:PackedByteArray=header+prefix.rows
	var location:=args[0].path_join("ticket-ack-training.tape")
	if args.size()==2 and args[1]=="producer":
		if FileAccess.file_exists(location):
			fail("fixture file already exists")
			return
		var f:=FileAccess.open(location,FileAccess.WRITE)
		if f==null:
			fail("fixture file")
			return
		f.store_buffer(expected_data)
		f.flush()
		f.close()
		if FileAccess.get_file_as_bytes(location)!=expected_data or current.desk.view().accepted!=0:
			fail("prefix must be physically present before ACK and no settle")
			return
		print("TRIAL ACK %s %s %s"%[current.ticket.challenge,current.opened.expected_stamp,prefix.chain.hex_encode()])
		return # Stay alive until the independent test supervisor interrupts us.
	if args.size()!=5 or args[1]!="consumer" or not V._hex64(args[2]) or not V._hex64(args[3]) or not V._hex64(args[4]):
		quit(2)
		return
	var ack:={"tick":PRESS_TICK,"chain":args[4].hex_decode()}
	ck(args[2]==current.ticket.challenge and args[3]==current.opened.expected_stamp and ack.chain==prefix.chain,
		"independent fixture issuance and trusted ACK agree across processes")
	if bad>0:
		quit(1)
		return
	var disk:=FileAccess.get_file_as_bytes(location)
	var ctx:Dictionary=current.opened.context
	var stamp:Dictionary=current.ticket.stamp
	var expected:String=current.opened.expected_stamp
	var recovered:=Tape.recover(disk,ctx,stamp,expected,ack)
	ck(recovered.ok and recovered.tail==0 and recovered.frames==prefix.frames
		and var_to_bytes(recovered.state)==var_to_bytes(prefix.state),"detached bytes replay to the exact expected prefix")
	if not recovered.ok:
		quit(1)
		return
	ck(recovered.state.pressed==6 and recovered.state.energy==3 and recovered.state.stamp_sha==expected
		and current.lock.skill_at(3)=="shove","same frozen ordinal, held state and paid charge restored")
	var different:=V.encode(frame(PRESS_TICK,4,V.PRESS),current.lock,PRESS_TICK,0)
	var counterfeit:=disk.slice(0,disk.size()-Tape.ROW_BYTES)+Tape.row(prefix.before_last,different)
	ck(Tape.recover(counterfeit,ctx,stamp,expected,ack).error=="training_ack_chain","well-formed changed prefix is not the acknowledged prefix")
	var bad_edge:=PackedByteArray([2,PRESS_TICK+1,0,1,49,6,V.PRESS])
	ck(Tape.recover(disk+Tape.row(recovered.chain,bad_edge),ctx,stamp,expected,ack).error=="training_frame_edge",
		"hash after ACK does not authorize repeating an already-held press")
	ck(Tape.recover(disk.slice(0,disk.size()-1),ctx,stamp,expected,ack).error=="training_rollback","cannot truncate an acknowledged row")
	var forged:=V.make_stamp(ctx,["shove","break_stride","stone_debt","guard"])
	ck(Tape.recover(disk,ctx,forged,expected,ack).error=="training_lock","substituted slots cannot recover same scope")
	ck(current.desk.submit(current.ticket,recovered.frames).error=="non_terminal" and current.desk.view().accepted==0,
		"verified prefix cannot settle")
	var after:=drive(current,recovered.state,recovered.chain,false)
	ck(not after.is_empty() and after.state.duel.outcome=="victory" and after.state.duel.hp==12,"resumed fixture wins")
	if after.is_empty():
		quit(1)
		return
	ck(after.edges==[{"edge":V.HOLD,"pressed":6,"energy":3,"effects":[]},{"edge":V.RELEASE,"pressed":0,"energy":3,"effects":[]}],
		"HOLD and RELEASE preserve charge and do not re-execute shove")
	var terminal:=Tape.recover(disk+after.rows,ctx,stamp,expected,ack)
	var direct:=R.replay("counter",current.lock,prefix.frames+after.frames)
	ck(terminal.ok and direct.ok and terminal.frames==prefix.frames+after.frames
		and var_to_bytes(terminal.state)==var_to_bytes(direct.state),"loaded + continued trace equals full replay")
	if not terminal.ok:
		quit(1)
		return
	var impostor:Array=terminal.frames.duplicate()
	impostor[PRESS_TICK]=bad_edge
	ck(current.desk.submit(current.ticket,impostor).error=="invalid_replay:edge" and current.desk.view().accepted==0,
		"direct fake loaded frame also fails independent desk replay")
	var receipt:Dictionary=current.desk.submit(current.ticket,terminal.frames)
	ck(receipt.ok and receipt.receipt.outcome=="victory" and receipt.receipt.tick==terminal.state.duel.tick
		and receipt.receipt.effects.count("pushed")==1,"one applied shove and one verified winning receipt")
	ck(current.desk.submit(current.ticket,terminal.frames).error=="already_settled" and current.desk.view().accepted==1
		and FileAccess.get_file_as_bytes(location)==disk,"double acceptance fails and tape is unmodified")
	if receipt.ok:
		print("RESUMED TRIAL outcome=%s tick=%d receipt=%s"%[receipt.receipt.outcome,receipt.receipt.tick,receipt.receipt.receipt_id])
	print("TRAINING TICKET RESUME checks=%d failures=%d"%[checks,bad])
	quit(1 if bad else 0)
