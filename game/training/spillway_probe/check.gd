extends SceneTree
const S:=preload("./spillway.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var checks:=0
var fails:=0
func _initialize()->void:call_deferred("run")
func ck(p:bool,what:String)->void:
	checks+=1
	if not p:
		fails+=1
		push_error(what)
func frame(t:int,mode:String)->Dictionary:
	var m:=Vector2i.RIGHT
	var dash:=false
	match mode:
		"dash": dash=t==24
		"early": dash=t==13
		"walk": m=Vector2i.DOWN if t<=5 else (Vector2i.RIGHT if t<=52 else Vector2i.UP)
		"wait": m=Vector2i.ZERO if t>=13 and t<=28 else Vector2i.RIGHT
		"stand": m=Vector2i.RIGHT if t<=25 else Vector2i.ZERO
	return {"tick":t,"actor_id":C.PLAYER,"move_x":m.x,"move_y":m.y,"aim_x":1,"aim_y":0,"action_bits":C.DASH if dash else 0}
func play(origin:String,mode:String)->Dictionary:
	var s:=S.initial(origin)
	var all:Array=[]
	for t:int in range(1,121):
		var r:=S.advance(s,frame(t,mode))
		if not r.ok:return {}
		s=r.state
		all.append_array(r.events)
		if s.result!="running":return {"state":s,"events":all,"p":S.projection(s)}
	return {}
func run()->void:
	var z:Dictionary=S.water(25).zone
	ck(S.water(24).phase=="warning" and S.water(24).zone==z and z.from_tick==25 and z.until_tick==29,"announced exact first strip")
	ck(S.water(25).phase=="active" and S.water(28).phase=="active" and S.water(29).phase=="calm" and S.water(37).phase=="warning" and S.water(61).phase=="active","phase boundaries")
	ck(C.contains(z,264,96) and not C.contains(z,265,96) and not C.contains(z,264,97),"inclusive physical boundary")
	var plan:Dictionary={"dash":[39,12,"crossed",[[25,0]]],"walk":[56,12,"crossed",[]],"wait":[63,12,"crossed",[]],"early":[39,6,"crossed",[[25,6]]],"straight":[47,6,"crossed",[[25,6]]],"stand":[61,0,"death",[[25,6],[61,6]]]}
	for origin:String in ["counter","trapper"]:
		for k:String in plan:
			var r:=play(origin,k)
			if r.is_empty():ck(false,origin+" terminal "+k);continue
			ck(r==play(origin,k),origin+" deterministic "+k)
			var hits:Array=[]
			for e:Dictionary in r.events:
				if e.kind in ["water_evaded","water_hit"]:hits.append([e.tick,e.damage])
			if [r.p.tick,r.p.hp,r.p.result,hits]!=plan[k]:
				printerr([origin,k,r.p,hits])
			ck([r.p.tick,r.p.hp,r.p.result,hits]==plan[k],origin+" expected "+k)
			var suffix:=S.advance(r.state,frame(r.p.tick+1,k))
			ck(not suffix.ok and suffix.state==r.state and suffix.events.is_empty(),"post-terminal refuses")
	var start:=S.initial("counter")
	var input:=frame(1,"straight")
	input.action_bits=C.LIGHT
	var denied:=S.advance(start,input)
	ck(not denied.ok and denied.state==start and denied.events.is_empty(),"no fake combat action or beat")
	print("SPILLWAY_PROBE checks=%d failures=%d" % [checks,fails])
	quit(int(fails!=0))
