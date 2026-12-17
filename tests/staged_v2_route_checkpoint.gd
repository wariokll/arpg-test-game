extends "staged_v2_route_stream.gd"
## Disposable subprocess bridge; does not open a disk profile.
func _initialize()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=2 and argv.size()!=4:
		quit(2)
		return
	var origin:String=argv[1]
	if origin not in ["counter","trapper"]:
		quit(2)
		return
	var f:=at_boss(origin)
	if not f.ok:
		quit(3)
		return
	var t:Dictionary=f.ticket
	var s:RefCounted=f.route
	var name:="debt" if origin=="counter" else "thread"
	var path:String=get_script().resource_path.get_base_dir().path_join("fixtures/staged_route/"+name+".hex")
	var witness:=FileAccess.get_file_as_string(path).strip_edges().hex_decode()
	var target:=55 if origin=="counter" else 170
	if argv[0]=="produce" and argv.size()==2:
		var ack:Dictionary=s.begin_stream(t)
		for index in range(0,(target+1)*V.WIDTH,V.WIDTH):
			ack=s.append_frame(t,ack.head,witness.slice(index,index+V.WIDTH))
			if not ack.ok:
				quit(4)
				return
			if ack.tick in [target-1,target,target+1]:
				print("CHECKPOINT ",JSON.stringify({"head":ack.head,"tick":ack.tick,"held":ack.pressed,
					"scope":t.challenge,"prefix":witness.slice(0,ack.tick*V.WIDTH).hex_encode(),
					"origin":origin}))
		# The supervisor terminates only this test process.
		while true:
			OS.delay_msec(100)
	elif argv[0]=="resume" and argv.size()==4:
		var raw:=argv[3].hex_decode()
		var ack:Dictionary=s.simulate_restart(t,argv[2],raw)
		if not ack.ok:
			print("REFUSED ",ack.error)
			quit(5)
			return
		var restore:={"tick":ack.tick,"held":ack.pressed,"head":ack.head,"scope":t.challenge}
		for index in range(raw.size(),witness.size(),V.WIDTH):
			ack=s.append_frame(t,ack.head,witness.slice(index,index+V.WIDTH))
			if not ack.ok:
				quit(6)
				return
		var final:Dictionary=s.close_stream(t,ack.head)
		if not final.ok:
			quit(7)
			return
		print("RESUMED ",JSON.stringify({"restore":restore,"receipt":final.receipt}))
		quit()
	else:
		quit(2)
