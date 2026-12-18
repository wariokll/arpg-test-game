extends RefCounted
## Pure prototype playback; no history admission or route rewards.
const S:=preload("./spillway.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
static func deny(error:String,tick:int=0)->Dictionary:
	return {"ok":false,"error":error,"tick":tick,"trace":[]}
static func report(s:Dictionary)->Dictionary:
	var p:=S.projection(s)
	if p.result in ["timeout","running"]:p.result="incomplete"
	return p
static func replay(origin:Variant,frames:Variant)->Dictionary:
	if typeof(origin)!=TYPE_STRING or origin not in ["counter","trapper"]:
		return deny("origin")
	if not frames is Array or frames.size()>C.MAX_TICK:return deny("length_or_shape")
	var s:=S.initial(origin)
	var trace:Array=[]
	for i:int in range(frames.size()):
		var t:=i+1
		if s.result!="running":return deny("post_terminal",t)
		var f:Variant=frames[i]
		if not f is Dictionary or f.size()!=C.FRAME_KEYS.size():return deny("frame_shape",t)
		for k:Variant in f:
			if typeof(k)!=TYPE_STRING or k not in C.FRAME_KEYS:return deny("frame_shape",t)
		for k:String in C.FRAME_KEYS:
			if typeof(f.get(k))!=TYPE_INT:return deny("frame_field",t)
		if f.aim_x==0 and f.aim_y==0:return deny("physical_aim",t)
		var r:=S.advance(s,f)
		if not r.ok:return deny(r.error,t)
		s=r.state
		var events:Array=r.events.duplicate(true)
		for row:Dictionary in events:
			if row.kind=="end" and row.get("result")=="timeout":row.result="incomplete"
		trace.append({"view":report(s),"events":events})
	var last:=report(s)
	return {"ok":true,"error":"","tick":last.tick,"result":last.result,"view":last,"trace":trace}
