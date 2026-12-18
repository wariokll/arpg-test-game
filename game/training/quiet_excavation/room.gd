extends Control
signal changed(view:Dictionary)
signal close_requested
const M=preload("./model.gd")
const Replay=preload("./replay.gd")
const ROOM="quiet_excavation_graybox_1"
const POS={"exit":Vector2(90,190),"ledge":Vector2(202,190),"crossing":Vector2(325,190),"lift_top":Vector2(442,190),
	"grate_top":Vector2(325,268),"cover_e":Vector2(442,113),"cover_w":Vector2(90,113),
	"cache":Vector2(202,430),"lift_base":Vector2(442,430),"watch":Vector2(325,375)}
const WORD={"exit":"К выходу","ledge":"К уступу","crossing":"На открытый переход","lift_top":"К верху подъёмника",
	"grate_top":"К решётке","cover_e":"К дальнему укрытию","cover_w":"К ближнему укрытию","cache":"К тайнику","lift_base":"К низу подъёмника"}
const BG=Color("#151c25")
const SOFT=Color("#bed0cf")
const INK=Color("#f5ede1")
const SAFE=Color("#83ded6")
const WARM=Color("#f1c376")
const ALERT=Color("#f08e7a")
var s:Dictionary={}
var _accepted_frames:Array=[]
var cursor:=0
var device:=0
var presses:Dictionary={}
var focused:=true
var blocked:=false
var busy:=false
var hint:=""
var mapped:Dictionary={}
func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	if DisplayServer.get_name()!="headless":focused=get_window().has_focus()
func start(attempt:int,pad:=0)->bool:
	if not s.is_empty() or attempt<1 or pad<0:return false
	device=pad
	s=M.initial(attempt)
	emit_view()
	return true
func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:focused=false
	elif what==NOTIFICATION_WM_WINDOW_FOCUS_IN:focused=true
func set_blocked(value:bool)->void:blocked=value
func row(k:String,label:String,v:Variant="")->Dictionary:
	return {"key":k+":"+str(v),"label":label,"kind":k,"arg":v,"enabled":M.advance(s,k,v,s.attempt,ROOM).ok}
func rows()->Array:
	if s.is_empty() or s.cargo=="extracted" or int(s.hp)<=0 or int(s.t)>=48:return []
	var a:Array=[]
	match s.p:
		"ledge":
			if s.cargo=="at_cache":
				a.append(row("drop","Спуститься к тайнику"))
				a.append(row("anchor","Поставить якорь Нити"))
		"cache":
			a.append(row("take","Взять ящик",M.CRATE))
			a.append(row("return","Вернуться по Нити"))
		"lift_base":
			a.append(row("lift","Подняться / откроет решётку"))
			a.append(row("return","Вернуться по Нити"))
		"exit":
			a.append(row("exit","Вынести ящик",M.CRATE))
	for other:String in M.WALK[s.p]:a.append(row("walk",WORD[other],other))
	a.append(row("wait","Выждать шаг караула"))
	return a
func view()->Dictionary:
	var a:=rows()
	for q:Dictionary in a:
		q.erase("kind");q.erase("arg")
	var anchor:Dictionary={}
	if not s.is_empty() and not s.anchor.is_empty():anchor={"at":s.anchor.at}
	return {"canvas":{"p":s.get("p",""),"g":s.get("g",""),"cargo":s.get("cargo",""),"hp":s.get("hp",0),"charge":s.get("charge",0),"gate":s.get("gate",false),"anchor":anchor},
		"actions":a,"selection":-1 if a.is_empty() else cursor,"t":s.get("t",-1),"hint":hint}
func audit_packet()->Dictionary:
	if s.is_empty():return {}
	return {"scope":Replay.new(s.attempt).scope(),"frames":_accepted_frames.duplicate(true)}
func verified_result()->Dictionary:
	if s.is_empty():return {"ok":false,"error":"no_attempt"}
	return Replay.new(s.attempt).validate(audit_packet())
func emit_view()->void:
	mapped=view()
	changed.emit(mapped.duplicate(true))
	queue_redraw()
func _input(e:InputEvent)->void:
	if route(e):get_viewport().set_input_as_handled()
func route(e:InputEvent)->bool:
	var verb:=""
	var key:=""
	var down:=false
	var active:=focused and not blocked and visible and not s.is_empty()
	if e is InputEventKey:
		var sc:int=e.physical_keycode if e.physical_keycode!=0 else e.keycode
		verb={KEY_UP:"prev",KEY_DOWN:"next",KEY_ENTER:"ok",KEY_ESCAPE:"back"}.get(sc,"")
		key="k:%d"%sc
		down=e.pressed
		if e.echo:return active and not verb.is_empty()
	elif e is InputEventJoypadButton and e.device==device:
		verb={JOY_BUTTON_DPAD_UP:"prev",JOY_BUTTON_DPAD_DOWN:"next",JOY_BUTTON_A:"ok",JOY_BUTTON_B:"back"}.get(e.button_index,"")
		key="p:%d:%d"%[e.device,e.button_index]
		down=e.pressed
	if verb.is_empty():return false
	if not down:
		presses.erase(key)
		return active
	if presses.has(key):return active
	presses[key]=true
	if not active or busy:return active
	busy=true
	if verb=="back":
		blocked=true
		close_requested.emit()
	else:
		var a:=rows()
		if not a.is_empty():
			if verb=="prev" or verb=="next":
				cursor=posmod(cursor+(1 if verb=="next" else -1),a.size())
				hint=""
			else:
				var chosen:Dictionary=a[cursor]
				var rr:=M.advance(s,chosen.kind,chosen.arg,s.attempt,ROOM)
				if rr.ok:
					_accepted_frames.append([rr.s.t,chosen.kind,chosen.arg])
					s=rr.s
					hint=""
					for evt:Array in rr.events:
						if evt[0]=="grate_opened":hint="Решётка открыта. Верхний обход безопаснее."
						if evt[0]=="contact":hint="Караульный вас настиг."
					var next:=rows()
					cursor=0
					for i:int in range(next.size()):
						if next[i].enabled:
							cursor=i
							break
				else:
					hint="Это действие сейчас недоступно."
			emit_view()
	busy=false
	return true

func word(at:Vector2,text:String,font_size:int=14,ink:Color=INK)->void:
	draw_string(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,ink)
func line(a:Vector2,b:Vector2,tone:Color,w:float=3.0)->void:
	draw_line(a,b,tone,w,false)
static func _crate_body()->Array[Rect2]:
	var parts:Array[Rect2]=[Rect2(-7,-4,14,11),Rect2(-4,-7,8,3)]
	return parts

static func _gate_frame(open:bool)->Array[Rect2]:
	var parts:Array[Rect2]=[Rect2(309,314,5,28),Rect2(336,314,5,28),Rect2(309,314,8,5),Rect2(333,314,8,5)]
	if not open:
		parts.append(Rect2(314,324,22,4))
		for x:int in [316,322,328,334]:parts.append(Rect2(x,319,2,19))
	return parts

static func _chute_marks()->Array[Rect2]:
	var parts:Array[Rect2]=[]
	for y:int in [226,282,338]:
		for x:int in [197,205]:parts.append(Rect2(x,y,2,2))
		for x:int in [199,203]:parts.append(Rect2(x,y+2,2,2))
		parts.append(Rect2(201,y+4,2,2))
	return parts

func _stonework()->void:
	var shadow:=Color("#182430")
	draw_rect(Rect2(32,278,447,10),shadow)
	draw_rect(Rect2(32,491,447,10),shadow)
	for x:int in [44,107,169,231,350,412]:
		draw_rect(Rect2(x,275,29,3),shadow)
		draw_rect(Rect2(x+8,488,23,3),shadow)
	draw_rect(Rect2(158,401,67,48),shadow)
	draw_rect(Rect2(166,394,51,55),shadow)
	draw_rect(Rect2(175,390,32,8),shadow)
	draw_rect(Rect2(194,204,16,210),shadow)
	for x:int in [437,446]:draw_rect(Rect2(x,205,2,210),shadow)

func crate(at:Vector2)->void:
	for part:Rect2 in _crate_body():draw_rect(Rect2(part.position+at,part.size),WARM)
	draw_rect(Rect2(at+Vector2(-7,1),Vector2(14,6)),Color("#825239"))
	for x:int in [-4,2]:draw_rect(Rect2(at+Vector2(x,-5),Vector2(2,12)),Color("#483233"))
	draw_rect(Rect2(at+Vector2(-1,0),Vector2(2,2)),INK)

func _walk_target(v:Dictionary)->String:
	var choices:Array=v.get("actions",[])
	var slot:int=v.get("selection",-1)
	if slot<0 or slot>=choices.size():return ""
	var choice:Dictionary=choices[slot]
	var key:String=choice.get("key","")
	if not choice.get("enabled",false) or not key.begins_with("walk:"):return ""
	var target:=key.trim_prefix("walk:")
	return target if POS.has(target) else ""

func _walk_corners(center:Vector2)->void:
	for sx:int in [-1,1]:
		for sy:int in [-1,1]:
			var corner:=center+Vector2(sx,sy)*15
			line(corner,corner-Vector2(sx*6,0),INK,2)
			line(corner,corner-Vector2(0,sy*6),INK,2)

func _draw()->void:
	var z:=minf(size.x/800.0,size.y/600.0)
	if z<=0 or mapped.is_empty():return
	draw_set_transform((size-Vector2(800,600)*z)*0.5,0,Vector2.ONE*z)
	var data:Dictionary=mapped.canvas
	draw_rect(Rect2(0,0,800,600),BG)
	word(Vector2(24,38),"ТИХАЯ ВЫЕМКА",25)
	word(Vector2(24,62),"Вынесите ящик из нижнего тайника.",16,SOFT)
	draw_rect(Rect2(32,82,447,206),Color("#253443"))
	draw_rect(Rect2(32,349,447,152),Color("#21303e"))
	_stonework()
	var top:=PackedVector2Array([POS.lift_top,POS.cover_e,POS.cover_w,POS.exit])
	draw_polyline(top,Color("#182430"),9,false)
	draw_polyline(top,SAFE,3,false)
	line(POS.exit,POS.lift_top,SOFT,7)
	line(POS.crossing,POS.grate_top,SOFT,5)
	line(POS.cache,POS.lift_base,SOFT,7)
	line(POS.ledge,POS.cache,Color("#4d626a"),2)
	line(POS.lift_base,POS.lift_top,SAFE)
	line(POS.watch,POS.grate_top,ALERT)
	for mark:Rect2 in _chute_marks():draw_rect(mark,INK)
	for y:int in [236,292,350]:word(Vector2(433,y),"↑",22,SAFE)
	for block:Rect2 in _gate_frame(data.gate):draw_rect(block,SOFT)
	word(Vector2(346,335),"Решётка",13)
	word(Vector2(43,183),"Выход")
	word(Vector2(156,174),"Уступ")
	word(Vector2(280,176),"Караульный путь")
	word(Vector2(170,465),"Тайник")
	word(Vector2(380,465),"Подъёмник")
	word(Vector2(110,104),"Безопасный верхний обход",14,SAFE)
	if not data.anchor.is_empty():draw_circle(POS.ledge+Vector2(14,9),9,SAFE,false,2,false)
	if data.cargo=="at_cache":crate(POS.cache+Vector2(-16,0))
	if POS.has(data.g):
		var g:Vector2=POS[data.g]+Vector2(5,-9)
		draw_rect(Rect2(g-Vector2(6,6),Vector2(12,12)),ALERT,false,2)
	if POS.has(data.p):
		var pt:Vector2=POS[data.p]
		draw_circle(pt,7,INK)
		if data.cargo=="carried":crate(pt+Vector2(17,9))
	var target:=_walk_target(mapped)
	if not target.is_empty():_walk_corners(POS[target])
	word(Vector2(500,100),"ДЕЙСТВИЯ",17)
	var choices:Array=mapped.actions
	for i:int in range(choices.size()):
		var y:=114+40*i
		var sel:bool=mapped.selection==i
		if sel:draw_rect(Rect2(495,y,282,37),SAFE,false,2)
		word(Vector2(505,y+25),("› " if sel else "  ")+choices[i].label,15,INK if choices[i].enabled else SOFT)
	word(Vector2(23,535),"Здоровье: %s    Заряд Нити: %s    Ящик: %s"%[data.hp,data.charge,{"at_cache":"в тайнике","carried":"у вас","extracted":"вынесен"}.get(data.cargo,"—")],17)
	word(Vector2(24,565),hint if not hint.is_empty() else "↑/↓ или крестовина: выбор   ·   Enter/A: действие   ·   Esc/B: выход",14,SAFE)
