extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const D:=preload("res://training/action_registry/route_exercises/routes.gd")
var n:=0
var bad:=0

func ck(ok:bool,what:String)->void:
	n+=1
	if not ok:
		bad+=1
		printerr("FAIL: ",what)
func _initialize()->void: call_deferred("_test")
func frame(tick:int,aim:=Vector2i.RIGHT,mx:=0,my:=0)->Dictionary:
	return {"tick":tick,"actor_id":1,"move_x":mx,"move_y":my,"action_bits":0,"aim_x":aim.x,"aim_y":aim.y}

func tape(plan:Dictionary,limit:=30)->Array:
	var out:Array=[]
	for i in range(1,limit+1):
		var cue:Array=plan.get(i,["none",Vector2i.RIGHT])
		out.append({"frame":frame(i,cue[1]),"intent":cue[0]})
	return out
func flat(r:Dictionary)->Array:
	var all:Array=[]
	for line:Dictionary in r.trace:
		all.append_array(line.events)
	return all
func play(id:String,script:Array)->Dictionary:
	var one:=D.exercise_replay(id,script)
	var two:=D.exercise_replay(id,script)
	ck(one.ok and two.ok and var_to_bytes(one)==var_to_bytes(two),"deterministic isolated "+id)
	return one

func _test()->void:
	var cut:=tape({2:["cut",Vector2i(1,-1)]})
	var late:=tape({11:["cut",Vector2i(1,-1)]})
	var changed:=play("cut_marked",cut)
	var baseline:=play("cut_marked",tape({}))
	var inefficient:=play("cut_unmarked",cut)
	var bypass:=play("cut_unmarked",tape({}))
	var too_late:=play("cut_marked",late)
	ck(changed.state.lock=="south" and baseline.state.lock=="north" and changed.state.energy==4,"paid cut removes a future route only when marked")
	ck(changed.state.opponent.y>0 and baseline.state.opponent.y<0 and flat(changed).has("rig_contact"),"marked opponent actually walks down the other route to live sensor")
	ck(inefficient.state.lock=="north" and inefficient.state.opponent==bypass.state.opponent and ineffective_sensor(inefficient,bypass),"unmarked enemy same path, loses own sensor")
	ck(too_late.state.lock=="north" and flat(too_late).has("rig_severed_after_lock") and too_late.state.energy==4 and not too_late.state.owned.north,"committed branch never moves, paid late cut still destroys owned gear")
	var same_boundary:=play("cut_marked",tape({D.LOCK_NORMAL:["cut",Vector2i(1,-1)]}))
	ck(same_boundary.state.lock=="south" and same_boundary.trace[D.LOCK_NORMAL-1].events==["rig_closed","locked_south"],
		"cut happens before the commit on the shared boundary, never on a later tick")
	var wrong_lane:=play("cut_marked",tape({1:["cut",Vector2i(1,1)]}))
	ck(wrong_lane.state.lock=="north" and wrong_lane.state.energy==4 and not wrong_lane.state.owned.south,"closing the spare route is valid but yields no change")
	var wrong:=play("cut_marked",tape({1:["cut",Vector2i.LEFT]}))
	ck(wrong.state.energy==6 and wrong.state.owned.north and wrong.state.owned.south,"out of aim is a harmless unavailable action")
	var a:=D.initial("cut_marked")
	var readonly:=a.duplicate(true)
	var forecast:=D.preview(a,"cut",Vector2i(1,-1))
	ck(a==readonly and forecast.endpoint=="north" and forecast.position==Vector2i(144,-64),"detached preview is actual aimed endpoint")
	var now:=D.step(a,frame(1,Vector2i(1,-1)),"cut")
	var dup:=D.step(now.state,frame(2,Vector2i(1,-1)),"cut")
	ck(dup.state.energy==4 and dup.events==["cut_unavailable"],"cannot cut already removed rig or spend again before cooldown")

	var actions:={2:["bearing_press",Vector2i(1,-1)],3:["bearing_hold",Vector2i(1,1)],4:["bearing_release",Vector2i(1,1)],
		5:["bearing_press",Vector2i(1,1)],6:["bearing_release",Vector2i(1,-1)]}
	var successful:=play("bearing_ready",tape(actions))
	var absent:=play("bearing_ready",tape({}))
	ck(flat(successful).has("bearing_swapped") and successful.state.lock=="south" and absent.state.lock=="north"
		and successful.state.energy==3,"distinct press/release pair changes only next target")
	ck(successful.state.opponent.y>0 and absent.state.opponent.y<0 and flat(successful).has("lure_contact") and flat(absent).has("lure_cold"),
		"physically follows moving active lure instead of one that expires in transit")
	ck(successful.trace[3].state.painted=="north" and successful.trace[5].state.armed_swap=="south",
		"aim altered on release cannot replace latched marker")
	var harmful:=play("bearing_bad",tape(actions))
	var good_default:=play("bearing_bad",tape({}))
	ck(harmful.state.energy==3 and harmful.state.lock=="south" and flat(harmful).has("lure_cold") and flat(good_default).has("lure_contact"),
		"same paid switch to shorter lifetime is worse")
	var locked:=play("bearing_locked",tape(actions))
	var locked_base:=play("bearing_locked",tape({}))
	ck(locked.state.lock=="north" and locked.state.opponent==locked_base.state.opponent and flat(locked).has("bearing_too_late"),
		"second confirmation after commitment doesn't change a running pursuit")
	var duplicate_mark:=actions.duplicate(true)
	duplicate_mark[5]=["bearing_press",Vector2i(1,-1)]
	duplicate_mark.erase(6)
	var duplicated:=play("bearing_ready",tape(duplicate_mark))
	ck(duplicated.state.lock=="north" and duplicated.state.energy==3 and flat(duplicated).has("bearing_unavailable") and flat(duplicated).has("draft_expired"),
		"same marker cannot occupy two slots; incomplete paid draft expires")
	var taped:=actions.duplicate(true)
	taped.erase(6)
	taped[12]=["bearing_hold",Vector2i.RIGHT]
	taped[13]=["bearing_release",Vector2i.RIGHT]
	var expired:=play("bearing_ready",tape(taped))
	ck(flat(expired).has("mark_cancelled") and expired.state.energy==3 and expired.state.lock=="north","holding across expiry cannot mint replacement/respend")
	ck(D.point("bearing_ready","south",7)==Vector2i(147,64) and D.point("bearing_ready","south",8)==Vector2i(150,64),
		"bait has reproducible moving geometry, separate from fixed rig")
	ck(D.armed("bearing_ready","north",17) and not D.armed("bearing_ready","north",18),"lure live interval exclusive at its terminal boundary")
	ck(not D.step(D.initial("bearing_ready"),frame(1),"bearing_release").ok and not D.exercise_replay("forged",[]).ok,
		"orphan release / wrong exercise rejected")
	var v1:=C.initial_state("trapper")
	var neutral:=D.initial("bearing_ready")
	for i in range(1,14):
		var f:=frame(i)
		v1=C.step(v1,f).state
		neutral=D.step(neutral,f,"none").state
	ck(var_to_bytes(v1)==var_to_bytes(neutral.duel),"route exercise never changes the V1 fixture with neutral input")
	print("ROUTE EXERCISES checks=%d failures=%d"%[n,bad])
	quit(1 if bad else 0)

func ineffective_sensor(cut:Dictionary,base:Dictionary)->bool:
	return not cut.state.owned.north and flat(cut).has("rig_gone") and flat(base).has("rig_contact")
