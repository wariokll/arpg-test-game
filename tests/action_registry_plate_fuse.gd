extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const Lab:=preload("res://training/action_registry/lab.tscn")
var n:=0
var bad:=0
var bound:=false

class Sim:
	var lock:V.Lock
	var s:Dictionary
	var frames:Array=[]
	var log:Array=[]
	var origin:String
	func _init(id:String,l:V.Lock):
		lock=l
		origin=id
		s=R.initial(origin,lock)
	func tick(slot:=0,edge:=0,mx:=0,my:=0,aim:=Vector2i.RIGHT)->bool:
		var t:int=s.duel.tick+1
		var wire:Dictionary={"version":2,"tick":t,"actor_id":1,"move_x":mx,"move_y":my,"aim_x":aim.x,"aim_y":aim.y,"action_slot":slot,"edge":edge}
		var raw:=V.encode(wire,lock,t,s.pressed)
		var r:=R.advance(s,lock,raw)
		if not r.ok: return false
		frames.append(raw)
		s=r.state
		log.append_array(r.effects)
		return true

func ck(v:bool,msg:String)->void:
	n+=1
	if not v:
		bad+=1
		printerr("FAIL: ",msg)

func setup(origin:String)->Sim:
	var is_counter:=origin=="counter"
	var kit:=["guard","shove","stone_debt","bind_plate" if bound else "break_stride"] if is_counter else ["mine","return_thread","false_trail","exposed_fuse" if bound else "draw_snare"]
	var ctx:Dictionary={"profile_id":"training_local","origin":origin,"ticket_scope":origin.sha256_text(),
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":R.rules_sha()}
	var stamp:=V.make_stamp(ctx,kit)
	if stamp.is_empty():
		ck(false,"requested optional IDs absent from authoritative codec")
		return null
	var l:=R.bind(stamp,ctx,stamp.sha)
	return Sim.new(origin,l)

func step(s:Sim,mx:=0,my:=0)->void:
	ck(s.tick(0,0,mx,my),"accepted tick "+str(s.s.duel.tick+1))
func wait_phase(s:Sim,phase:String,limit:=150)->void:
	for i in limit:
		if s.s.duel.phase==phase: return
		step(s)
	ck(false,"bounded observed phase "+phase)

func cast(s:Sim,id:String,aim:Vector2i)->void:
	if bound:
		ck(s.tick(6,V.PRESS,0,0,aim),"new action through its authorized V2 ordinal")
	else:
		# Unit-test boundary only: exercise the isolated effect, never mint a V2 binding.
		# Compare the actual live simulation ticks; no gamepad or replay claim in this mode.
		var effects:Array=[]
		var current:=s.s.duplicate(true)
		var shape:=R.preview(current,id,aim)
		ck(shape.id==id and var_to_bytes(current)==var_to_bytes(s.s),"read-only preview of paid effect")
		R._perform(current,shape,effects,current.duel.tick+1)
		s.s=current
		s.log.append_array(effects)
		step(s)

func release(s:Sim)->void:
	if bound: ck(s.tick(6,V.RELEASE),"released V2 physical action")
	else: step(s)

func proof_replay(s:Sim)->void:
	if bound:
		var r:=R.replay(s.origin,s.lock,s.frames)
		var r2:=R.replay(s.origin,s.lock,s.frames)
		ck(r.ok and r.state==s.s and var_to_bytes(r)==var_to_bytes(r2),"deterministic same frozen ordinal replay")

func pad(view:Control,button:int)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=button
	e.pressed=true
	view.route(e)
	e.pressed=false
	view.route(e)

func _initialize()->void: call_deferred("_test")
func _test()->void:
	bound=OS.get_cmdline_user_args().has("--bound")
	var guard:=setup("counter")
	var placed:=setup("trapper")
	if guard==null or placed==null:
		quit(1)
		return
	ck(R.fuse_visible(Vector2i(700,0),Vector2i(216,0)),"unoccluded line")
	ck(not R.fuse_visible(Vector2i(700,128),Vector2i(216,128)),"training screen actually occludes")
	ck(not R.fuse_visible(Vector2i(700,164),Vector2i(216,164)),"cover boundary inclusive")
	for timing in [0,28]:
		var f:=setup("trapper")
		var base:=setup("trapper")
		for i in timing:
			step(f)
			step(base)
		cast(f,"exposed_fuse",Vector2i.RIGHT)
		step(base)
		ck(f.s.energy==3 and f.log.has("fuse_laid"),"actual cast paid the manifest charge")
		release(f)
		step(base)
		var saw_y:=false
		for i in range(base.s.duel.tick,48):
			step(f)
			step(base)
			if f.s.duel.enemy_y>0: saw_y=true
		ck(saw_y==(timing==0),"early warmup sends enemy along a sideways route; late does not")
		ck(f.log.has("fuse_detour")==(timing==0) and f.log.has("fuse_broken")==(timing!=0),"visible warmup wins; warned-too-late is a paid failed cast")
		ck(f.s.duel.enemy_hp==base.s.duel.enemy_hp and (f.s.duel.warn_tick>base.s.duel.warn_tick if timing==0 else f.s.duel==base.s.duel),"no damage increase; wrong cast yields identical original enemy path")
		proof_replay(f)

	var straight:=setup("counter")
	wait_phase(straight,"warning")
	var same_zone:=C.hazard(straight.s.duel)
	cast(straight,"bind_plate",Vector2i.RIGHT)
	ck(straight.log.back()=="plate_miss" and straight.s.energy==4 and C.hazard(straight.s.duel)==same_zone,
		"frontal/windup cast costs charge, cannot cancel committed intent")
	proof_replay(straight)
	for use_turn in [false,true]:
		var a:=setup("counter")
		var b:=setup("counter")
		for trial in [a,b]:
			wait_phase(trial,"warning")
			for i in 7: step(trial,0,1)
			for i in 6: step(trial,1,0)
			wait_phase(trial,"recover")
		cast(a,"bind_plate",Vector2i.UP)
		step(b)
		ck(a.log.back()=="plate_bound" and a.s.energy==4 and a.s.duel.enemy_hp==12,"real recovery opens a flank, no damage")
		release(a)
		step(b)
		if use_turn:
			for i in 20:
				step(a,1,1)
				step(b,1,1)
		wait_phase(a,"approach")
		while b.s.duel.tick<a.s.duel.tick: step(b)
		var caught:=false
		for i in 9:
			step(a)
			step(b)
			if a.log.has("plate_turn"):
				caught=true
				break
		ck(caught==use_turn,"braced plate only triggers on a later changed bearing")
		if use_turn:
			ck(a.s.duel.enemy_x!=b.s.duel.enemy_x or a.s.duel.enemy_y!=b.s.duel.enemy_y,"future approach delayed at least one actual step")
			var frozen:=R._enemy(a.s.duel)
			for i in 9:
				step(a)
				ck(R._enemy(a.s.duel)==frozen,"turn holds an actual next approach step")
			step(a)
			ck(R._enemy(a.s.duel)!=frozen,"turn hold releases on the exact next movement tick")
		else:
			ck(a.s.duel==b.s.duel,"same paid ability provides no benefit on a straight pursuit")
		proof_replay(a)

	if bound:
		var menu:=Lab.instantiate()
		root.add_child(menu)
		menu.set_physics_process(false)
		for id in ["counter","trapper"]:
			menu.launch(id)
			pad(menu,JOY_BUTTON_START)
			pad(menu,JOY_BUTTON_DPAD_UP)
			for i in 3: pad(menu,JOY_BUTTON_A)
			var old_digest:String=menu.lock.digest()
			pad(menu,JOY_BUTTON_START)
			var want: String="bind_plate" if id=="counter" else "exposed_fuse"
			ck(menu.lock.skill_at(3)==want and old_digest!=menu.lock.digest(),"chosen through menu, new frozen scope")
			pad(menu,JOY_BUTTON_RIGHT_SHOULDER)
			ck(menu.advance() and menu.latest==("plate_miss" if id=="counter" else "fuse_laid"),"RB activates only after explicit menu confirm")
		menu.queue_free()
		await process_frame
	print("PLATE FUSE %s checks=%d failures=%d"%["BOUND" if bound else "ISOLATED",n,bad])
	quit(1 if bad else 0)
