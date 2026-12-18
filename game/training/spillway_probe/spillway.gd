extends RefCounted
## Isolated transit prototype, no route or campaign state.
const C:=preload("res://core/combat/fixture_combat.gd")
const HALF_X:=576
const HALF_Y:=144
const FIRST:=25
const PERIOD:=36
const ACTIVE:=4
const WARN:=24
const DAMAGE:=6
static func initial(origin:String)->Dictionary:
	var mover:=C.initial_state(origin)
	if mover.is_empty():return {}
	mover.x=-HALF_X
	return {"body":mover,"contact_on":-1,"result":"running"}
static func water(t:int)->Dictionary:
	var on:=FIRST
	if t>=FIRST:
		@warning_ignore("integer_division")
		var cycle:int=(t-FIRST)/PERIOD
		on+=cycle*PERIOD
		if t>=on+ACTIVE:on+=PERIOD
	var announced:=0 if on==FIRST else on-WARN
	var phase:="active" if on<=t and t<on+ACTIVE else ("warning" if announced<=t else "calm")
	return {"phase":phase,"announced":announced,"zone":{"shape":"strip","x":0,"y":0,"half_x":264,"half_y":96,"from_tick":on,"until_tick":on+ACTIVE}}
static func projection(s:Dictionary)->Dictionary:
	var d:Dictionary=s.body
	return {"x":d.x,"y":d.y,"hp":d.hp,"tick":d.tick,"water":water(d.tick),"exit_min_x":552,"exit_half_y":24,"result":s.result,"dash_ready":d.dash_ready}
static func deny(s:Dictionary,err:String)->Dictionary:
	return {"ok":false,"state":s.duplicate(true),"error":err,"events":[]}
static func advance(old:Dictionary,f:Variant)->Dictionary:
	if old.get("result")!="running" or not old.get("body") is Dictionary or not C._valid_snapshot(old.body):
		return deny(old,"closed_or_invalid")
	var why:=C._validate_frame(old.body,f)
	if why!="":return deny(old,why)
	if f.action_bits not in [0,C.DASH]:return deny(old,"only_transit_controls")
	var s:=old.duplicate(true)
	var d:Dictionary=s.body
	var t:int=f.tick
	var before:=Vector2i(d.x,d.y)
	var events:Array=[]
	d.tick=t
	C._input(d,f,events)
	d.x=clampi(d.x,-HALF_X,HALF_X)
	d.y=clampi(d.y,-HALF_Y,HALF_Y)
	if t<d.dash_until and Vector2i(d.x,d.y)==before:
		d.dash_until=t
		d.dash_x=0
		d.dash_y=0
		if not events.is_empty() and events.back().kind=="dash":events.pop_back()
		events.append({"kind":"dash_blocked","tick":t})
	var w:=water(t)
	var z:Dictionary=w.zone
	if w.phase=="active" and s.contact_on!=z.from_tick and C.contains(z,d.x,d.y):
		s.contact_on=z.from_tick
		var damage:=0 if t<d.dash_until else mini(DAMAGE,d.hp)
		d.hp-=damage
		events.append({"kind":"water_evaded" if damage==0 else "water_hit","tick":t,"window":z.from_tick,"damage":damage})
	if d.hp==0:s.result="death"
	elif d.x>=552 and absi(d.y)<=24:s.result="crossed"
	elif t==C.MAX_TICK:s.result="timeout"
	if s.result!="running":events.append({"kind":"end","tick":t,"result":s.result})
	return {"ok":true,"state":s,"error":"","events":events}
