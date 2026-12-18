extends "./study_ingress_mechanics_probe.gd"
const Rule:=preload("res://training/ingress_split/rules.gd")
const Footprint:=preload("res://art/quarry/footprint.gd")
const BaseHost:=preload("res://ui/expedition_host/host.gd")
const A:=preload("res://core/expedition/authority.gd")
var n:=0
var bad:=0
var path:=""
var extra:Dictionary={}

func yes(pass_:bool,what:String)->bool:
	n+=1
	if not pass_:
		bad+=1
		printerr("FAIL ",what)
	return pass_

func ev(events:Array,kind:String,skill:="",amount:=-1)->bool:
	return events.any(func(e:Dictionary)->bool:
		return e.kind==kind and (skill.is_empty() or e.skill_id==skill) and (amount==-1 or e.amount==amount))

func tape(t:int,op:=0)->Dictionary:
	return {"tick":t,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":op}

func _start(room:String)->bool:
	host=Trial.new()
	host.data_dir_override=path.path_join("no_writer_canary")
	root.add_child(host)
	await process_frame
	if not pick("origin_counter") or not pick("launch") or not pick("room_"+room) or not pick("fight"):
		return false
	if not is_instance_valid(host.active_duel):return false
	host.active_duel.set_physics_process(false)
	await process_frame # Real Arena layout; never "no marker" from a 0x0 canvas.
	var ticket:Dictionary=host.session.challenge_ticket()
	var foreign:=ticket.duplicate()
	foreign.node="gantry"
	var false_frame:=tape(1)
	false_frame.aim_x=1.0
	return yes(ticket.origin=="counter" and ticket.encounter=="fixture" and host.session.view().seed==5 \
		and host.session.view().loadout.equipped.is_empty() and host.session._root.is_empty() \
		and not host.session.record_battle_frame(tape(1),foreign).ok \
		and not host.session.record_battle_frame(false_frame,ticket).ok \
		and not host.session.record_battle_frame(tape(1,C.LIGHT|C.DASH),ticket).ok \
		and host.session._battle.frames.is_empty() and host.active_duel.snapshot.tick==0,
		"exact real private start; forged room, wrongly typed and combined inputs append no frames")

func step()->bool:
	var duel:Control=host.active_duel
	return is_instance_valid(duel) and duel.advance_seconds(duel.DT)==1

func _tagged_rim_check(duel:Control)->bool:
	var arena:Control=duel.arena
	var danger:Dictionary=arena.threat_view()
	var outline:PackedVector2Array=danger.outline.duplicate()
	outline.remove_at(outline.size()-1)
	var top:Array=Footprint.commands(outline,Footprint.Phase.ACTIVE).slice(1,3)
	var before:Dictionary={}
	for reduced:bool in [false,true]:
		arena.set_reduced_effects(reduced)
		var ops:Array=arena.art_commands()
		if not yes(ops.slice(ops.size()-top.size())==top,"physical danger rim stays at the end of actual qualifying draw stack"):return false
		var count:=0
		var intersections:=0
		for k:int in range(ops.size()):
			var op:Dictionary=ops[k]
			if op.get("private_motion")!="dash_slide":continue
			count+=1
			if k>=ops.size()-top.size():return false
			var mid:Vector2=(op.points[0]+op.points[1])/2.0
			for signal_op:Dictionary in top:
				if signal_op.color.a!=1.0:continue
				var rim:PackedVector2Array=signal_op.points
				for i:int in range(rim.size()-1):
					var on:=Geometry2D.get_closest_point_to_segment(mid,rim[i],rim[i+1])
					if on.distance_to(mid)<float(signal_op.width)*0.5:
						intersections+=1
						break
		if not yes(count==2 and intersections>=2,"both real amber stroke centers have a nonempty opaque rim overlap"):return false
		var facts:={"actor":duel.snapshot.duplicate(true),"intersections":intersections,"rim_count":top.size()}
		if reduced and not yes(facts==before,"reduced mode keeps exactly the contact and top rim"):return false
		before=facts
	arena.set_reduced_effects(false)
	extra["ordered_rim"]={"same":true,"overlaps":before.intersections,"opaque_ops":before.rim_count}
	return yes("правый стик" in duel.instruction.text and "Рельсы: рывок без смещения не защищает." in duel.instruction.text,
		"room note remains visible after the real HUD sync and does not replace ordinary controls")

func _contact(room:String,reverse:bool,dash:bool)->bool:
	if not await _start(room):return false
	var duel:Control=host.active_duel
	var a:Dictionary={}
	for i:int in range(1,56):
		if i==52:
			axis(JOY_AXIS_RIGHT_X,-1 if reverse else 1)
			if dash:
				axis(JOY_AXIS_RIGHT_Y,-1)
				button(JOY_BUTTON_B)
			else:button(JOY_BUTTON_X)
		if i==53 and not dash:button(JOY_BUTTON_A)
		if not step():return false
		if i==52 and dash and not _tagged_rim_check(duel):return false
		if i in [51,52,53,54,55]:
			a[str(i)]={"state":duel.snapshot.duplicate(true),"events":duel.last_events.duplicate(true)}
	var t52:Dictionary=a["52"]
	var t53:Dictionary=a["53"]
	var title:=room+("_dash_diagonal" if dash else ("_reverse" if reverse else "_forward"))
	extra[title]=a
	if room=="gallery":
		if not yes(t52.state.hp==12 and t52.state.strike_spent and t52.state.riposte_until==0 \
			and ev(t52.events,"cover_stops_contact","sentinel_slam",0) and not ev(t52.events,"parry","guard") \
			and ev(t53.events,"miss","light",0) and t53.state.enemy_hp==12 and t53.state.enemy_x<=C.MELEE_REACH,
			"same real enemy shot spent on cover; near enough and correctly aimed Light cannot hit in opposite LOS"):
			return false
	elif dash:
		if not yes(t52.state.x==65 and t52.state.y==-48 and t52.state.hp==12 and t52.state.dash_ready==77 \
			and t52.state.dash_until==55 and ev(t52.events,"dash_slide") and ev(t52.events,"evade","dash") and t53.state.x==130 and a["54"].state.x==195,
			"diagonal Dash slides along the rail and preserves only normal accepted travel"):
			return false
	else:
		if not yes(ev(t52.events,"parry","guard") and t52.state.hp==12 and t52.state.riposte_until==61 \
			and (ev(t53.events,"miss","light",0) if reverse else ev(t53.events,"damage","riposte",6)),
			"actual open lane Guard is not directional; facing controls hit versus miss on the separate follow-up"):
			return false
		if reverse and not yes(t53.state.enemy_hp==12 and t53.state.riposte_until==61,
			"reversed follow-up does not consume successful parry as fake damage"):return false
	host.free()
	return true

func _sweeps()->bool:
	for a:Vector2i in [Vector2i(0,0),Vector2i(0,24),Vector2i(0,25),Vector2i(49,-70),Vector2i(72,0)]:
		for b:Vector2i in [Vector2i(144,0),Vector2i(144,24),Vector2i(144,25),Vector2i(90,60)]:
			if not yes(Rule.clear_ray("gallery",a,b)==Rule.clear_ray("gallery",b,a),
				"swept disk is symmetric (also inclusive tangent)"):return false
	if not yes(not Rule.clear_ray("gallery",Vector2i(0,24),Vector2i(144,24)) \
		and Rule.clear_ray("gallery",Vector2i(0,25),Vector2i(144,25)) \
		and not Rule.can_move("gallery",Vector2i(24,0),Vector2i(116,0)) \
		and not Rule.can_move("gallery",Vector2i(116,0),Vector2i(24,0)) \
		and Rule.can_move("gallery",Vector2i(0,0),Vector2i(65,65)) \
		and not Rule.advance("gantry",C.initial_state("counter","fixture"),tape(1)).ok,
		"no invented room, exact tangent and legal diagonal bypass; same-axis dash cannot tunnel despite clear endpoints"):
		return false
	if not await _start("gallery"):return false
	axis(JOY_AXIS_LEFT_X,1)
	if not step():return false
	var duel:Control=host.active_duel
	axis(JOY_AXIS_LEFT_X,0)
	axis(JOY_AXIS_RIGHT_X,1)
	button(JOY_BUTTON_B)
	if not step():return false
	var pos:Dictionary=duel.snapshot
	if not yes(pos.x==24 and pos.y==0 and pos.dash_until==2 and pos.dash_ready==27 and ev(duel.last_events,"dash_blocked"),
		"actual Gallery dash can't tunnel through pillar from x24 to x116"):
		return false
	extra["direct_swept_dash"]={"tick":pos.tick,"x":pos.x,"events":duel.last_events.duplicate(true)}
	host.free()
	return true

func _stall()->bool:
	if not await _start("gallery"):return false
	var duel:Control=host.active_duel
	var first_warning:Dictionary={}
	axis(JOY_AXIS_LEFT_X,-1)
	for i:int in range(1,65):
		if i==11:axis(JOY_AXIS_LEFT_X,0)
		var prior:Vector2i=Vector2i(duel.snapshot.enemy_x,duel.snapshot.enemy_y)
		var was_approach:bool=duel.snapshot.phase=="approach"
		if not step():return false
		var b:Dictionary=duel.snapshot
		var e:=Vector2i(b.enemy_x,b.enemy_y)
		if was_approach and not (Rule.can_move("gallery",prior,e) and (e-prior).length_squared()<=578):return false
		if first_warning.is_empty() and ev(duel.last_events,"warning"):
			first_warning={"tick":b.tick,"enemy_x":b.enemy_x,"enemy_y":b.enemy_y,"shape":C.hazard(b)}
		if i<64 and b.hp!=12:return false
	var b:Dictionary=duel.snapshot
	if not yes(b.x==-240 and b.hp==6 and ev(duel.last_events,"damage","sentinel_slam",6) and first_warning.get("tick")==46 and first_warning.enemy_x==-83 and first_warning.enemy_y==0 and first_warning.shape.x==-240 and first_warning.shape.from_tick==64 and first_warning.shape.until_tick==67,
		"real enemy routes around the pillar, issues readable warning and one attack"):
		return false
	extra["gallery_parked"]={"state":b.duplicate(true),"warning":first_warning}
	host.free()
	return true

func _fully_blocked()->bool:
	if not await _start("floodgate"):return false
	var duel:Control=host.active_duel
	for t:int in range(1,53):
		if t==50:axis(JOY_AXIS_LEFT_Y,-1)
		if t==52:
			axis(JOY_AXIS_LEFT_Y,0)
			axis(JOY_AXIS_RIGHT_X,0)
			axis(JOY_AXIS_RIGHT_Y,-1)
			button(JOY_BUTTON_B)
		if not step():return false
	var b:Dictionary=duel.snapshot
	var cues:Array=duel.arena.art_commands().filter(func(op:Dictionary)->bool: return op.get("private_motion")=="dash_blocked")
	if not yes(b.x==0 and b.y==-48 and b.hp==6 and b.dash_ready==77 and b.dash_until==52 and ev(duel.last_events,"dash_blocked") and ev(duel.last_events,"damage") and not ev(duel.last_events,"evade") and not ev(duel.last_events,"dash") and cues.size()==2,
		"a fully blocked dash consumes normal cooldown but cannot grant stationary immunity"):
		return false
	extra["flat_block"]={"state":b.duplicate(true),"e":duel.last_events.duplicate(true)}
	host.free()
	return true

func _rails()->bool:
	if not await _start("floodgate"):return false
	var duel:Control=host.active_duel
	axis(JOY_AXIS_LEFT_X,1)
	for i:int in range(50):
		if not step():return false
	axis(JOY_AXIS_LEFT_X,0);axis(JOY_AXIS_LEFT_Y,1)
	if not step() or not step() or not step():return false
	var b:Dictionary=duel.snapshot
	var rails:Array=duel.arena.art_commands().filter(func(op:Dictionary)->bool:return op.get("private_boundary")=="banks")
	var rightmost:=-9999.0
	for op:Dictionary in rails:
		for pt:Vector2 in op.points:
			var world:Vector2=duel.arena.pointer_world_at(pt,Vector2(b.x,b.y))
			rightmost=maxf(rightmost,world.x)
	print("RAIL_RAW ",JSON.stringify({"x":b.x,"y":b.y,"hp":b.hp,"remaining":b.outcome,"events":duel.last_events,
		"rails":rails,"rightmost":rightmost,"size":[duel.arena.size.x,duel.arena.size.y]}))
	if not yes(b.x==1200 and b.y==48 and b.hp==12 and ev(duel.last_events,"movement_blocked") \
		and rails.size()==2 and absf(rightmost-float(C.LIMIT))<0.001 and float(b.x)<rightmost,
		"collision and rendered rail reach the same legal world edge"):
		return false
	extra["invisible_rail"]={"x":b.x,"y":b.y,"rightmost_drawn_world_x":rightmost,"events":duel.last_events.duplicate(true)}
	axis(JOY_AXIS_LEFT_X,1)
	if not step() or not yes(duel.snapshot.x==1217 and duel.snapshot.y==48 and ev(duel.last_events,"movement_slide"),
		"diagonal walk keeps the legal along-rail component"):return false
	host.free()
	return true

func _completion()->bool:
	if not await _start("floodgate"):return false
	var t:Dictionary=host.session.challenge_ticket()
	for tick:int in range(1,135):
		if tick in [52,133]:button(JOY_BUTTON_X)
		if tick in [53,134]:button(JOY_BUTTON_A)
		if not step():return false
		if tick==1:
			var short:Dictionary=host.session.dispatch({"kind":"battle","run_id":t.run_id,"node":t.node,
				"challenge":t.challenge,"frames":host.session._battle.frames.duplicate(true)})
			if not yes(short.get("error")=="private_ingress_incomplete" and host.session._battle.state.tick==1,
				"recorded but non-terminal actual prefix cannot manufacture a completion"):return false
	if not yes(not is_instance_valid(host.active_duel) and host.last_submission.get("ok",false),"actual private win accepted"):
		return false
	if not pick("room_beacon"):return false
	var v:Dictionary=host.session.view()
	var offers:Array=v.offers
	if not yes(offers.size()==2 and offers[0].instance_id=="b4475db2bf5b2e38016cca01d2083984627d33022efdc411ca4d944c96ca2555" \
		and offers[1].instance_id=="5b54f9d4064c6e139cabd2dd818a8df632251e55938ec7c349774f2ee332cf1b",
		"actual seed5 Hub gets the same two choices separately verified by author source"):
		return false
	var id:String=offers[0].instance_id
	if not pick("item_"+id) or not pick("accept"):return false
	var claimed:Dictionary=host.session.view()
	var blocked:Dictionary=host.session.dispatch({"kind":"secure","run_id":claimed.run_id,"node":"beacon","choice":id})
	if not yes(claimed.owned.size()==1 and claimed.owned.has(id) and blocked.get("error")=="private_ingress_complete" \
		and host.session.view()==claimed and host.session._root.is_empty(),"one RAM reward only, actual duplicate leaves Meta unchanged"):
		return false
	var done_note:=host.desk.find_child("IngressComplete",true,false) as Label
	if not yes(done_note!=null and done_note.is_visible_in_tree() and host.desk._buttons.is_empty() and host.session.view()==claimed,
		"finite private trial explicitly stops without offering a false Lift"):
		return false
	extra["completed_memory_limit"]={"kept":id,"duplicate_error":blocked.error,"phase":claimed.phase,"node":claimed.node}
	host.free()
	return true

func _default_pick(desk:Control,id:String)->bool:
	var b:Button=desk._buttons.get(id)
	if not is_instance_valid(b) or b.disabled:return false
	b.grab_focus()
	button(JOY_BUTTON_A)
	return true

func _default_room()->bool:
	var classic:=BaseHost.new()
	classic.data_dir_override=path.path_join("normal")
	root.add_child(classic)
	await process_frame
	var co:Variant=classic.session
	var v:Dictionary=co.dispatch({"kind":"launch","run_id":"quarry-05000000000000000000000000000000","seed":5,"archetype":"counter",
		"selection":{},"insured":""})
	if not v.ok:return false
	classic.desk.refresh()
	if not _default_pick(classic.desk,"room_gallery") or not _default_pick(classic.desk,"fight"):return false
	var duel:Control=classic.active_duel
	if not is_instance_valid(duel):return false
	duel.set_physics_process(false)
	await process_frame
	for i:int in range(1,54):
		if i==52:button(JOY_BUTTON_X)
		if i==53:button(JOY_BUTTON_A)
		if duel.advance_seconds(duel.DT)!=1:return false
	if not yes(duel.get_script().resource_path=="res://ui/duel/duel.gd" and duel.snapshot.enemy_hp==6 \
		and ev(duel.last_events,"damage","riposte",6) and duel.arena.size.x>0 \
		and duel.arena.art_commands().size()>1 and not duel.arena.art_commands().any(func(op:Dictionary)->bool:
			return op.has("private_boundary")),"same seed, standard real Gallery remains completely ordinary"):
		return false
	extra["normal_gallery"]={"state":duel.snapshot.duplicate(true),"events":duel.last_events.duplicate(true)}
	classic.free()
	return true

func _main()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not argv[0].is_absolute_path():quit(2);return
	path=argv[0]
	if not DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_absolute(path.path_join("no_writer_canary"))!=OK:
		quit(2);return
	root.gui_disable_input=false
	root.size=Vector2i(1024,720)
	if not await _contact("floodgate",false,false) or not await _contact("floodgate",true,false) \
		or not await _contact("gallery",false,false) or not await _contact("floodgate",false,true) \
		or not await _sweeps() or not await _stall() or not await _fully_blocked() or not await _rails() or not await _completion() or not await _default_room():
		quit(1);return
	if not yes(DirAccess.get_files_at(path.path_join("no_writer_canary")).is_empty() \
		and DirAccess.get_directories_at(path.path_join("no_writer_canary")).is_empty(),
		"private review never uses even explicit data directory argument"):
		quit(1);return
	var f:=FileAccess.open(path.path_join("independent-details.json"),FileAccess.WRITE)
	if not f:quit(1);return
	f.store_string(JSON.stringify({"checks":n,"failures":bad,"details":extra},"",true,true))
	f.close()
	print("PRIVATE INGRESS EDGE checks=",n," failures=",bad," gallery_park_x=",extra.gallery_parked.state.x,
		" enemy_x=",extra.gallery_parked.state.enemy_x," warnings=",extra.gallery_parked.warning.tick," rail_x=",
		extra.invisible_rail.x," drawn_max=",extra.invisible_rail.rightmost_drawn_world_x)
	quit(int(bad!=0))
