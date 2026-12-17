extends SceneTree
const Host:=preload("res://training/expedition_v2_route/manual_route.tscn")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var host
var arena
var checked:=0
var failures:=0

func _initialize()->void: call_deferred("_run")
func check(ok:bool,why:String)->void:
	checked+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	root.push_input(e,true)
func pad(code:JoyButton,down:bool,device:=0)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=code
	e.pressed=down
	e.device=device
	root.push_input(e,true)
func axis(which:JoyAxis,n:int)->void:
	var e:=InputEventJoypadMotion.new()
	e.axis=which
	e.axis_value=n
	root.push_input(e,true)
func choose(id:String,pad_ui:bool=false)->bool:
	if not host._buttons.has(id):
		check(false,"missing choice: "+id)
		return false
	host._buttons[id].grab_focus()
	for down in [true,false]:
		if pad_ui: pad(JOY_BUTTON_A,down)
		else: key(KEY_ENTER,down)
	return true
func taps(pad_input:bool,code:Key,b:JoyButton)->void:
	for down in [true,false]:
		if pad_input: pad(b,down)
		else: key(code,down)
func step()->bool:
	return host._manual.advance_seconds(1.0/C.HZ)==1

func fit(dims:Vector2i)->void:
	root.content_scale_size=Vector2i.ZERO
	root.size=dims
	await process_frame
	await process_frame
	var frame:=Rect2(Vector2.ZERO,Vector2(dims))
	for item in host._buttons.values(): check(frame.encloses(item.get_global_rect()),"visible actual route choice "+item.text)

func base_battle(origin:String)->bool:
	var run=host._manual
	var until:int=run._state.boss.tick+300
	var pad_input:=origin=="trapper"
	taps(pad_input,KEY_Q,JOY_BUTTON_RIGHT_SHOULDER)
	check(step() and run._state.pressed==0 and run._state.boss.tick==1 and run._error.is_empty(),
		"boss special is not available before boss; same room still runs")
	while run._state.boss.outcome=="running" and run._state.boss.tick<until:
		var s:Dictionary=run._state.boss
		var t:int=s.tick+1
		if not pad_input and s.phase=="warning" and t==C.hazard(s).from_tick:
			taps(false,KEY_E,JOY_BUTTON_Y)
		elif not pad_input and t<s.riposte_until and run._state.pressed==0:
			taps(false,KEY_F,JOY_BUTTON_A)
		elif pad_input and s.phase=="approach" and s.mine_placed<0 and s.enemy_x>500 and t>=s.mine_ready:
			taps(true,KEY_E,JOY_BUTTON_Y)
		if not step(): break
		if not pad_input and t==54: base_riposte(s,run)
	check(run._state.boss.outcome=="victory","physical inputs win the actual room as "+origin)
	return run._state.boss.outcome=="victory"

func base_riposte(before:Dictionary,run:Control)->void:
	var accepted:Dictionary=run._state.boss
	var a=run._arena.animator
	check(accepted.tick==54 and before.enemy_hp==12 and accepted.enemy_hp==6 and run._boss.value==6,
		"actual Viewport riposte at t54 updates ordinary room HP and HUD by six")
	check(a.swing_at==54 and a.frame(accepted,false)=="attack" and a.hit_at.get(C.ENEMY)==54
		and a.impacts.size()==1 and a.impacts[0].key=="hit" and a.impacts[0].tick==54,
		"actor swing and one real impact derive from accepted base events")
	var drew:Array=run._arena.art_commands().filter(func(op): return op.type=="sprite")
	check(drew.any(func(op): return op.key=="guardian_attack") and drew.any(func(op): return op.key=="hit_0"),
		"actual canvas commands draw the accepted actor pose and impact")
	var head:String=host._trial.view().route_head
	var tape:PackedByteArray=host._trial._cursor.raw.duplicate()
	run._sync([])
	check(a.impacts.size()==1 and host._trial.view().route_head==head and host._trial._cursor.raw==tape,
		"HUD redraw neither repeats impact nor changes the authority")

func terminal_confirm_a()->void:
	var t=host._trial
	var before:Dictionary=t.view()
	check(host._manual._exit.has_focus(),"real terminal «К маршруту» owns focus")
	pad(JOY_BUTTON_A,true,55)
	pad(JOY_BUTTON_A,true,55)
	pad(JOY_BUTTON_A,false,56)
	check(t.view()==before and host._manual.is_visible_in_tree(),"terminal waits for matching release without double start")
	pad(JOY_BUTTON_A,false,55)
	var after:Dictionary=t.view()
	var stamp:int=host._marker
	check(after.phase!="battle" and after.receipt.outcome=="victory" and not host._manual.is_visible_in_tree(),
		"fresh terminal A confirms exactly one verified result even without ui_accept mapping")
	pad(JOY_BUTTON_A,false,55)
	check(t.view()==after and stamp==host._marker,"duplicate release neither re-closes nor activates new menu")

func boss_battle(origin:String)->bool:
	# Previously pinned independent tape, exercised here via the actual gamepad
	# translation rather than feeding its bytes to the host or stream directly.
	var file:="debt" if origin=="counter" else "thread"
	var path:String=get_script().resource_path.get_base_dir().path_join("fixtures/staged_route/"+file+".hex")
	var data:=FileAccess.get_file_as_string(path).strip_edges().hex_decode()
	var run=host._manual
	var mismatched:=""
	var special_seen:=false
	for offset in range(0,data.size(),V.WIDTH):
		var b:=data.slice(offset,offset+V.WIDTH)
		var xyz:int=b[4]
		@warning_ignore("integer_division")
		var values:=[xyz%3-1,(xyz/3)%3-1,(xyz/9)%3-1,(xyz/27)%3-1]
		axis(JOY_AXIS_LEFT_X,values[0])
		axis(JOY_AXIS_LEFT_Y,values[1])
		axis(JOY_AXIS_RIGHT_X,values[2])
		axis(JOY_AXIS_RIGHT_Y,values[3])
		if b[6] in [V.PRESS,V.RELEASE]:
			var button:JoyButton={1:JOY_BUTTON_A,2:JOY_BUTTON_B,4:JOY_BUTTON_Y,6:JOY_BUTTON_RIGHT_SHOULDER}[b[5]]
			pad(button,b[6]==V.PRESS)
		if not step():
			mismatched="advance "+str(float(offset)/V.WIDTH+1)+" "+run._error
			break
		if ("debt_spent" if origin=="counter" else "thread_recalled") in run._effects: special_seen=true
		if host._trial._cursor.last!=b:
			mismatched="wire "+str(float(offset)/V.WIDTH+1)+": "+host._trial._cursor.last.hex_encode()+" != "+b.hex_encode()
			break
	check(mismatched.is_empty() and not data.is_empty(),"accepted boss capture reproduces every pinned byte: "+mismatched)
	check(special_seen,"HUD receives only confirmed boss ability effect")
	check(run._state.boss.outcome=="victory","same reused manual arena wins actual boss")
	for code in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_Y,JOY_BUTTON_RIGHT_SHOULDER]: pad(code,false)
	return run._state.boss.outcome=="victory"

func path_for(origin:String)->void:
	var pad_ui:=origin=="trapper"
	if not choose(origin,pad_ui): return
	if host._trial==null:
		check(false,"no opt-in route started")
		return
	var landing:Dictionary=host._trial.view()
	check(landing.node=="landing" and landing.phase=="choose" and landing.next.size()==2,"real landing lists the two generated edges")
	check(not host._manual.is_visible_in_tree() and host._trial.enter(landing.route_head,"breach").error=="route_edge",
		"there is no hidden auto-start or shortcut into boss")
	var entered:String=landing.next[int(pad_ui)].id
	if not choose(entered,pad_ui): return
	var scope:Dictionary=host._trial.view().scope
	check(host._manual._arena==arena and host._manual.is_visible_in_tree() and scope.encounter=="fixture",
		"entry uses existing manual arena and authoritative ordinary fixture")
	var projection:Dictionary=host._trial.present_battle(scope)
	projection.stage.boss.hp=0
	check(not projection.has("lock") and not projection.has("raw") and host._trial.present_battle(scope).stage.boss.hp==12,
		"detached UI projection contains no art mutation path, lock or tape")
	var fake:=scope.duplicate(true)
	fake["outcome"]="victory"
	check(host._trial.accept_controls(fake,projection.head,{}).error=="wrong_attempt"
		and host._trial.view().phase=="battle","no result can be submitted before a real terminal")
	await process_frame
	await process_frame
	if not base_battle(origin): return
	check(host._trial.view().phase=="battle" and host._manual._tape.is_empty(),
		"terminal room is not closed by UI, and UI owns no duplicate recording")
	if pad_ui: terminal_confirm_a()
	else: taps(false,KEY_ESCAPE,JOY_BUTTON_START)
	check(host._trial.view().receipt.outcome=="victory" and not host._manual.is_visible_in_tree()
		and root.gui_get_focus_owner()==host._buttons["beacon"],"trusted terminal close returns focus to real next path")
	if not choose("beacon",pad_ui): return
	check(host._trial.view().phase=="beacon_no_rewards" and host._buttons.has("leave"),"explicit Beacon remains reward-free")
	check(not host._trial.view().has("owned") and not host._trial.view().has("rewards"),"no economy representation")
	if not choose("leave",pad_ui): return
	if host._buttons.has("spillway"):
		if not choose("spillway",pad_ui) or not base_battle(origin): return
		taps(pad_ui,KEY_ESCAPE,JOY_BUTTON_START)
	if not choose("breach",pad_ui): return
	scope=host._trial.view().scope
	check(scope.encounter=="quarry_boss" and host._manual._arena==arena and scope.slots[3]==("return_thread" if pad_ui else "stone_debt"),
		"boss uses same instance, now with accepted role skill")
	if not boss_battle(origin): return
	taps(pad_ui,KEY_ESCAPE,JOY_BUTTON_START)
	check(host._trial.view().phase=="victory_no_rewards" and host._trial.view().receipt.outcome=="victory",
		"real boss settlement ends only the practice route ("+str(host._trial.view().phase)+" "+host._manual._error+")")
	check(choose("end",pad_ui) and host._trial==null and host._manual._tape.is_empty(),"exit forgets in-memory attempt")
	print("MANUAL MEMORY ROUTE origin=%s entry=%s true boss victory"%[origin,entered])

func refused_paths()->void:
	if not choose("counter"): return
	var t=host._trial
	var b:Dictionary=t.view()
	if not choose(b.next[0].id): return
	var current:Dictionary=t.view()
	var a:Dictionary=t.present_battle(current.scope)
	taps(false,KEY_ESCAPE,JOY_BUTTON_START)
	check(host._manual._paused and not step() and t.present_battle(current.scope)==a,"pause neither advances nor restarts an authority stream")
	taps(false,KEY_ESCAPE,JOY_BUTTON_START)
	check(t.accept_controls(current.scope,"stale",{}).error=="frontier_conflict","stale display input cannot advance the held frontier")
	for i in range(250):
		if host._manual._state.boss.outcome!="running" or not step(): break
	check(host._manual._state.boss.outcome=="death","actual ordinary battle can be lost")
	taps(false,KEY_ESCAPE,JOY_BUTTON_START)
	check(t.view().phase=="dead_no_rewards" and not host._buttons.has("beacon"),"death cannot enter Beacon or boss")
	if not choose("end") or not choose("trapper"): return
	t=host._trial
	if not choose(t.view().next[0].id): return
	host._manual._exit.grab_focus()
	taps(false,KEY_ENTER,JOY_BUTTON_A)
	check(host._trial==null and not host._manual.is_visible_in_tree() and t.view().receipt.is_empty(),
		"explicit abort does not mint any terminal receipt or retain a UI route")

func held_a_before_abort()->void:
	if not choose("counter"): return
	var first:String=host._trial.view().next[0].id
	if not choose(first): return
	pad(JOY_BUTTON_A,true,55)
	check(step() and host._manual._state.pressed==V.SHARED_LIGHT,"gameplay A held at time of abort")
	host._manual._exit.grab_focus()
	taps(false,KEY_ENTER,JOY_BUTTON_A)
	check(host._trial==null and host._manual.route_pad_accept_blocked(55),"abort keeps only hardware latch in returned menu")
	host._buttons.trapper.grab_focus()
	pad(JOY_BUTTON_A,false,56)
	pad(JOY_BUTTON_A,true,55)
	pad(JOY_BUTTON_A,true,55)
	pad(JOY_BUTTON_A,false,55)
	check(host._trial==null and not host._manual.route_pad_accept_blocked(55),
		"unmatched release and duplicate down never arm a menu choice; matching release only unlatches")
	pad(JOY_BUTTON_A,true,55)
	pad(JOY_BUTTON_A,false,55)
	check(host._trial!=null and host._trial.view().node=="landing","exactly one fresh down/up chooses origin afterward")
	if host._trial==null: return
	# A menu A press can also be interrupted by a separate keyboard choice.
	var next:String=host._trial.view().next[0].id
	host._buttons[next].grab_focus()
	pad(JOY_BUTTON_A,true,55)
	taps(false,KEY_ENTER,JOY_BUTTON_A)
	pad(JOY_BUTTON_A,true,55)
	check(step() and host._manual._state.pressed==0,"held menu A cannot attack on a keyboard entrance")
	pad(JOY_BUTTON_A,false,55)
	pad(JOY_BUTTON_A,true,55)
	check(step() and host._manual._state.pressed==V.SHARED_LIGHT,"matching release in battle rearms shared light")
	pad(JOY_BUTTON_A,false,55)
	host._manual._exit.grab_focus()
	taps(false,KEY_ENTER,JOY_BUTTON_A)

func _run()->void:
	host=Host.instantiate()
	root.add_child(host)
	host._manual.set_physics_process(false)
	arena=host._manual._arena
	await fit(Vector2i(800,600))
	await path_for("trapper")
	await fit(Vector2i(960,640))
	await path_for("counter")
	refused_paths()
	held_a_before_abort()
	print("MANUAL MEMORY ROUTE checks=%d failures=%d"%[checked,failures])
	quit(1 if failures else 0)
