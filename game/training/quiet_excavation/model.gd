extends RefCounted
const WALK={"exit":["ledge","cover_w"],"ledge":["exit","crossing"],"crossing":["ledge","lift_top","grate_top"],"grate_top":["crossing"],"cover_w":["exit","cover_e"],"cover_e":["cover_w","lift_top"],"lift_top":["crossing","cover_e"],"cache":["lift_base"],"lift_base":["cache"]}
const PATROL={"watch":"grate_top","grate_top":"crossing","crossing":"ledge","ledge":"crossing"}
const CRATE="cache_crate"
static func initial(attempt:int)->Dictionary:
	return {"attempt":attempt,"t":0,"p":"ledge","g":"watch","gate":false,"cargo":"at_cache","hp":12,"charge":6,"anchor":{}}
static func reject(s:Dictionary)->Dictionary:return {"ok":false,"s":s,"events":[]}
static func advance(s:Dictionary,k:String,v:Variant,attempt:int,room:String)->Dictionary:
	if attempt!=s.attempt or room!="quiet_excavation_graybox_1" or s.cargo=="extracted" or int(s.hp)<=0 or int(s.t)>=48:return reject(s)
	var b:=s.duplicate(true)
	var tm:int=s.t+1
	if not b.anchor.is_empty() and tm>=b.anchor.expires:b.anchor={}
	var events:Array=[]
	match k:
		"wait":pass
		"walk":
			if not v is String or v not in WALK[s.p]:return reject(s)
			b.p=v
		"drop":
			if s.p!="ledge":return reject(s)
			b.p="cache"
		"take":
			if s.p!="cache" or s.cargo!="at_cache" or v!=CRATE:return reject(s)
			b.cargo="carried"
			events.append(["take",CRATE])
		"anchor":
			if s.p!="ledge" or not b.anchor.is_empty() or s.charge<2:return reject(s)
			b.anchor={"room":room,"attempt":attempt,"at":"ledge","ready":tm+2,"expires":tm+10}
			b.charge-=2
		"return":
			if b.anchor.is_empty() or b.anchor.room!=room or b.anchor.attempt!=attempt or b.anchor.at!="ledge" or tm<b.anchor.ready or s.p not in ["cache","lift_base"] or s.cargo!="carried":return reject(s)
			b.p=b.anchor.at
			b.anchor={}
		"lift":
			if s.p!="lift_base" or s.gate:return reject(s)
			b.p="lift_top"
			b.gate=true
			events.append(["grate_opened"])
		"exit":
			if s.p!="exit" or s.cargo!="carried" or v!=CRATE:return reject(s)
			b.cargo="extracted"
			b.anchor={}
			events.append(["extracted",CRATE])
		_:return reject(s)
	if s.g!="watch" or b.gate:
		b.g=PATROL[s.g]
		events.append(["guard_walk",s.g,b.g])
	if b.p==b.g or (b.p==s.g and b.g==s.p and s.p!=b.p):
		b.hp-=6
		events.append(["contact",6])
	b.t=tm
	return {"ok":true,"s":b,"events":events}
