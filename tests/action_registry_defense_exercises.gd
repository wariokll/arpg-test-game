extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const D:=preload("res://training/action_registry/defense_exercises/defense.gd")
var n:=0
var bad:=0

func ck(ok:bool,what:String)->void:
	n+=1
	if not ok:
		bad+=1
		printerr("FAIL: ",what)
func _initialize()->void: call_deferred("_test")
func frame(tick:int,mx:=0,my:=0,a:=0,ax:=1,ay:=0)->Dictionary:
	return {"tick":tick,"actor_id":1,"move_x":mx,"move_y":my,"action_bits":a,"aim_x":ax,"aim_y":ay}

func play(id:String,script:Array)->Dictionary:
	var one:=D.exercise_replay(id,script)
	var two:=D.exercise_replay(id,script)
	ck(one.ok and two.ok and var_to_bytes(one)==var_to_bytes(two),"deterministic isolated "+id)
	return one

func brace_tape(when:int,first_angle:=Vector2i.RIGHT,release:=0,move:=false)->Array:
	var out:Array=[]
	for i in range(1,13):
		var action:="none"
		if when!=0:
			if i==when: action="brace_press"
			elif i==release: action="brace_release"
			elif i>when and (release==0 or i<release): action="brace_hold"
		var mx:=1 if move and i>=when else 0
		# Later aim changes deliberately cannot rotate a held stance.
		var aim:=Vector2i.LEFT if i>when else first_angle
		out.append({"frame":frame(i,mx,0,0,aim.x,aim.y),"intent":action})
	return out

func root_tape(use:bool,move:bool, try_parry:bool)->Array:
	var out:Array=[]
	for i in range(1,13):
		var mx:=1 if move and i>=5 else 0
		var guard:=C.GUARD if try_parry and i==11 else 0
		out.append({"frame":frame(i,mx,0,guard),"intent":"unburden" if use and i==5 else "none"})
	return out

func _test()->void:
	var shield:=play("front",brace_tape(8))
	var base:=play("front",brace_tape(0))
	ck(shield.state.duel.hp==12 and base.state.duel.hp==6 and shield.trace[-1].events==["brace_absorbed"],"the front half-angle absorbs a real line packet")
	ck(shield.state.energy==4 and shield.state.brace.is_empty(),"paid once, held many ticks, spent after one real block")
	for fail in ["side","area","late","wrong_angle","release"]:
		var id:String=fail if fail in ["side","area"] else "front"
		var when:=10 if fail=="late" else 8
		var facing:=Vector2i.LEFT if fail=="wrong_angle" else Vector2i.RIGHT
		var r:=play(id,brace_tape(when,facing,11 if fail=="release" else 0))
		ck(r.state.duel.hp==6 and r.state.energy==4 and r.trace[-1].events.has("packet_hit"),"paid bracing fails against "+fail)
	var anchored:=play("front",brace_tape(8,Vector2i.RIGHT,0,true))
	var free:=play("front",brace_tape(8,Vector2i.RIGHT,11,true))
	ck(anchored.state.duel.x==0 and free.state.duel.x==48,"facing stance prevents walking until release")
	var ideal:=play("rooted_escape",root_tape(true,true,false))
	var stranded:=play("rooted_escape",root_tape(false,true,false))
	ck(ideal.state.duel.hp==12 and stranded.state.duel.hp==6 and ideal.trace[-1].events.has("packet_miss"),"unburden makes later walking possible and escapes a real disc")
	ck(ideal.state.duel.x==168 and stranded.state.duel.x==0 and ideal.state.energy==3 and ideal.state.root_until==0,"cost, root removal and its non-teleport displacement")
	var waste:=play("rooted_guard",root_tape(true,false,true))
	var patient:=play("rooted_guard",root_tape(false,false,true))
	ck(waste.state.duel.hp==6 and patient.state.duel.hp==12 and patient.trace[-1].events.has("packet_parried"),"clearing a harmless root sacrifices useful parry")
	ck(waste.state.duel.guard_ready==23 and patient.state.root_until==D.ROOT_UNTIL,"guard lock interval and root state preserved correctly")
	var normal:=D.initial("front")
	var original:=normal.duplicate(true)
	var projection:=D.preview(normal,"brace_press",Vector2i(-1,0))
	ck(normal==original and projection.ready_tick==5 and projection.expires==15 and projection.half_angle_deg==45,"read-only forecast exactly reflects brace timing")
	var missing:=D.step(normal,frame(1),"unburden")
	ck(missing.ok and missing.events==["unburden_unavailable"] and missing.state.energy==6,"invalid domain predicate doesn't consume charge")
	var bad_edge:=D.step(normal,frame(1),"brace_hold")
	ck(not bad_edge.ok and bad_edge.state==original and bad_edge.error=="brace_edge","cannot invent held stance")
	ck(not D.step(normal,frame(2),"brace_press").ok and normal==original,"invalid frame no effect")
	var no_aim:=D.step(normal,frame(1,0,0,0,0,0),"brace_press")
	ck(no_aim.ok and no_aim.events==["brace_unavailable"] and no_aim.state.energy==6,"neutral aim doesn't invent direction")
	var frozen:=D.initial("rooted_escape")
	for i in range(1,4): frozen=D.step(frozen,frame(i),"none").state
	var stopped:=D.step(frozen,frame(4,1,0,C.DASH),"none")
	ck(stopped.ok and stopped.state.duel.x==0 and stopped.state.duel.dash_until==0,"movement root blocks attempted dash before Core")
	var recovered:=D.initial("rooted_escape")
	for i in range(1,18):
		recovered=D.step(recovered,frame(i,0,0,C.GUARD if i==4 else 0),"none").state
	ck(D.rooted(recovered,17) and not D.rooted(recovered,18),"root interval is half-open")
	var naturally:=D.step(recovered,frame(18,1),"none")
	ck(naturally.ok and naturally.state.duel.x==24 and naturally.state.energy==6,"natural root expiry resumes movement without spending")
	var reserved:=D.initial("rooted_guard")
	for i in range(1,5):
		reserved=D.step(reserved,frame(i,0,0,C.GUARD if i==4 else 0),"none").state
	var guarded_clear:=D.step(reserved,frame(5),"unburden")
	ck(guarded_clear.ok and guarded_clear.events==["unburden_unavailable"] and guarded_clear.state.energy==6
		and guarded_clear.state.root_until==D.ROOT_UNTIL,"a spent/active guard cannot be reused as clearing currency")
	var guard_window:=D.preview(D.step(reserved,frame(5),"none").state,"unburden",Vector2i.RIGHT)
	ck(not guard_window.available,"unavailable active guard state explicit in preview")
	var field:=D.packet("front")
	ck(D.contains(field,Vector2i(-216,48)) and not D.contains(field,Vector2i(-217,48))
		and not D.contains(field,Vector2i(-216,49)) and not D.contains(field,Vector2i(217,0)),"integer half-width and ray extent")
	ck(D.frontal(Vector2i(10,10),Vector2i.ZERO,Vector2i.RIGHT)
		and not D.frontal(Vector2i(9,10),Vector2i.ZERO,Vector2i.RIGHT),"facing cone boundary inclusive; one unit outside fails")
	ck(D.packet("unknown").is_empty() and not D.exercise_replay("unknown",[]).ok,"unknown exercise cannot be reinterpreted as a live route")
	# Before the synthetic threat, a neutral training fixture is precisely the old reducer.
	var neutral:=D.initial("front")
	var standard:=C.initial_state("counter")
	for t in range(1,12):
		var f:=frame(t)
		neutral=D.step(neutral,f,"none").state
		standard=C.step(standard,f).state
	ck(var_to_bytes(neutral.duel)==var_to_bytes(standard),"no neutral mutation of V1 fixture before custom event")
	print("DEFENSE EXERCISES checks=%d failures=%d"%[n,bad])
	quit(1 if bad else 0)
