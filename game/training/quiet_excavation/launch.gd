extends SceneTree
const Room=preload("./room.gd")
const Replay=preload("./replay.gd")
var checks:=0
var bad:=0
var closes:=0
func _initialize()->void:call_deferred("run")
func ck(x:bool,m:String)->void:
	checks+=1
	if not x:
		bad+=1
		printerr("FAIL ",m)
func key(c:Key,down:bool,echo:bool=false)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=c
	e.pressed=down
	e.echo=echo
	root.push_input(e,true)
func pad(c:JoyButton,down:bool,id:=0)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=c
	e.device=id
	e.pressed=down
	root.push_input(e,true)
func tap_key(c:Key)->void:
	key(c,true)
	key(c,false)
func tap_pad(c:JoyButton)->void:
	pad(c,true)
	pad(c,false)
func swing(room:Control,k:String,use_pad:bool)->void:
	var v:Dictionary=room.view()
	var start:int=v.selection
	var index:=-1
	for i:int in range(v.actions.size()):
		if v.actions[i].key==k:index=i
	if index<0:
		ck(false,"has action "+k)
		return
	var diff:=posmod(index-start,v.actions.size())
	for i:int in range(diff):
		if use_pad:tap_pad(JOY_BUTTON_DPAD_DOWN)
		else:tap_key(KEY_DOWN)
	var c:Dictionary=room.view()
	ck(c.t==v.t and c.actions[c.selection].key==k,"visible selection without tick: "+k)
	if use_pad:tap_pad(JOY_BUTTON_A)
	else:tap_key(KEY_ENTER)
func new_room(id:int)->Control:
	var a:=Room.new()
	root.add_child(a)
	a.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	a.start(id,0)
	a.close_requested.connect(func():closes+=1)
	return a
func drawn_area(parts:Array[Rect2],origin:Vector2i,size:Vector2i)->int:
	var hits:=0
	for y:int in range(size.y):
		for x:int in range(size.x):
			var pixel:=Vector2(origin+Vector2i(x,y))+Vector2(0.5,0.5)
			for rect:Rect2 in parts:
				if rect.has_point(pixel):
					hits+=1
					break
	return hits
func run()->void:
	root.size=Vector2i(800,600)
	root.content_scale_size=Vector2i.ZERO
	if not "--check" in OS.get_cmdline_user_args():
		var a:=new_room(1)
		a.close_requested.connect(func():quit())
		return
	var closed:=Room._gate_frame(false)
	var opened:=Room._gate_frame(true)
	ck(closed.size()==9 and opened.size()==4 and closed.slice(0,4)==opened,"open gate removes bars, not frame")
	var aperture:=Rect2(314,323,22,7)
	ck(not opened.any(func(r:Rect2)->bool:return r.intersects(aperture)) and closed.any(func(r:Rect2)->bool:return r.intersects(aperture)),"a real gap opens independent of colour")
	var chute:=Room._chute_marks()
	ck(chute.size()==15,"three downward step marks")
	for i:int in range(0,chute.size(),5):
		ck(chute[i+4].position.y>chute[i].position.y and chute[i+4].position.x>chute[i].position.x and chute[i+4].position.x<chute[i+1].position.x,"step tips point down")
	var body:=Room._crate_body()
	ck(body.size()==2 and body[0].size==Vector2(14,11) and body[1].size==Vector2(8,3),"shared stepped crate shape")
	var a:=new_room(1)
	await process_frame
	ck(a.size==Vector2(800,600) and a.view().actions[0].key=="drop:","800×600 view")
	key(KEY_DOWN,true)
	key(KEY_DOWN,true)
	key(KEY_DOWN,false)
	ck(a.view().selection==1 and a.view().t==0,"held keyboard navigation only once")
	key(KEY_ENTER,true,true)
	ck(a.view().t==0,"echo cannot submit")
	key(KEY_ENTER,true)
	ck(a.view().t==1 and a.view().canvas.anchor=={"at":"ledge"},"one anchor at the ledge")
	a.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	key(KEY_ENTER,true)
	a.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	key(KEY_ENTER,true)
	ck(a.view().t==1,"lost release is not replayed")
	key(KEY_ENTER,false)
	tap_key(KEY_ENTER)
	ck(a.view().t==2 and a.view().canvas.p=="cache","fresh drop")
	pad(JOY_BUTTON_A,true,6)
	ck(a.view().t==2,"foreign pad ignored")
	pad(JOY_BUTTON_A,true)
	pad(JOY_BUTTON_A,true)
	pad(JOY_BUTTON_A,false,6)
	pad(JOY_BUTTON_A,true)
	ck(a.view().t==3 and a.view().canvas.cargo=="carried","pad holds and wrong pad keyup no extra tick")
	pad(JOY_BUTTON_A,false)
	swing(a,"take:cache_crate",true)
	ck(a.view().t==3 and not a.view().hint.is_empty(),"duplicate take refused")
	swing(a,"return:",true)
	ck(a.view().t==4 and not a.view().canvas.gate and a.view().canvas.anchor.is_empty(),"return has closed grate")
	a.set_blocked(true)
	key(KEY_ENTER,true)
	a.set_blocked(false)
	key(KEY_ENTER,true)
	ck(a.view().t==4,"modal press not transferred")
	key(KEY_ENTER,false)
	tap_key(KEY_ENTER)
	tap_key(KEY_ENTER)
	var paid:Dictionary=a.view()
	var paid_proof:Dictionary=a.verified_result()
	ck(paid_proof.ok and paid_proof.state==a.s and paid_proof==a.verified_result() and paid_proof.events.count([6,["extracted","cache_crate"]])==1,"paid replay from actual input; validation does not issue another event")
	ck(paid.t==6 and paid.canvas.cargo=="extracted" and paid.canvas.hp==12 and not paid.canvas.gate and paid.canvas.charge==4,"paid path")
	var copy:Dictionary=a.view()
	copy.canvas.cargo="at_cache"
	ck(a.view().canvas.cargo=="extracted","detached view")
	pad(JOY_BUTTON_B,true)
	pad(JOY_BUTTON_B,true)
	pad(JOY_BUTTON_B,false)
	ck(closes==1 and a.view().t==6,"one close signal")
	a.free()
	var b:=new_room(2)
	await process_frame
	swing(b,"wait:",true)
	swing(b,"drop:",true)
	swing(b,"take:cache_crate",true)
	swing(b,"walk:lift_base",true)
	ck(b._walk_target(b.view()).is_empty(),"Lift is not a map destination")
	var closed_parts:=Room._gate_frame(b.view().canvas.gate)
	swing(b,"lift:",true)
	ck(b.view().canvas.gate and b.view().canvas.g=="grate_top","free lift moves guard")
	var open_parts:=Room._gate_frame(b.view().canvas.gate)
	ck(drawn_area(closed_parts,Vector2i(317,314),Vector2i(16,28))==139 and drawn_area(open_parts,Vector2i(317,314),Vector2i(16,28))==0,"accepted Lift clears the drawn 16-pixel throat")
	ck(drawn_area(closed_parts,Vector2i(324,314),Vector2i(2,28))==8 and drawn_area(open_parts,Vector2i(324,314),Vector2i(2,28))==0,"only closed covers the centre line")
	ck(drawn_area(Room._crate_body(),Vector2i(-8,-8),Vector2i(16,16))==178 and drawn_area(Room._crate_body(),Vector2i(-7,-7),Vector2i(14,14))==178,"crate shape is contained in fourteen pixels")
	ck(drawn_area(Room._chute_marks(),Vector2i(197,226),Vector2i(10,118))==60 and drawn_area(Room._chute_marks(),Vector2i(201,226),Vector2i(2,4))==0 and drawn_area(Room._chute_marks(),Vector2i(201,230),Vector2i(2,2))==4,"chute chevrons step down into the centre")
	var at_lift:Dictionary=b.view()
	ck(b._walk_target(at_lift)=="crossing","default action shows its actual crossing")
	tap_key(KEY_DOWN)
	ck(b._walk_target(b.view())=="cover_e" and b.view().t==at_lift.t and b.view().canvas==at_lift.canvas,"keyboard points to upper cover without moving")
	tap_pad(JOY_BUTTON_DPAD_DOWN)
	ck(b._walk_target(b.view()).is_empty() and b.view().t==at_lift.t,"Wait has no map destination")
	tap_pad(JOY_BUTTON_DPAD_UP)
	ck(b._walk_target(b.view())=="cover_e","pad restores visible target")
	var disabled:Dictionary=b.view()
	disabled.actions[disabled.selection].enabled=false
	ck(b._walk_target(disabled).is_empty() and b._walk_target(b.view())=="cover_e","disabled presentation has no destination and does not change board")
	swing(b,"walk:cover_e",true)
	swing(b,"walk:cover_w",true)
	swing(b,"walk:exit",true)
	swing(b,"exit:cache_crate",true)
	var free:Dictionary=b.view()
	ck(free.t==9 and free.canvas.hp==12 and free.canvas.cargo=="extracted" and free.canvas.charge==6 and free.canvas.gate,"free path")
	var proof:Dictionary=b.verified_result()
	var packet:Dictionary=b.audit_packet()
	var verifier:=Replay.new(2)
	ck(proof.ok and verifier.validate(packet)==proof and proof.state==b.s and proof.events.count([9,["extracted","cache_crate"]])==1,"free replay from actual input")
	var missing:=packet.duplicate(true)
	missing.frames.remove_at(2)
	for i:int in range(missing.frames.size()):missing.frames[i][0]=i+1
	ck(verifier.validate(missing)=={"ok":false,"error":"transition","t":8,"events":[]},"legal shorter route cannot extract without Take")
	var spoof:=packet.duplicate(true)
	spoof["events"]=[[9,["extracted","cache_crate"]]]
	ck(verifier.validate(spoof).error=="packet_shape","packet cannot supply events")
	var suffix:=packet.duplicate(true)
	suffix.frames.append([10,"exit","cache_crate"])
	ck(verifier.validate(suffix)=={"ok":false,"error":"terminal_suffix","t":9,"events":[]},"blocking second terminal after exit")
	ck(Replay.new(71).validate(packet).error=="scope","foreign attempt denied")
	var changed:=packet.duplicate(true)
	changed.frames[0][0]=1.0
	ck(verifier.validate(changed).error=="frame_shape","typed tick")
	var prefix:=packet.duplicate(true)
	prefix.frames.pop_back()
	ck(verifier.validate(prefix).error=="nonterminal","prefix not a terminal")
	ck(verifier.validate(b.audit_packet())==proof and b.s==proof.state and b.audit_packet().frames.size()==9,"bad packets do not mutate source")
	print("QUIET PLAYABLE ",checks," ",bad," paid=",paid.t," lift=",free.t)
	quit(int(bad!=0))
