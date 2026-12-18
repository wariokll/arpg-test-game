extends RefCounted
## Rebuilds one isolated RAM attempt from typed input. Does not grant loot or persist.
const M:=preload("./model.gd")
const ROOM:="quiet_excavation_graybox_1"
const RULE:="quiet-excavation-replay/1:model:e2a10ee471b077e2b0589e2decc3c140d10394ea"
const NO_ARG:=["wait","drop","anchor","return","lift"]
var _attempt:int
func _init(attempt:int)->void:
	_attempt=attempt
func scope()->Array:
	return [RULE,ROOM,_attempt]
func no(reason:String,t:int=0)->Dictionary:
	return {"ok":false,"error":reason,"t":t,"events":[]}
func validate(packet:Variant)->Dictionary:
	if not packet is Dictionary or packet.size()!=2 or not packet.get("frames") is Array or not packet.get("scope") is Array:
		return no("packet_shape")
	var pin:Array=packet.scope
	if _attempt<=0 or pin.size()!=3 or typeof(pin[0])!=TYPE_STRING or typeof(pin[1])!=TYPE_STRING or typeof(pin[2])!=TYPE_INT or pin!=scope():
		return no("scope")
	var frames:Array=packet.frames
	if frames.is_empty() or frames.size()>48:return no("length")
	var s:=M.initial(_attempt)
	var events:Array=[]
	var taken:=false
	var extracted:=false
	for i:int in range(frames.size()):
		var t:=i+1
		var row:Variant=frames[i]
		if not row is Array or row.size()!=3 or typeof(row[0])!=TYPE_INT or row[0]!=t or typeof(row[1])!=TYPE_STRING or typeof(row[2])!=TYPE_STRING:
			return no("frame_shape",t)
		var k:String=row[1]
		var arg:String=row[2]
		if (k in NO_ARG and arg!="") or (k in ["take","exit"] and arg!=M.CRATE) or (k not in NO_ARG and k not in ["walk","take","exit"]):
			return no("frame_arg",t)
		var r:=M.advance(s,k,arg,_attempt,ROOM)
		if not r.ok or r.s.t!=t:return no("transition",t)
		s=r.s
		for e:Array in r.events:
			if e[0]=="take":
				if taken or e!=["take",M.CRATE]:return no("take_event",t)
				taken=true
			if e[0]=="extracted":
				if extracted or not taken or e!=["extracted",M.CRATE]:return no("extract_event",t)
				if t!=frames.size():return no("terminal_suffix",t)
				extracted=true
			events.append([t,e.duplicate(true)])
	if not extracted or s.cargo!="extracted" or s.hp<=0:return no("nonterminal",s.t)
	return {"ok":true,"error":"","t":s.t,"state":s.duplicate(true),"events":events}
