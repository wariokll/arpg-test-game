extends SceneTree
const L:=preload("res://training/linked_fuse/linked_fuse.gd")
const C:=L.C
var checks:=0
var bad:=0

func req(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		printerr("FAIL LINKED FUSE: "+what)
	return ok

func frame(t:int,mx:=0,my:=0,a:=0,ax:=1,ay:=0)->Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":mx,"move_y":my,"action_bits":a,"aim_x":ax,"aim_y":ay}

func tape(plan:String,lane:int,limit:=45)->Array:
	var out:Array=[]
	for t:int in range(1,limit+1):
		var f:=frame(t)
		match plan:
			"pair","single","same_span","held","price":
				if t==1:f=frame(t,0,0,C.PLACE,1 if plan=="price" else 0,0 if plan=="price" else -1)
				if t==25 and plan in ["pair","same_span","price"]:
					f=frame(t,0,0,C.PLACE,0,-1 if plan=="same_span" else 1)
				if t==27 and plan=="same_span":f=frame(t,0,0,C.PLACE,0,1)
				if t>1 and t<=31 and plan=="held":f=frame(t,0,0,C.PLACE,0,-1)
			"upper":
				if t==1:f=frame(t,0,0,C.PLACE,0,1)
			"midpoint":
				if t<=5:f=frame(t,-1)
				elif t==6:f=frame(t,0,0,C.PLACE)
				elif t<=11:f=frame(t,1)
			"forward":
				if t<=10:f=frame(t,1)
				elif t==11:f=frame(t,0,0,C.PLACE)
				elif t<=21:f=frame(t,-1)
		if lane!=0 and t>=26 and plan not in ["same_span","held"]:
			f=frame(t,-1,lane if t<=32 else 0)
		out.append(f)
	return out

func event(run:Dictionary,kind:String,skill:String)->Array:
	var found:Array=[]
	for cut:Dictionary in run.trace:
		for e:Dictionary in cut.events:
			if e.kind==kind and e.skill_id==skill:found.append(e)
	return found

func motion(s:Dictionary)->Array:
	return [s.x,s.y,s.enemy_x,s.enemy_y,s.phase,s.warn_tick,s.strike_x,s.strike_y,s.hp]

func walked_before_fork(run:Dictionary)->int:
	var prev:=Vector2i.ZERO
	var distance:=0
	for i:int in range(25):
		var s:Dictionary=run.trace[i].state
		var point:=Vector2i(s.x,s.y)
		distance+=absi(point.x-prev.x)+absi(point.y-prev.y)
		prev=point
	return distance

func side(tier:int,lane:int,unique:Dictionary,neutral:Dictionary)->bool:
	var fs:=tape("pair",lane)
	var link:=L.replay(unique,fs,tier)
	var low:=L.replay(neutral,fs,tier)
	var high:=L.replay(neutral,tape("upper",lane),tier)
	var middle_tape:=tape("midpoint",lane)
	var middle:=L.replay(neutral,middle_tape,tier)
	var forward_tape:=tape("forward",lane)
	var forward:=L.replay(neutral,forward_tape,tier)
	if not req(link.ok and low.ok and high.ok and middle.ok and forward.ok,"all five routes use actual legal Core input"):return false
	var linked_damage:=event(link,"damage",L.RULE)
	var ld:=event(low,"damage","mine")
	var hd:=event(high,"damage","mine")
	var md:=event(middle,"damage","mine")
	var fd:=event(forward,"damage","mine")
	var armed:=event(link,"link_armed",L.RULE)
	var anchors:=event(link,"link_place",L.RULE)
	if not req(anchors.size()==2 and anchors.map(func(x:Dictionary)->int:return x.tick)==[1,25] \
			and anchors[0].position=={"x":0,"y":-128} and anchors[1].position=={"x":0,"y":128} \
			and armed.size()==1 and armed[0].tick==33,"two actually placed nodes and delayed arming"):return false
	if not req(linked_damage.size()==1 and linked_damage[0].tick==43 and linked_damage[0].amount==6 \
			and link.trace[41].state.enemy_x==1 and link.trace[42].state.enemy_x==-23 \
			and link.trace[42].state.enemy_y==lane*119 and link.trace[42].nodes.is_empty(), \
			"real crossover consumes both, with one stock-size hit"):return false
	if not req([ld.size(),hd.size(),md.size()]==([1,0,0] if lane<0 else [0,1,0]), \
			"one disk covers only its own lane, midpoint misses both"):return false
	var best:Dictionary=ld[0] if lane<0 else hd[0]
	if not req(best.tick==39 and best.amount==6 and link.state.enemy_hp==24 and link.state.hp==12 \
			and link.state.outcome=="running","right preplanned stock is faster on its lane; no fabricated victory"):return false
	if not req(middle.trace[5].state.mine_placed==6 and middle.trace[5].state.mine_x==8 and middle.trace[5].state.mine_y==0 \
			and event(middle,"armed","mine")[0].tick==14 and fs.slice(25)==middle_tape.slice(25), \
			"midpoint alternative is legal, armed early, and has identical input after preparation"):return false
	if not req(forward.trace[10].state.mine_placed==11 and forward.trace[10].state.mine_x==368 \
			and fd.size()==1 and fd[0].tick==22 and fd[0].amount==6 and fs.slice(25)==forward_tape.slice(25), \
			"allowed early forward disk hits EITHER future track faster than a link"):return false
	if not req(walked_before_fork(forward)==480 and walked_before_fork(link)==0, \
			"same damage can be achieved by stock, but this alternative advances and withdraws 480 units"):return false
	# For either signed centre Y, hitting the opposite track requires a
	# contact with |Y| <= the disk radius; find its rearmost X from real tape.
	var min_x:=C.LIMIT
	for cut:Dictionary in link.trace:
		if absi(cut.state.enemy_y)<=C.MINE_RADIUS:min_x=mini(min_x,cut.state.enemy_x)
	if not req(min_x==292 and min_x-C.MINE_RADIUS-128==84, \
			"any preplaced disk covering both exact tracks needs at least 84 units of forward placement reach"):return false
	for i:int in range(24,fs.size()):
		if not req(motion(link.trace[i].state)==motion(low.trace[i].state) \
				and motion(link.trace[i].state)==motion(high.trace[i].state) \
				and motion(link.trace[i].state)==motion(middle.trace[i].state) \
				and motion(link.trace[i].state)==motion(forward.trace[i].state), \
				"no change to movement, committed hazard or player HP at "+str(i+1)):return false
	if not req(L.replay(unique,fs,tier)==link,"exact replay from allowed frames re-derives all nodes"):return false
	print("LINKED FUSE PAIR tier=",tier," lane=",lane," stock_low=",ld.size()*6," stock_mid=",md.size()*6,
		" stock_high=",hd.size()*6," stock_forward=6 at=22 walked=480 link=6 at=43 walked=0 tape=",var_to_bytes(fs).hex_encode().sha256_text())
	return true

func price(tier:int,unique:Dictionary,neutral:Dictionary)->bool:
	var fs:=tape("price",0)
	var link:=L.replay(unique,fs,tier)
	var stock:=L.replay(neutral,fs,tier)
	if not req(link.ok and stock.ok,"front pressure frames accepted"):return false
	var hit:=event(stock,"damage","mine")
	return req(event(link,"damage",L.RULE).is_empty() and hit.size()==1 and hit[0].tick==32 and hit[0].amount==6 \
		and event(link,"link_armed",L.RULE)[0].tick==33 and link.state.enemy_hp==30 and stock.state.enemy_hp==24, \
		"the early straight approach is a real losing use: linked 0 vs disk 6")

func _initialize()->void:
	var unique:=L.training_offer(L.UNIQUE)
	var neutral:=L.training_offer(L.NEUTRAL)
	var shaped:=unique.duplicate(true)
	shaped.version="unknown"
	req(not L.replay(shaped,[frame(1)]).ok and not L.replay({},[frame(1)]).ok \
		and not L.S.Rules.normalize("trapper",[L.RULE]).ok,"unknown offers fail, V1 cannot accept the laboratory rule")
	req(unique.capacity==neutral.capacity and unique.budget==neutral.budget and unique.base_stats==neutral.base_stats \
		and unique.rule_id==L.RULE and neutral.rule_id=="","equal numbers, just different behaviour")
	var forged:=tape("pair",1)
	forged[8].move_x=1.0
	req(L.replay(unique,forged).get("error")=="frame_field","no alternate input decoder")
	for t:int in range(2):
		for lane:int in [-1,1]:
			if not side(t,lane,unique,neutral):quit(1);return
		if not price(t,unique,neutral):quit(1);return
	var held:=L.replay(unique,tape("held",0,35))
	req(held.ok and event(held,"link_place",L.RULE).size()==1 and event(held,"damage",L.RULE).is_empty(), \
		"holding button does not create second anchor")
	var span:=L.replay(unique,tape("same_span",0,35))
	req(span.ok and event(span,"link_refused",L.RULE).size()==1 and event(span,"link_refused",L.RULE)[0].tick==25 \
		and event(span,"link_place",L.RULE).size()==2 and event(span,"link_place",L.RULE)[1].tick==27, \
		"overlapping anchor refused, no extra cooldown; later valid separate press works")
	var single:=L.replay(unique,tape("single",1,132))
	req(single.ok and event(single,"link_expire",L.RULE).size()==1 and event(single,"link_expire",L.RULE)[0].tick==131 \
		and single.trace[129].nodes.size()==1 and single.trace[130].nodes.is_empty() \
		and event(single,"damage",L.RULE).is_empty(),"single anchor has original exclusive expiry and can never damage")
	req(not L.crosses(Vector2i(0,-128),Vector2i(0,128),Vector2i(16,128),Vector2i(-16,128)) \
		and not L.crosses(Vector2i(0,-128),Vector2i(0,128),Vector2i(0,40),Vector2i(8,40)), \
		"endpoint or starting on the line never counts as a new crossing")
	print("LINKED FUSE LAB checks=",checks," failures=",bad)
	quit(int(bad!=0))
