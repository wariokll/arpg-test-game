extends RefCounted
## Pure screen-cue controller. Has no path to Core, Authority, equip or source snapshot.
const LIGHT:=1
const GUARD:=4
const PLACE:=8
const VISIBLE_KEYS:=["frame","pose","enemy","warning_tenths","warning_zone","reply_shown","mine_shown","active"]
const AXES:=[Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),
	Vector2i(-1,0),Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1)]

static func blank() -> Dictionary:
	return {"guard_due":-1,"reply_due":-1,"placement_due":-1,"placement_turn":0,"reply_turn":0,"reply_seen":false,
		"guard_seen":false,"careful_approach":false,"mine_seen":false,"mine_px_deadline":-1,"last_axis":Vector2i(1,0),
		"counts":{"guard":0,"reply":0,"mine":0},"errors":{"delay_applied":0,"direction_applied":0,
			"guard_commands":0,"reply_commands":0,"mine_commands":0,"flank_steps":0}}

static func pick(seed:int,channel:String,index:int,purpose:String) -> int:
	return ("visible-v1/%d/%s/%d/%s"%[seed,channel,index,purpose]).sha256_text().left(8).hex_to_int()

static func decision(seed:int,channel:String,mem:Dictionary) -> Dictionary:
	var i:int=mem.counts[channel]
	mem.counts[channel]+=1
	var delay:=0
	var turn:=0
	if pick(seed,channel,i,"reaction-rank")%100<25:
		delay=1+pick(seed,channel,i,"reaction-size")%3
	if channel!="guard" and pick(seed,channel,i,"direction-rank")%100<20:
		turn=1 if pick(seed,channel,i,"direction-sign")%2==0 else -1
	return {"delay":delay,"turn":turn}

static func turn(v:Vector2i,k:int) -> Vector2i:
	return AXES[posmod(AXES.find(v)+k,8)]

static func sign_dir(p:Vector2i) -> Vector2i:
	var out:=Vector2i(signi(p.x),signi(p.y))
	return out if out!=Vector2i.ZERO else Vector2i(1,0)

static func visible_valid(o:Dictionary) -> bool:
	return o.size()==VISIBLE_KEYS.size() and o.has_all(VISIBLE_KEYS) and o.frame is int and o.enemy is Vector2i 		and o.pose in ["approach","telegraph","strike","recover","relocate"] and o.warning_tenths is int 		and o.reply_shown is bool and o.mine_shown is bool and o.active is bool and o.warning_zone is Dictionary 		and (o.warning_zone.is_empty() or (o.warning_zone.size()==3 and o.warning_zone.has_all(["shape","on_marker","away"])))

static func tick(o:Dictionary,orig:String,seed:int,mem:Dictionary) -> Dictionary:
	if not visible_valid(o): return {}
	var now:int=o.frame+1
	var aim:=sign_dir(o.enemy)
	var f:={"tick":now,"actor_id":1,"move_x":0,"move_y":0,"aim_x":aim.x,"aim_y":aim.y,"action_bits":0}
	if not o.active: return f
	if orig=="counter":
		if o.reply_shown:
			if not mem.reply_seen:
				var d:=decision(seed,"reply",mem)
				mem.reply_seen=true
				mem.reply_due=now+d.delay
				mem.reply_turn=d.turn
				mem.reply_delay=d.delay
			if now==mem.reply_due:
				aim=turn(aim,mem.reply_turn)
				f.aim_x=aim.x
				f.aim_y=aim.y
				f.action_bits=LIGHT
				mem.errors.reply_commands+=1
				mem.errors.direction_applied+=int(mem.reply_turn!=0)
				mem.errors.delay_applied+=int(mem.reply_delay>0)
		else:
			mem.reply_seen=false
		if o.pose=="telegraph":
			if o.warning_tenths==1 and not mem.guard_seen:
				var d:=decision(seed,"guard",mem)
				mem.guard_seen=true
				mem.guard_due=now+5+d.delay
				mem.guard_delay=d.delay
		else:
			mem.guard_seen=false
		# A slight delay is allowed after the marker turns solid. No guessed timer from a nonexistent warning.
		if mem.guard_due==now and f.action_bits==0 and o.pose in ["telegraph","strike"]:
			f.action_bits=GUARD
			mem.errors.guard_commands+=1
			mem.errors.delay_applied+=int(mem.guard_delay>0)
		return f
	if o.mine_shown:
		if not mem.mine_seen:
			mem.mine_seen=true
			mem.mine_px_deadline=now+4
	else:
		mem.mine_seen=false
		mem.mine_px_deadline=-1
	if o.pose=="approach":
		if not mem.careful_approach:
			mem.careful_approach=true
			mem.placement_due=-1
		if not o.mine_shown and mem.placement_due<0 and maxi(absi(o.enemy.x),absi(o.enemy.y))>=352:
			var d:=decision(seed,"mine",mem)
			mem.placement_due=now+d.delay
			mem.placement_turn=d.turn
			mem.placement_delay=d.delay
		if not o.mine_shown and mem.placement_due==now:
			aim=turn(aim,mem.placement_turn)
			f.aim_x=aim.x
			f.aim_y=aim.y
			f.action_bits=PLACE
			mem.last_axis=aim
			mem.errors.mine_commands+=1
			mem.errors.direction_applied+=int(mem.placement_turn!=0)
			mem.errors.delay_applied+=int(mem.placement_delay>0)
	else:
		mem.careful_approach=false
	if not o.warning_zone.is_empty() and o.warning_zone.on_marker:
		f.move_x=o.warning_zone.away.x
		f.move_y=o.warning_zone.away.y
	elif o.mine_shown and now<=mem.mine_px_deadline:
		var b:Vector2i=mem.last_axis
		f.move_x=-b.y
		f.move_y=b.x
		mem.errors.flank_steps+=1
	return f
