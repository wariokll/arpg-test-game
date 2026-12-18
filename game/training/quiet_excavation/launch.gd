extends SceneTree
const Room=preload("./room.gd")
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
func run()->void:
	root.size=Vector2i(800,600)
	root.content_scale_size=Vector2i.ZERO
	if not "--check" in OS.get_cmdline_user_args():
		var a:=new_room(1)
		a.close_requested.connect(func():quit())
		return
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
	swing(b,"lift:",true)
	ck(b.view().canvas.gate and b.view().canvas.g=="grate_top","free lift moves guard")
	swing(b,"walk:cover_e",true)
	swing(b,"walk:cover_w",true)
	swing(b,"walk:exit",true)
	swing(b,"exit:cache_crate",true)
	var free:Dictionary=b.view()
	ck(free.t==9 and free.canvas.hp==12 and free.canvas.cargo=="extracted" and free.canvas.charge==6 and free.canvas.gate,"free path")
	print("QUIET PLAYABLE ",checks," ",bad," paid=",paid.t," lift=",free.t)
	quit(int(bad!=0))
