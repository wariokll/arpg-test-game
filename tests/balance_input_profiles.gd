extends "./balance_live_boss.gd"
## These are predeclared control-error models, NOT estimated human skills.
const TRAIN_FIRST := 6101
const TRAIN_LAST := 6112
const LANE_FIRST := 6201
const LANE_LAST := 6212
const LANE_PROFILES := {"lane_limited":["limited",12], "lane_mixed":["intermittent",24],
	"lane_frequent":["frequent",42], "only_lane":["only_angle",24]}
const ORDERS := [Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),
	Vector2i(-1,0),Vector2i(-1,-1),Vector2i(0,-1),Vector2i(1,-1)]
# Delay: percentage of events that react late, then max late ticks (base action if 0).
# Drop: per opportunity, not per frame. Angle: max steps of 45 degrees.
# Move: warning-to-response lag (not artificial movement or hitbox changes).
const LEVELS := {
	"reference":    {"delay":0,  "guard":0,"follow":0,"mine":0, "drop":0, "angle":0, "angle_steps":0,"move":0},
	"limited":      {"delay":20, "guard":2,"follow":2,"mine":4, "drop":4, "angle":12,"angle_steps":1,"move":2},
	"intermittent": {"delay":35, "guard":3,"follow":4,"mine":9, "drop":8, "angle":20,"angle_steps":2,"move":5},
	"frequent":     {"delay":50, "guard":5,"follow":8,"mine":16,"drop":17,"angle":30,"angle_steps":3,"move":8},
	"walk_light":   {"delay":0,  "guard":0,"follow":0,"mine":0, "drop":0, "angle":0, "angle_steps":0,"move":0},
	"only_delay":   {"delay":35, "guard":3,"follow":4,"mine":9, "drop":0, "angle":0,"angle_steps":0,"move":5},
	"only_angle":   {"delay":0,  "guard":0,"follow":0,"mine":0, "drop":0, "angle":20,"angle_steps":2,"move":0},
	"only_drop":    {"delay":0,  "guard":0,"follow":0,"mine":0, "drop":8, "angle":0, "angle_steps":0,"move":0}
}

func bits(seed:int, channel:String, ordinal:int, purpose:String) -> int:
	# Common random ranks across tiers/profiles/gear. Independent channels and opportunities.
	return ("inputs-v1/%d/%s/%d/%s"%[seed,channel,ordinal,purpose]).sha256_text().left(8).hex_to_int()

func decision(seed:int, channel:String, ordinal:int, limit:int, config:Dictionary) -> Dictionary:
	var delay:=0
	var angle:=0
	if limit>0 and bits(seed,channel,ordinal,"delay-rank")%100<int(config.delay):
		delay=1+bits(seed,channel,ordinal,"delay-size")%limit
	if config.angle_steps>0 and bits(seed,channel,ordinal,"angle-rank")%100<int(config.angle):
		angle=1+bits(seed,channel,ordinal,"angle-size")%int(config.angle_steps)
		if bits(seed,channel,ordinal,"angle-sign")%2==1: angle=-angle
	return {"delay":delay,"angle":angle,"drop":bits(seed,channel,ordinal,"drop")%100<int(config.drop)}

func angle(f:Dictionary, steps:int) -> void:
	var j:=ORDERS.find(Vector2i(f.aim_x,f.aim_y))
	if j>=0:
		var vec:Vector2i=ORDERS[posmod(j+steps,ORDERS.size())]
		f.aim_x=vec.x
		f.aim_y=vec.y

func consider(book:Dictionary,meter:Dictionary,channel:String,start:int,seed:int,config:Dictionary) -> Dictionary:
	if book[channel].get("start",-1)!=start:
		var ordinal:int=meter[channel+"_offers"]
		var d:=decision(seed,channel,ordinal,config[channel],config)
		d.start=start
		d.sent=false
		book[channel]=d
		meter[channel+"_offers"]+=1
		meter.dropped+=int(d.drop)
		meter.delayed+=int(d.delay>0)
		meter.angled+=int(d.angle!=0 and channel!="guard")
	return book[channel]

func perturb(s:Dictionary,seed:int,profile:String,book:Dictionary,meter:Dictionary) -> Dictionary:
	if profile=="walk_light": return input_frame(s,true)
	var cfg_name:String=LANE_PROFILES[profile][0] if LANE_PROFILES.has(profile) else profile
	var config:Dictionary=LEVELS[cfg_name].duplicate()
	if profile=="only_lane": config.angle=0
	var f:=input_frame(s,false)
	if profile=="reference": return f
	var t:int=f.tick
	var zone:=C.hazard(s)
	f.action_bits=0
	if s.archetype=="counter":
		if s.phase in ["warning","active"]:
			var d:=consider(book,meter,"guard",s.warn_tick,seed,config)
			if not d.drop and not d.sent and t==zone.from_tick+d.delay:
				d.sent=true
				f.action_bits=C.GUARD
				meter.guard_late_sent+=int(d.delay>0)
		if t<s.riposte_until:
			var q:=consider(book,meter,"follow",s.riposte_until,seed,config)
			if not q.drop and t>=s.riposte_until-8+q.delay and s.phase!="active" and f.action_bits==0:
				f.action_bits=C.LIGHT
				angle(f,q.angle)
				meter.follow_aim_frames+=int(q.angle!=0)
	else:
		var span:=maxi(absi(s.enemy_x-s.x),absi(s.enemy_y-s.y))
		if s.phase=="approach":
			if not book.approach:
				book.approach=true
				book.mine={}
			if s.mine_placed<0 and t>=s.mine_ready and (not book.mine.is_empty() or span>340):
				var start:int=book.mine.get("start",t)
				var d:=consider(book,meter,"mine",start,seed,config)
				if not d.drop and not d.sent and t>=start+d.delay:
					d.sent=true
					f.action_bits=C.PLACE
					angle(f,d.angle)
					meter.mine_late_sent+=int(d.delay>0)
					meter.mine_aim_sent+=int(d.angle!=0)
		else:
			book.approach=false
		# Separate conditional axis: swap the chosen movement axis for one published strip.
		# Once read, keep that interpretation for this opportunity even if the player moves.
		if LANE_PROFILES.has(profile) and zone.get("shape","")=="strip":
			if book.lane.get("warning",-1)!=s.warn_tick:
				var rank:=bits(seed,"strip",meter.lane_offers,"lane-rank")%100
				book.lane={"warning":s.warn_tick,"wrong":rank<int(LANE_PROFILES[profile][1])}
				meter.lane_offers+=1
			if book.lane.wrong and (f.move_x!=0 or f.move_y!=0) and s.phase in ["warning","active"]:
				var old_x:int=f.move_x
				f.move_x=f.move_y
				f.move_y=old_x
				meter.lane_frames+=1
		# Delayed reading of an actual telegraph; no omniscient future damage query.
		if s.phase in ["warning","active"] and t<s.warn_tick+int(config.move):
			if f.move_x!=0 or f.move_y!=0: meter.move_deferred+=1
			f.move_x=0
			f.move_y=0
	return f

func simulate(at:Dictionary, seed:int, profile:String) -> Dictionary:
	var ticket:=A.ticket(at)
	var s:=C.initial_state(ticket.origin,ticket.encounter,ticket.get("threat",0))
	if not expect(not s.is_empty() and not s.has("active_signature"),"neutral live route only"): return {}
	var frames:=[]
	var phases:=[]
	var meter:={"guard_offers":0,"follow_offers":0,"mine_offers":0,"dropped":0,"delayed":0,"angled":0,
		"move_deferred":0,"lane_offers":0,"lane_frames":0,"guard_late_sent":0,"follow_aim_frames":0,"mine_late_sent":0,"mine_aim_sent":0,"parry":0,"place":0,"mine_hit":0,"player_hits":0,"riposte":0,"light":0}
	var book:={"guard":{},"follow":{},"mine":{},"approach":false,"lane":{}}
	while s.outcome=="running" and s.tick<C.MAX_TICK:
		var f:=perturb(s,seed,profile,book,meter)
		var r:=C.step(s,f)
		if not expect(r.ok,"input rejected"): return {}
		frames.append(f)
		s=r.state
		if not s.boss_phase in phases: phases.append(s.boss_phase)
		for e in r.events:
			if e.kind=="parry": meter.parry+=1
			if e.kind=="place": meter.place+=1
			if e.kind=="damage":
				if e.target==C.PLAYER: meter.player_hits+=1
				else:
					if e.skill_id=="mine": meter.mine_hit+=1
					if e.skill_id=="riposte": meter.riposte+=e.amount
					if e.skill_id=="light": meter.light+=e.amount
	var settled:=dispatch(at,{"kind":"battle","run_id":ticket.run_id,"node":ticket.node,
		"challenge":ticket.challenge,"frames":frames})
	if settled.is_empty(): return {}
	var v:=A.view(settled)
	var expected_outcome:String={"victory":"boss_victory","death":"dead","draw":""}.get(s.outcome,"invalid")
	if not expect(v.outcome==expected_outcome and v.last_battle==s.outcome and
			v.contract_wins.has(ticket.run_id)==(s.outcome=="victory"),"authority authentic replay terminal"): return {}
	return {"seed":seed,"class":ticket.origin,"tier":ticket.get("threat",0),"mode":"",
		"profile":profile,"ticks":s.tick,"hp":s.hp,"boss_hp":s.enemy_hp,"phases":phases,"outcome":s.outcome,
		"frame_sha":A.digest(frames),"meter":meter}

func tier_ticket(pre:Dictionary,selected:Dictionary,orig:String,seed:int,tier:int) -> Dictionary:
	var run_id:="input_%d"%seed
	var cmd:={"kind":"launch","run_id":run_id,"seed":seed,"archetype":orig,
		"selection":selected,"insured":"","boss_rules":A.BOSS_RULES}
	if tier==1: cmd.threat_stamp={"policy":T.VERSION,"tier":1}
	var s:=dispatch(pre,cmd)
	if s.is_empty(): return {}
	var row:={"tier":tier,"ticks":0,"fights":[]}
	s=fight(enter(s,A.view(s).choices[0].id),row)
	if s.is_empty(): return {}
	s=enter(s,"beacon")
	if s.is_empty(): return {}
	var v:=A.view(s)
	s=dispatch(s,{"kind":"secure","run_id":run_id,"node":v.node,"choice":v.offers[0].instance_id})
	if s.is_empty(): return {}
	s=fight(enter(s,"gate"),row)
	if s.is_empty(): return {}
	return enter(s,"breach")

func trial(lanes:bool) -> bool:
	for orig in ARCHETYPES:
		var pre:=A.blank(M.new_pair(raw,"input_training"))
		var prior:=plan(6001,"input_qualify",orig,"fresh","elite",pre)
		if prior.is_empty(): return false
		var stock:Dictionary=prior.state
		var owned:Dictionary=A.view(stock).owned
		var ids:=owned.keys()
		ids.sort()
		var kit:={}
		for key in ids:
			var slot:="main_hand" if owned[key].base_id=="trail_staff" else "relic_1"
			var proposal:={slot:key}
			var probe:=T.from_verified_state(raw,stock,proposal,1)
			if probe.ok and probe.allowed:
				kit=proposal
				break
		if not expect(not kit.is_empty() and prior.milestone==1,"actual baseline clear + earned gear"): return false
		var seeds:=range(LANE_FIRST,LANE_LAST+1) if lanes else range(TRAIN_FIRST,TRAIN_LAST+1)
		for seed in seeds:
			for mode in ["empty0","equipped0","equipped1"]:
				var tier:=int(mode=="equipped1")
				var selected:=kit if mode!="empty0" else {}
				var ticket:=tier_ticket(stock,selected,orig,seed,tier)
				if ticket.is_empty(): return false
				var keys:=LEVELS.keys()
				if lanes and orig=="trapper": keys.append_array(LANE_PROFILES.keys())
				for key in keys:
					var item:=simulate(ticket,seed,key)
					if item.is_empty(): return false
					item.mode=mode
					print("INPUT TRAIN "+JSON.stringify(item))
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or args[0] not in ["train","train-lane"]:
		printerr("profile development only: pass -- train or train-lane")
		quit(2)
		return
	var ok:=trial(args[0]=="train-lane")
	if ok and problems==0: print("INPUT PROFILE TRAIN PASS")
	quit(0 if ok and problems==0 else 1)
