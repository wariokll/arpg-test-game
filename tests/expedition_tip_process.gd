extends "expedition_authority.gd"
# Script-local extension; no fixture resources in the exported game.

func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()<2:
		quit(2)
		return
	var mode:=args[0]
	var root:=args[1]
	var raw:=Catalog.copy_v1()
	var co=Co.new()
	if mode=="crash" or mode=="crash_boot":
		co._phase_for_test=func(phase: String,dest: String) -> bool:
			if phase==args[2] and dest==args[3]:
				print("EXPEDITION CRASH READY")
				while true: OS.delay_msec(100)
			return false
	var initial:Dictionary=co.open_session(root,raw,"tiptest")
	check(initial.ok,"initial open "+str(initial.get("error","")))
	if not initial.ok:
		quit(1)
		return
	match mode:
		"setup":
			check(initial.phase=="hub","fresh genesis")
			var v:Dictionary=co.dispatch({"kind":"launch","run_id":"tip_run","seed":26,"archetype":"counter","selection":{},"insured":""})
			v=co.dispatch(enter(v,v.choices[0].id))
			v=co.dispatch(battle(v,true))
			v=co.dispatch(enter(v,"beacon"))
			check(v.ok and v.phase=="offer","actual battle, awaiting choice")
			var bytes:=var_to_bytes({"kind":"secure","run_id":"tip_run","node":"beacon","choice":v.offers[0].instance_id})
			var file:=FileAccess.open(root.get_base_dir().path_join("command"),FileAccess.WRITE)
			file.store_buffer(bytes)
			file.close()
		"crash":
			var c:Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(root.get_base_dir().path_join("command")))
			co.dispatch(c)
			check(false,"crash hook not reached")
		"boot":
			check(initial.phase=="hub" and Store.load(root.path_join("ledger")).generation==0,"genesis pair recovered")
		"recover":
			var c:Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(root.get_base_dir().path_join("command")))
			var before:Dictionary=Store.load(root.path_join("ledger"))
			if args[2]=="committed":
				check(initial.phase=="choose" and initial.owned.has(c.choice),"complete committed event on reopen")
			else:
				check(initial.phase=="offer" and initial.owned.is_empty(),"no grant before event publication")
			var reply:Dictionary=co.dispatch(c)
			var saved:Dictionary=Store.load(root.path_join("ledger"))
			check(reply.ok and reply.retry==(args[2]=="committed") and reply.owned.size()==1 and reply.owned.has(c.choice),"recover original operation exactly once")
			check(saved.ok and saved.generation==2 and saved.profile.payload.owned.has(c.choice),"real store has exactly two generations beyond genesis")
			check(reply.receipts.size()==1 and reply.receipts[0]==saved.receipt,"exact receipt from real store")
			if args[2]=="committed": check(before.head==saved.head and before.receipt==saved.receipt,"retry heads and receipt unchanged")
			var again:Dictionary=co.dispatch(c)
			check(again.ok and again.retry and again.receipts==reply.receipts and Store.load(root.path_join("ledger")).head==saved.head,"same receipt on repeat")
		_:
			check(false,"unknown mode")
	if fails==0: print("EXPEDITION PROCESS PASS ",mode)
	quit(1 if fails else 0)
