extends "./balance_signature_pairs.gd"
const W := preload("res://training/ward_v1_trial/ward_kernel.gd")
const GENSHA := "b42e62f726a970d94a5af05332b8d4b5edae11a3708495f773e22c6ed8f83be5"
const ARMS := [
	["echo","route_boss_victory","echo_seal","71db1ab05f9499f71f9769cddd24436cce3070fe8739d019d212dfd22a23f524","3b956840918440da5da89e40d7aa099fb0222d649ff5bd8779502b10fbc7a306","dfffc00f9b8fa39a3e58c01d58050fa97f5e631ab8ff15cf52cb0be2b22f4c49"],
	["token","economy_open_1","wayfarer_token","86ccbf0b04c4599b035650b3391f69f674154c088895cfc290ccb9ad43ba0c16","c074ab0d8ed5e419959e7eeada63fbe723be8ca0435605dcf3ab238e3f4a0b14","14c63feb9042e84e9c866803b9653e2140d5b183a83e19b735844966190abcfe"]]

func harvest(parent:String,row:Array)->Dictionary:
	var root_dir:=DirAccess.open(parent)
	if not expect(root_dir!=null and not root_dir.is_link(row[0]),"disposable real directory"):return {}
	var dir:=parent.path_join(row[0])
	var gen:=dir.path_join("genesis")
	if not expect(FileAccess.get_sha256(gen)==GENSHA and FileAccess.get_sha256(dir.path_join("000012.tip"))==row[4] and FileAccess.get_sha256(dir.path_join("000012.event"))==row[5],"exact archived cut"):return {}
	var g:Variant=bytes_to_var(FileAccess.get_file_as_bytes(gen))
	var co:=Co.new()
	var v:Dictionary=co.open_session(dir,raw,"local_player",g.data.items,false)
	if not expect(v.ok and v.phase=="finished" and v.outcome=="boss_victory" and v.node=="breach" and v.run_id==row[1] and v.seed==59 and v.pending.is_empty(),"true ordinary closed Heart"):return {}
	var id:String=row[3]
	var item:Variant=v.owned.get(id)
	if not expect(item is Dictionary and not v.wear.has(id) and item.base_id==row[2] and item.drop_id=="w1_breach" and item.run_id==row[1] and item.run_seed==59 and I.check_instance(raw,item).ok,"real earned intact reward"):return {}
	if not expect(v.receipts.size()==2,"Heart has a find and automatic evacuation"):return {}
	var f:Dictionary=v.receipts[0]
	var e:Dictionary=v.receipts[1]
	if not expect(f.kind=="found" and e.kind=="evacuate" and f.run_id==row[1] and e.run_id==row[1] and f.outcome.pending==id and e.outcome.secured_now.count(id)==1,"found then evacuated exact selected item"):return {}
	v=first_boss(v,co,"counter",8123,item,0,"geometry_pair_8123")
	if v.is_empty():return {}
	var t:Dictionary=co.challenge_ticket()
	var equipped:Dictionary=v.loadout.equipped
	if not expect(t==v.ticket and t.origin=="counter" and t.node=="breach" and t.encounter=="quarry_boss" and not t.has("threat") and not t.has("ward_study") and equipped.size()==1 and equipped.relic_1.instance_id==id,"same encounter and equipped exact relic"):return {}
	if not expect(t.get(COMPANION)=={"version":R.VERSION,"ids":[R.COUNTER]} if row[0]=="echo" else not t.has(COMPANION),"rule signed by authority"):return {}
	var bound:=W.bind(t)
	var opened:Dictionary=co.resume_battle(t)
	if not expect(not bound.is_empty() and bound.skill.is_empty() and opened.ok and opened.frames.is_empty() and co._typed_equal(opened.state,bound.initial),"canonical prepare and untouched t0"):return {}
	var loadout:Dictionary=v.loadout
	var economy:Array=[loadout.rating,loadout.raw_rating,loadout.base_stats,loadout.capacity_used,loadout.activation_surcharge,loadout.effective_rolls[id],item.explicit_rolls,item.seed]
	return {"co":co,"bound":bound,"ticket":t,"economy":economy,"path":co._state.path.duplicate()}

func pruned(s:Dictionary)->Dictionary:
	var out:=s.duplicate(true)
	out.erase("active_signature")
	return out

func fold(bound:Dictionary,frames:Array)->Dictionary:
	var s:Dictionary=bound.initial.duplicate(true)
	var trace:Array=[]
	for f:Dictionary in frames:
		var r:Dictionary=bound.advance.call(s,f)
		if not r.ok:return {}
		s=r.state
		trace.append({"state":s,"events":r.events})
	return {"state":s,"trace":trace}

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].is_absolute_path() or args[0]!=OS.get_environment("ARPG_EARNED_PAIR_ROOT") or not args[0].get_file().begins_with("arpg-heart-paired."):
		printerr("fresh disposable pair required")
		quit(2);return
	var e:=harvest(args[0],ARMS[0])
	var n:=harvest(args[0],ARMS[1])
	if e.is_empty() or n.is_empty():quit(1);return
	var et:Dictionary=e.ticket.duplicate(true)
	var nt:Dictionary=n.ticket.duplicate(true)
	et.erase(COMPANION);et.erase("challenge");nt.erase("challenge")
	if not expect(e.co._typed_equal(et,nt) and e.ticket.challenge!=n.ticket.challenge and e.co._typed_equal(e.economy,n.economy) and e.economy[0]==8 and e.path==n.path and e.co._typed_equal(pruned(e.bound.initial),n.bound.initial),"only geometry rule differs in combat"):quit(1);return
	var expected:={"front_reach":[0,6],"side_cost":[6,0],"ordinary":[1,1]}
	for label:String in ["front_reach","side_cost","ordinary"]:
		var fs:=counter_prefix(0,label)
		if fs.is_empty():quit(1);return
		var pin:=A.digest(fs)
		var gold:=fold(n.bound,fs)
		var pulse:=fold(e.bound,fs)
		if not expect(not gold.is_empty() and not pulse.is_empty() and A.digest(fs)==pin,"same untouched tape"):quit(1);return
		for i:int in range(fs.size()-int(label!="ordinary")):
			if not expect(e.co._typed_equal(pruned(pulse.trace[i].state),gold.trace[i].state) and e.co._typed_equal(pulse.trace[i].events,gold.trace[i].events),"no unrelated effects at tick %s" % (i+1)):quit(1);return
		var skill:="light" if label=="ordinary" else "riposte"
		var damage:Array=[score(gold,skill).damage,score(pulse,skill).damage]
		if not expect(damage==expected[label] and gold.state.hp==pulse.state.hp and gold.state.outcome=="running" and pulse.state.outcome=="running" and gold.state.enemy_hp-pulse.state.enemy_hp==damage[1]-damage[0],"authentic contact delta "+label):quit(1);return
		if label=="ordinary" and not expect(not fs.any(func(fr:Dictionary)->bool:return fr.action_bits==C.GUARD),"ordinary control never parries"):quit(1);return
		print("EARNED HEART PAIR ",label," t=",fs.size()," neutral/pulse=",damage," tape=",pin)
	print("EARNED HEART PAIRED PREFIX PASS")
	quit(int(problems!=0))
