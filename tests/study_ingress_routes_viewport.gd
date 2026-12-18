extends SceneTree
# Standalone scene path, genuine UI transitions, no profile directories or test dispatch to win.
const Room:=preload("res://training/ingress_split/routes.tscn")
const Core:=preload("res://core/combat/fixture_combat.gd")
const Rules:=preload("res://training/ingress_split/rules.gd")
# Reuse the previously reviewed policy instead of tuning a new input tape.
const ExistingTrapper:=preload("./study_ingress_trapper.gd")
const TRAP_EXPECTED:={
	"gallery:chute":[[9,48],[17,56],[35,119],6],
	"floodgate:axis":[[1,33],[9,41],[32,113],12],
}
const OFFERS:=[
	"b4475db2bf5b2e38016cca01d2083984627d33022efdc411ca4d944c96ca2555",
	"5b54f9d4064c6e139cabd2dd818a8df632251e55938ec7c349774f2ee332cf1b",
]
const EXPECTED:={
	"gallery:cover":[217,12,0,"victory","cover_stops_contact"],
	"gallery:axis":[240,12,12,"running","cover_stops_contact"],
	"floodgate:cover":[217,6,0,"victory","damage"],
	"floodgate:axis":[134,12,0,"victory","parry"],
}
var checks:=0
var failures:=0
var traces:={}
var trap_tapes:={}
var host:Node
var key_ui:=false

func _initialize()->void:
	call_deferred("_main")

func check(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)
	return ok

func tap(code:int)->void:
	for down:bool in [true,false]:
		var ev:=InputEventJoypadButton.new()
		ev.device=0
		ev.button_index=code
		ev.pressed=down
		root.push_input(ev,true)

func key(code:int)->void:
	for down:bool in [true,false]:
		var ev:=InputEventKey.new()
		ev.keycode=code
		ev.physical_keycode=code
		ev.pressed=down
		root.push_input(ev,true)

func axis(code:int,value:int)->void:
	var ev:=InputEventJoypadMotion.new()
	ev.device=0
	ev.axis=code
	ev.axis_value=value
	root.push_input(ev,true)

func settle()->void:
	await process_frame
	await process_frame

func pick(id:String)->bool:
	var b:Button=host.desk._buttons.get(id)
	if not check(is_instance_valid(b) and not b.disabled,"available real UI row "+id):return false
	host.desk._scroll.ensure_control_visible(b)
	b.grab_focus()
	if not check(root.gui_get_focus_owner()==b,"actual focus "+id):return false
	if key_ui:key(KEY_ENTER)
	else:tap(JOY_BUTTON_A)
	return true

func emit_frame(frame:Dictionary)->void:
	axis(JOY_AXIS_LEFT_X,frame.move_x)
	axis(JOY_AXIS_LEFT_Y,frame.move_y)
	axis(JOY_AXIS_RIGHT_X,frame.aim_x)
	axis(JOY_AXIS_RIGHT_Y,frame.aim_y)
	match frame.action_bits:
		Core.GUARD:tap(JOY_BUTTON_X)
		Core.LIGHT:tap(JOY_BUTTON_A)
		Core.DASH:tap(JOY_BUTTON_B)
		Core.PLACE:tap(JOY_BUTTON_Y)

func frame_for(state:Dictionary,policy:String)->Dictionary:
	# Same documented behavior as the older mechanics probe. Query only the
	# current visible telegraph and available Guard/follow-up, not future events.
	var t:int=state.tick+1
	var zone:=Core.hazard(state)
	var move_y:=-1 if policy=="cover" and t in [53,54,55] else 0
	var action:=0
	if policy=="cover" and t<=55:
		if t==55:action=Core.LIGHT
	elif not zone.is_empty() and state.phase=="warning" and t==zone.from_tick and Core.contains(zone,state.x,state.y) and state.guard_ready<=t:
		action=Core.GUARD
	elif state.riposte_until>t and state.light_ready<=t:
		action=Core.LIGHT
	# The initial aim is pinned across rooms; it is irrelevant to stock Guard.
	var aim:=Vector2i.RIGHT if t<=52 else Vector2i(signi(state.enemy_x-state.x),signi(state.enemy_y-state.y))
	return {"tick":t,"actor_id":Core.PLAYER,"move_x":0,"move_y":move_y,
		"aim_x":aim.x,"aim_y":aim.y,"action_bits":action}

func files(dir:String)->Array:
	var found:Array=[]
	var d:=DirAccess.open(dir)
	if d==null:return found
	for f:String in d.get_files():
		found.append(dir.path_join(f))
	for child:String in d.get_directories():
		if d.is_link(child):
			found.append(dir.path_join(child))
		else:
			found.append_array(files(dir.path_join(child)))
	found.sort()
	return found

func _mount(viewport_size:Vector2i)->void:
	root.size=viewport_size
	host=Room.instantiate()
	root.add_child(host)
	await settle()

func _menu()->bool:
	var original:Dictionary=host.session.view()
	if not check(original.phase=="hub" and original.owned.is_empty() and host.desk.find_child("TrainingScope",true,false)!=null
			and not host.desk._buttons.has("gear") and not host.desk._buttons.has("fan_practice")
			and host.session._root.is_empty() and not host.visual_effects._user_file,
			"scene starts with a new memory-only desk, no profile or preferences"):return false
	if not pick("visual_effects"):return false
	if not check(host.visual_effects.reduced and not host.visual_effects._saved and host.session.view()==original,
			"reduced effects toggles only the current view"):return false
	if not pick("visual_effects"):return false
	return check(not host.visual_effects.reduced and not host.visual_effects._saved and host.session.view()==original,
		"second visual toggle cannot mutate the session")

func _before_fight(room:String)->bool:
	if not pick("origin_counter") or not pick("launch"):return false
	await settle()
	var a:Button=host.desk._buttons.get("room_gallery")
	var b:Button=host.desk._buttons.get("room_floodgate")
	var s:Dictionary=host.session.view()
	var scroll:Rect2=host.desk._scroll.get_global_rect()
	if not check(is_instance_valid(a) and is_instance_valid(b) and s.phase=="choose" and s.node=="landing"
			and not host.desk._buttons.has("room_beacon") and host.desk.find_child("FirstRouteGuide",true,false)==null
			and scroll.encloses(a.get_global_rect()) and scroll.encloses(b.get_global_rect())
			and "столб-укрытие" in a.text and "сбоку" in a.text and "узкий коридор" in b.text and "парируй" in b.text,
			"both mechanically truthful directions visible before making a choice"):return false
	if not pick("room_"+room):return false
	var ticket:Dictionary=host.session.challenge_ticket()
	var foreign:=ticket.duplicate(true)
	foreign.node="floodgate" if room=="gallery" else "gallery"
	if not check(ticket.node==room and ticket.origin=="counter" and ticket.encounter=="fixture" and not ticket.has("combat_rules")
			and not host.session.resume_battle(foreign).ok and host.session._battle.is_empty(),
			"the named entrance controls the actual private arena; missing exact room token fails before any frame"):return false
	return pick("fight")

func _combat(room:String,policy:String)->bool:
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel),"Fight mounts a real playable arena"):return false
	duel.set_physics_process(false)
	await settle()
	var baseline:=Core.initial_state("counter")
	if not check(duel.snapshot==baseline and host.session._battle.state==baseline and duel.arena.room==room,
			"same fixture t0 starting state and bound room in both presenter and private authority"):return false
	var boundaries:Array=duel.arena.art_commands().filter(func(op:Dictionary)->bool:return op.has("private_boundary"))
	if not check(boundaries.size()==(1 if room=="gallery" else 2),"drawn world obstacle matches selected private rule geometry"):return false
	var replay:Dictionary=baseline.duplicate(true)
	var final:Dictionary={}
	var accepted:Array=[]
	var readout:=""
	var counters:=0
	var gate_zone:={}
	for t:int in range(1,241):
		var expected:=frame_for(duel.snapshot,policy)
		if t==52:
			var shown:Dictionary=duel.arena.threat_view()
			gate_zone=Core.hazard(duel.snapshot)
			if not check(not shown.is_empty() and shown.zone==gate_zone and gate_zone.from_tick==52 and gate_zone.until_tick==55,
					"same stock incoming t52 warning is drawn before any action"):return false
		emit_frame(expected)
		if not check(duel.advance_seconds(duel.DT)==1,"one real viewport tick "+str(t)):return false
		if not check(duel.last_frame==expected,"actual accepted input "+str(t)+" got "+str(duel.last_frame)+" expected "+str(expected)):return false
		accepted.append(duel.last_frame.duplicate(true))
		var interpreted:=Rules.advance(room,replay,accepted.back())
		if not check(interpreted.ok and interpreted.state==duel.snapshot and interpreted.events==duel.last_events,
				"detached authoritative replay matches actual state/events "+str(t)):return false
		replay=interpreted.state
		final=duel.snapshot.duplicate(true)
		if final.outcome=="running" and not check(host.session._battle.state==final and host.session._battle.frames.back()==accepted.back(),
				"real Host captures the same frame and state "+str(t)):return false
		for e:Dictionary in interpreted.events:
			if e.kind=="damage" and e.skill_id=="riposte":counters+=1
			if t==52 and e.kind in ["cover_stops_contact","damage","parry"]:readout=e.kind
		if final.outcome!="running":break
	var row:Array=[final.tick,final.hp,final.enemy_hp,final.outcome,readout]
	traces[room+":"+policy]={"outcome":row,"zone":gate_zone,"prefix":accepted.slice(0,52),"first_counters_total":counters}
	print("INGRESS ROUTES LANE ",room," ",policy," state=",row," counters=",counters)
	if not check(row==EXPECTED[room+":"+policy],"pre-registered tactical contrast "+room+":"+policy):return false
	if final.outcome=="running":
		return check(host.last_submission.is_empty() and host.session.view().phase=="battle" and not host.session.is_complete()
				and not host.desk._buttons.has("room_beacon") and counters==0,
				"t240 gallery hold is an unfinished fight, not draw or a free route")
	return check(host.last_submission.get("ok",false) and host.session.view().last_battle=="victory" and counters>=1,
		"actual arena submits a winning full replay and really deals counter damage")

func _beacon_and_reset()->bool:
	if not pick("room_beacon"):return false
	var offers:Dictionary=host.session.view()
	var actual:Array=offers.offers.map(func(item:Dictionary)->String:return item.instance_id)
	if not check(offers.phase=="offer" and actual==OFFERS and not host.session.is_complete(),
			"identical two original Beacon offers after real victory"):return false
	if not pick("item_"+actual[0]):return false
	if not check(host.session.view()==offers,"opening the real confirmation does not claim"):return false
	if not pick("accept"):return false
	var sealed:Dictionary=host.session.view()
	if not check(host.session.is_complete() and sealed.owned.size()==1 and sealed.owned.has(actual[0])
			and not host.desk._buttons.has("room_lift") and not host.desk._buttons.has("room_breach")
			and host.desk.find_child("IngressComplete",true,false)!=null,
			"one in-memory claim, no remaining route in this exercise"):return false
	var repeat:Dictionary=host.session.dispatch({"kind":"secure","run_id":sealed.run_id,"node":"beacon","choice":actual[0]})
	if not check(not repeat.ok and host.session.view()==sealed,"duplicate reward access does not mutate exercise"):return false
	if not pick("ingress_again"):return false
	var clean:Dictionary=host.session.view()
	return check(clean.phase=="hub" and clean.owned.is_empty() and clean.receipts.is_empty()
			and host.session._root.is_empty() and host.last_submission.is_empty(),
			"visible retry replaces rather than reopens settled memory session")

func _trapper_controls(room:String)->bool:
	key_ui=false
	await _mount(Vector2i(1280,720))
	if not pick("origin_trapper") or not pick("launch"):return false
	await settle()
	var b:Button=host.desk._buttons.get("room_"+room)
	if not check(is_instance_valid(b) and ("мину сбоку" if room=="gallery" else "мину на оси") in b.text,
			"exact selected role sees legal mine guidance"):return false
	if not pick("room_"+room) or not pick("fight"):return false
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel),"actual Trapper Fight"):return false
	duel.set_physics_process(false)
	await settle()
	var gallery:=room=="gallery"
	axis(JOY_AXIS_RIGHT_X,1 if gallery else 0)
	axis(JOY_AXIS_RIGHT_Y,0 if gallery else -1)
	tap(JOY_BUTTON_Y)
	if not check(duel.advance_seconds(duel.DT)==1 and duel.last_frame.action_bits==Core.PLACE
			and duel.snapshot.mine_placed==-1 and duel.snapshot.mine_ready==1
			and duel.last_events.any(func(e:Dictionary)->bool:return e.kind=="mine_blocked"),
			"physical Y denied by actual obstacle without spending on the wrong side"):return false
	if not check(duel.advance_seconds(duel.DT)==1,"actual neutral after denied Trapper input"):return false
	axis(JOY_AXIS_RIGHT_X,0 if gallery else 1)
	axis(JOY_AXIS_RIGHT_Y,-1 if gallery else 0)
	tap(JOY_BUTTON_Y)
	return check(duel.advance_seconds(duel.DT)==1 and duel.snapshot.mine_placed==3
		and host.session._battle.state==duel.snapshot and duel.last_events.any(func(e:Dictionary)->bool:return e.kind=="place"),
		"same physical button accepts the correctly aimed mine through the scene")

func _trapper_policy(room:String,mode:String)->bool:
	key_ui=false
	await _mount(Vector2i(1280,720))
	if not pick("origin_trapper") or not pick("launch"):return false
	await settle()
	var a:Button=host.desk._buttons.get("room_gallery")
	var b:Button=host.desk._buttons.get("room_floodgate")
	var scroll:Rect2=host.desk._scroll.get_global_rect()
	if not check(is_instance_valid(a) and is_instance_valid(b) and scroll.encloses(a.get_global_rect())
			and scroll.encloses(b.get_global_rect()) and "мину сбоку" in a.text and "мину на оси" in b.text,
			"Trapper sees both truthful instructions before choosing a doorway"):return false
	if not pick("room_"+room):return false
	var ticket:Dictionary=host.session.challenge_ticket()
	if not check(ticket.node==room and ticket.origin=="trapper" and ticket.encounter=="fixture"
			and not ticket.has("combat_rules") and not ticket.has("ward_study"),
			"naked T0 Trapper gets a real room ticket without gear rules"):return false
	if not pick("fight"):return false
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel),"actual standalone Trapper Fight "+room):return false
	duel.set_physics_process(false)
	await settle()
	var initial:=Core.initial_state("trapper")
	var replay:=initial.duplicate(true)
	var final:=initial.duplicate(true)
	var accepted:Array=[]
	var placed:Array=[]
	var blocked:Array=[]
	var armed:Array=[]
	var hits:Array=[]
	var hint:=duel.find_child("PrivateMinePlacementHint",true,false) as Label
	if not check(duel.snapshot==initial and host.session._battle.state==initial and duel.arena.room==room and hint!=null,
			"same pristine t0 in scene, authority and independent replay with real mine hint"):return false
	for t:int in range(1,241):
		var before:=final
		var expected:=ExistingTrapper.policy(before,mode)
		# Distinct down/up after a neutral frame; holding a denied placement
		# is deliberately not another press.
		if expected.action_bits==Core.PLACE and before.prev_action==Core.PLACE:expected.action_bits=0
		emit_frame(expected)
		if not check(duel.advance_seconds(duel.DT)==1 and duel.last_frame==expected,
				"Trapper viewport accepts exact policy frame "+str(t)):return false
		accepted.append(duel.last_frame.duplicate(true))
		var interpreted:=Rules.advance(room,replay,accepted.back())
		if not check(interpreted.ok and interpreted.state==duel.snapshot and interpreted.events==duel.last_events,
				"independent replay of accepted Trapper state and events "+str(t)):return false
		replay=interpreted.state
		final=duel.snapshot.duplicate(true)
		if t==1 and not check(hint.is_visible_in_tree() and hint.text==("Столб блокирует мину." if room=="gallery" else "Мина только между рельсами."),
				"room-specific HUD caveat survives the first accepted frame"):return false
		if final.outcome=="running" and not check(host.session._battle.state==final and host.session._battle.frames.back()==accepted.back(),
				"RAM authority has same accepted Trapper state "+str(t)):return false
		for e:Dictionary in interpreted.events:
			if e.kind=="place" and e.skill_id=="mine":
				placed.append(t)
				if not check(final.mine_ready==t+24 and final.mine_placed==t,
						"legal placement consumes ordinary cooldown"):return false
			elif e.kind=="mine_blocked":
				blocked.append(t)
				if not check(final.mine_ready==before.mine_ready and final.mine_placed==-1,
						"blocked geometry has no placement or cost"):return false
			elif e.kind=="armed" and e.skill_id=="mine":
				armed.append(t)
			elif e.kind=="damage" and e.skill_id=="mine":
				hits.append(t)
				var mine:=Vector2i(before.mine_x,before.mine_y)
				var old_enemy:=Vector2i(before.enemy_x,before.enemy_y)
				var new_enemy:=Vector2i(final.enemy_x,final.enemy_y)
				if not check(t>before.mine_placed+Core.MINE_ARM and e.source==Core.MINE and e.target==Core.ENEMY
						and e.amount==6 and before.enemy_hp-final.enemy_hp==6 and final.mine_placed==-1
						and not (Rules.mine_contact(room,mine,old_enemy) and Core._mine_contains(before,old_enemy.x,old_enemy.y))
						and Rules.mine_contact(room,mine,new_enemy) and Core._mine_contains(before,new_enemy.x,new_enemy.y),
						"armed trap consumes itself upon true geometric entry and deals stock 6"):return false
		if final.outcome!="running":break
	print("INGRESS TRAPPER LANE ",room," ",mode," final=", [final.tick,final.outcome,final.hp,final.enemy_hp],
		" placed=",placed," armed=",armed," hits=",hits," blocked=",blocked.size())
	var tag:=room+":"+mode
	if TRAP_EXPECTED.has(tag):
		if not check([placed,armed,hits,final.hp]==TRAP_EXPECTED[tag] and final.outcome=="victory" and final.tick==hits.back()
				and final.enemy_hp==0 and host.last_submission.get("ok",false) and host.session.view().last_battle=="victory",
				"actual Trapper terminal has both registered real mine hits and opens Beacon"):return false
		trap_tapes[room]=accepted
		return await _beacon_and_reset()
	var stuck:Dictionary=host.session.view()
	if not check(final.tick==240 and final.outcome=="running" and final.enemy_hp==12 and placed.is_empty() and armed.is_empty()
			and hits.is_empty() and not blocked.is_empty() and stuck.phase=="battle" and host.last_submission.is_empty()
			and not host.desk._buttons.has("room_beacon"),
			"the other room's policy fails for a physical reason; unfinished is not a draw"):return false
	var wrong:Dictionary=host.session.dispatch({"kind":"battle","run_id":ticket.run_id,"node":ticket.node,
		"challenge":ticket.challenge,"frames":accepted})
	return check(wrong.get("error")=="private_ingress_incomplete" and host.session.view()==stuck,
		"same exact accepted nonterminal prefix cannot settle or open Beacon")

func _cross_trapper_tapes()->bool:
	for source:String in ["gallery","floodgate"]:
		var other:="floodgate" if source=="gallery" else "gallery"
		var state:=Core.initial_state("trapper")
		var hits:int=0
		var tape:Array=trap_tapes[source]
		for f:Dictionary in tape:
			if state.outcome!="running":break
			var step:=Rules.advance(other,state,f)
			if not check(step.ok,"unchanged successful tape remains a legal input in the other room"):return false
			state=step.state
			for e:Dictionary in step.events:
				if e.kind=="damage" and e.skill_id=="mine":hits+=1
		print("INGRESS TRAPPER EXACT CROSS ",source,"->",other," examined=",state.tick,
			" of ",tape.size()," outcome=",state.outcome," hp=",state.hp," enemy=",state.enemy_hp," hits=",hits)
		if not check(state.outcome!="victory" and state.enemy_hp==12 and hits==0,
				"frame-identical winning replay cannot transfer success to the other physical geometry"):return false
	return true

func _main()->void:
	var scope:=OS.get_environment("ARPG_INGRESS_ROUTES_ROOT").simplify_path()
	var data:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	if OS.get_name()!="Linux" or not scope.is_absolute_path() or not scope.get_file().begins_with("arpg-ingress-routes.") \
			or data!=scope.path_join("data") or not user.begins_with(data+"/") or not DirAccess.dir_exists_absolute(data):
		quit(2)
		return
	var before:=files(user)
	root.content_scale_size=Vector2i.ZERO
	for room:String in ["gallery","floodgate"]:
		for policy:String in ["cover","axis"]:
			key_ui=policy=="cover"
			await _mount(Vector2i(800,600) if key_ui else Vector2i(1280,720))
			if not await _menu() or not await _before_fight(room) or not await _combat(room,policy):
				host.free()
				quit(1)
				return
			if traces[room+":"+policy].outcome[3]=="victory" and not await _beacon_and_reset():
				host.free()
				quit(1)
				return
			host.free()
	if not check(traces["gallery:cover"].zone==traces["floodgate:cover"].zone
			and traces["gallery:axis"].zone==traces["floodgate:axis"].zone
			and traces["gallery:cover"].prefix==traces["floodgate:cover"].prefix
			and traces["gallery:axis"].prefix==traces["floodgate:axis"].prefix,
			"compared rooms have exactly the same accepted input prefix and the same warning through t52"):
		quit(1)
		return
	for room:String in ["gallery","floodgate"]:
		var ok:=await _trapper_controls(room)
		host.free()
		if not ok:
			quit(1)
			return
	for room:String in ["gallery","floodgate"]:
		for mode:String in ["axis","chute"]:
			var ok:=await _trapper_policy(room,mode)
			host.free()
			if not ok:
				quit(1)
				return
	if not _cross_trapper_tapes():
		quit(1)
		return
	var no_files:bool=before.is_empty() and files(user)==before and files(scope.path_join("config")).is_empty()
	check(no_files,"no user profile or config files created by the exercise")
	check(ProjectSettings.get_setting("application/run/main_scene")=="res://main.tscn","standalone scene is not the campaign startup")
	print("INGRESS ROUTES VIEWPORT checks=",checks," failures=",failures," lanes=",traces.size(),
		" same_beacon=true replay=true no_files=",str(no_files))
	print("INGRESS TRAPPER TERMINALS doors=",trap_tapes.size(),
		" paired_controls=2 exact_cross=2 same_beacon=true replay=true no_files=",str(no_files))
	quit(int(failures!=0))
