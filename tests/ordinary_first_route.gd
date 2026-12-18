extends "./camp_spillway_ordinary.gd"
## Real main.tscn and named rows; no subclass, seed, injected snapshot or dispatch.
const Launcher:=preload("res://ui/expedition_host/launcher.gd")
const Hub:=preload("res://ui/hub/hub.gd")
const Core:=preload("res://core/combat/fixture_combat.gd")
const PadSeat:=6

func focused()->String:
	var n:=root.gui_get_focus_owner()
	return str(n.get_meta("hub_id","")) if is_instance_valid(n) else ""

func named_menu(node:Node,title:String)->Button:
	for b:Button in node._rows:
		if b.text==title:return b
	return null

func accept(pad_mode:bool)->void:
	if pad_mode:pair(JOY_BUTTON_A,PadSeat)
	else:key(KEY_ENTER)

func choose_body(desk:Control,id:String,pad_mode:bool)->bool:
	var b:Button=desk._buttons.get(id)
	if not require(is_instance_valid(b) and not b.disabled,"actual available row "+id):return false
	desk._scroll.ensure_control_visible(b)
	b.grab_focus()
	await settle()
	if not require(focused()==id,"focus on exact row "+id):return false
	accept(pad_mode)
	await settle()
	return true

func validate_options(desk:Control,s:Dictionary,guide:bool)->bool:
	var first:Dictionary=s.choices[0]
	if not require(s.choices.size()==2 and focused()=="room_"+str(first.id),"first choice, not a read-only label, owns the route focus"):
		return false
	for option:Dictionary in s.choices:
		var b:Button=desk._buttons.get("room_"+str(option.id))
		if not require(is_instance_valid(b) and not b.disabled and desk._scroll.get_global_rect().encloses(b.get_global_rect()),
				"actual named entrance is visible at this viewport"):return false
		var expected:String="%s    /    Первый бой\nПосле победы — Маяк." % Hub.ROOM[option.id] if guide \
			else "%s    /    %s\n%s" % [Hub.ROOM[option.id],Hub.RISK[option.pressure],option.hint]
		if not require(b.text==expected,"only verified first ordinary launch changes route copy"):return false
	return true

func validate_guide(desk:Control,s:Dictionary,origin:String)->bool:
	var card:=desk.find_child("FirstRouteGuide",true,false) as Control
	var dst:=desk.find_child("FirstRouteDestination",true,false) as Label
	var meaning:=desk.find_child("FirstRouteMeaning",true,false) as Label
	var tip:=desk.find_child("FirstRouteMove",true,false) as Label
	if not require(card!=null and dst!=null and meaning!=null and tip!=null and dst.text=="Оба входа ведут к Маяку" \
			and meaning.text=="Сначала — бой с одним противником. Выбор входа меняет зал." \
			and card.focus_mode==Control.FOCUS_NONE and tip.focus_mode==Control.FOCUS_NONE \
			and desk._scroll.get_global_rect().encloses(card.get_global_rect()),"readable objective and nonfocusable role hint"):return false
	var txt:=tip.text
	if not require(desk._first_route_guide(s)==origin and not txt.contains("Веер") and not txt.contains("Ложный след") \
			and (txt.begins_with("Страж:") and txt.contains("Q / X") and txt.contains("F / A") if origin=="counter" \
			else txt.begins_with("Ловчий:") and txt.contains("E / Y") and txt.contains("взведённую")),"real committed role receives only its base controls"):return false
	var stale:=s.duplicate(true)
	stale.receipts[0].profile_rev+=1
	var wrong:=s.duplicate(true)
	wrong.archetype="trapper" if origin=="counter" else "counter"
	var forged:=s.duplicate(true)
	forged.choices[0].hint="another encounter"
	return require(desk._first_route_guide(stale).is_empty() and desk._first_route_guide(wrong).is_empty() \
			and desk._first_route_guide(forged).is_empty(),"changed first receipt, origin or graph copy cannot manufacture guidance")

func prove_entry(node:Node,desk:Control,origin:String,pad_mode:bool)->bool:
	var at:Dictionary=node.session.view()
	var room_id:String=at.choices[0].id
	accept(pad_mode) # Move to the first real route using its already-owned focus.
	await settle()
	var ticket:Dictionary=node.session.challenge_ticket()
	if not require(not is_instance_valid(node.active_duel) and focused()=="fight" and ticket.get("encounter")=="fixture" \
			and ticket.get("node")==room_id and ticket.get("origin")==origin and not ticket.has("combat_rules") \
			and not ticket.has("ward_study") and desk.find_child("FirstRouteGuide",true,false)==null,
			"chosen ingress issues actual stock first opponent, no signature and no stale note"):return false
	accept(pad_mode)
	var duel:Control=node.active_duel
	if not require(is_instance_valid(duel),"real Fight mounts the first arena"):return false
	duel.set_physics_process(false)
	await settle()
	if not require(duel.snapshot.tick==0 and duel.snapshot.archetype==origin,"actual base role begins at t0"):return false
	if pad_mode:pad(JOY_BUTTON_Y,true,PadSeat)
	else:
		var e:=InputEventKey.new()
		e.keycode=KEY_Q
		e.physical_keycode=KEY_Q
		e.pressed=true
		root.push_input(e,true)
	var count:int=duel.advance_seconds(duel.DT)
	var first:Dictionary=duel.last_frame
	var armed:bool=duel.snapshot.mine_placed==1 if pad_mode else duel.snapshot.guard_until>1
	return require(count==1 and first.tick==1 and first.action_bits==(Core.PLACE if pad_mode else Core.GUARD) and armed,
			"the named starting control reaches the accepted first battle frame")

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=3 or OS.get_name()!="Linux":quit(2);return
	var family:=argv[0]
	var mode:=argv[1]
	if family not in ["counter","trapper","legacy","prior"] or mode not in ["record","cold"]:quit(2);return
	var fence:=argv[2].simplify_path()
	var data:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	if not fence.is_absolute_path() or fence!=OS.get_environment("ARPG_ORDINARY_FIRST_ROOT") \
			or not fence.get_file().begins_with("arpg-ordinary-first.") or data!=fence.path_join(family+"-data") \
			or not user.begins_with(data+"/") or not beneath(user,fence):
		quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,720) if family=="trapper" else Vector2i(800,600)
	var staged:=scan(user,[768])
	var node:=MAIN.instantiate()
	root.add_child(node)
	await settle()
	if not require(staged.ok and scan(user,[768])==staged and not is_instance_valid(node.desk),"actual profile chooser creates nothing"):return
	var ordinary:=named_menu(node,"Обычный профиль")
	var pad_mode:=family=="trapper"
	if not require(ordinary!=null and root.gui_get_focus_owner()==ordinary,"stock selection remains the default"):return
	if family=="legacy":
		var other:=named_menu(node,"Новая экспедиция")
		if not require(other!=null,"existing opt-in /3 path unchanged"):return
		other.grab_focus()
		key(KEY_ENTER)
		await settle()
		var confirm:=named_menu(node,"Начать новую экспедицию")
		if not require(confirm!=null and scan(user,[768])==staged,"legacy confirmation has no write"):return
		confirm.grab_focus()
		key(KEY_ENTER)
	else:
		ordinary.grab_focus()
		accept(pad_mode)
	await settle()
	var desk:Control=node.desk
	if not require(is_instance_valid(desk) and node.server_ward_study==(family=="legacy"),"stock main mounts the actual requested reader"):return
	var admitted:=scan(user,[768])
	var witness_file:=fence.path_join(family+".proof")
	var help:bool=family in ["counter","trapper"]
	if family!="prior" and mode=="record":
		if not require(desk._stage=="hub" and node.session._route_seq==0 and desk.find_child("FirstRouteGuide",true,false)==null \
				and focused()=="origin_counter" and not FileAccess.file_exists(witness_file),
				"fresh camp defaults to its ordinary role row, no premature guidance"):return
		var first:Dictionary=node.session.view()
		for role:String in ["trapper","counter"] if not pad_mode else ["trapper"]:
			if not await choose_body(desk,"origin_"+role,pad_mode):return
			if not require(focused()=="origin_"+role and desk._selected==role and node.session.view()==first and scan(user,[768])==admitted,
					"role selection stays a local draft with identical files"):return
		if not await choose_body(desk,"launch",pad_mode):return
		if not require(node.session._route_seq==1,"explicit bare launch is the sole new route entry"):return
	var s:Dictionary=node.session.view()
	if not require(s.get("ok",false) and s.get("node")=="landing" and desk._stage=="choose" and s.choices.size()==2 \
			and not is_instance_valid(node.active_duel) and s.ticket.is_empty(),"valid first fork is a choice, not a mounted fight"):return
	if not validate_options(desk,s,help):return
	if help:
		if not validate_guide(desk,s,family):return
		var frame:={"view":s,"files":scan(user,[768]),"focus":focused()}
		if mode=="record":
			var f:=FileAccess.open(witness_file,FileAccess.WRITE)
			if not require(f!=null and f.store_buffer(var_to_bytes(frame)),"harness-only witness outside profile"):return
			f.close()
		else:
			var bytes:=FileAccess.get_file_as_bytes(witness_file)
			var recorded:Variant=bytes_to_var(bytes)
			if not require(recorded is Dictionary and var_to_bytes(recorded)==bytes and recorded==frame \
					and frame.files==staged and frame.files==admitted,"independent cold process sees identical saved state, bytes and focus"):return
			if not await prove_entry(node,desk,family,pad_mode):return
	else:
		if not require(desk.find_child("FirstRouteGuide",true,false)==null \
				and (staged==scan(user,[768]) if family=="prior" else not desk.has_meta("ordinary_loadout_owner")),
				"older ordinary or /3 does not receive tutorial; cold prior bytes stay exact"):return
	print("ORDINARY FIRST ROUTE ",family," ",mode," checks=",checks," failures=0")
	quit(0)
