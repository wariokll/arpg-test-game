extends "./quarry_holdout_runner.gd"
## New engineering seeds 8301..8399 only. Runtime and holdout are unchanged.
const Shape = preload("res://core/combat/signature_rules.gd")
var approach_mode := "plain"
const ARMS := ["plain","geometry","axis_only","timing_only"]

func compass(dx:int,dy:int) -> Vector2i:
	var best:=Vector2i(1,0)
	var dot:=-1
	var norm:=1
	for v in ORDERS:
		var candidate:int=dx*v.x+dy*v.y
		var candidate_norm:int=v.length_squared()
		if candidate>=0 and (dot<0 or candidate*candidate*norm>dot*dot*candidate_norm):
			best=v
			dot=candidate
			norm=candidate_norm
	return best

func counsel(s:Dictionary,f:Dictionary,book:Dictionary,aux:Dictionary,report:Dictionary) -> void:
	var axis:=approach_mode in ["geometry","axis_only"]
	var timing:=approach_mode in ["geometry","timing_only"]
	if s.archetype=="counter":
		if f.action_bits!=C.LIGHT or f.tick>=s.riposte_until: return
		var aim:=compass(s.enemy_x-s.x,s.enemy_y-s.y)
		if timing:
			# Spend no extra window: if outside ordinary reach, step toward the known target
			# on the same permitted frame. A wrong aim in this attempt remains wrong.
			var dx:int=s.enemy_x-s.x
			var dy:int=s.enemy_y-s.y
			if dx*dx+dy*dy>C.MELEE_REACH*C.MELEE_REACH:
				f.move_x=aim.x
				f.move_y=aim.y
				report.reach_steps+=1
		if axis:
			f.aim_x=aim.x
			f.aim_y=aim.y
			angle(f,book.follow.get("angle",0))
			report.axis_inputs+=1
		return
	if f.action_bits==C.PLACE:
		aux.aim=Vector2i(f.aim_x,f.aim_y)
		aux.sent=f.tick
	if s.phase!="approach" or f.move_x!=0 or f.move_y!=0:
		return
	var actual:int=s.mine_placed
	if axis and actual>=1 and actual==aux.sent and f.tick<=actual+5:
		# Use the actual placed orientation (including any error), not an unobserved one.
		var v:Vector2i=aux.aim
		f.move_x=-v.y
		f.move_y=v.x
		report.lure_steps+=1
	elif timing and actual>=1 and f.tick>actual+5 and f.tick<=actual+Shape.FAN_ARM_TICKS:
		# Same retreat on both relics. When the observed target closes inside a
		# fixed buffer, take a backward step while the fixed clock warms up.
		var dx:int=s.enemy_x-s.x
		var dy:int=s.enemy_y-s.y
		if dx*dx+dy*dy<=(Shape.FAN_RANGE+144)*(Shape.FAN_RANGE+144):
			var a:=compass(dx,dy)
			f.move_x=-a.x
			f.move_y=-a.y
			report.warmup_steps+=1

func inspect_geometry(before:Dictionary,after:Dictionary,f:Dictionary,rule:String,r:Dictionary) -> void:
	if before.archetype=="counter":
		if f.action_bits!=C.LIGHT or f.tick>=before.riposte_until or f.tick<before.light_ready: return
		var dx:int=after.enemy_x-after.x
		var dy:int=after.enemy_y-after.y
		var sq:=dx*dx+dy*dy
		r.follow_inputs+=1
		r.outside_melee+=int(sq>C.MELEE_REACH*C.MELEE_REACH)
		r.outside_pulse+=int(sq>Shape.PULSE_RANGE*Shape.PULSE_RANGE)
		if sq<=Shape.PULSE_RANGE*Shape.PULSE_RANGE and not Shape.pulse_contains(dx,dy,f.aim_x,f.aim_y):
			r.inside_pulse_off_axis+=1
		return
	if before.mine_placed<0 or rule!=Shape.TRAP: return
	var old_dx:int=before.enemy_x-before.mine_x
	var old_dy:int=before.enemy_y-before.mine_y
	var dx2:int=after.enemy_x-before.mine_x
	var dy2:int=after.enemy_y-before.mine_y
	var ax:int=before.mine_aim_x
	var ay:int=before.mine_aim_y
	var entered:=not Shape.fan_contains(old_dx,old_dy,ax,ay) and Shape.fan_contains(dx2,dy2,ax,ay)
	if entered:
		if f.tick<=before.mine_placed+Shape.FAN_ARM_TICKS: r.lobe_prearm_entries+=1
		else: r.lobe_armed_entries+=1
	var old_circle:=old_dx*old_dx+old_dy*old_dy<=Shape.FAN_RANGE*Shape.FAN_RANGE
	var circle:=dx2*dx2+dy2*dy2<=Shape.FAN_RANGE*Shape.FAN_RANGE
	var along:=dx2*ax+dy2*ay
	var across:=absi(dx2*ay-dy2*ax)
	if not old_circle and circle and along>0 and across*2<along: r.open_centre_entries+=1

func build_fight(t:Dictionary, seed_value:int, controller:String) -> Dictionary:
	if t.encounter!="quarry_boss" or controller=="reference": return super.build_fight(t,seed_value,controller)
	var rules:=Policy.decode_ticket(t.origin,t)
	if not expect(rules.ok,"actual authorized live rule"): return {}
	var s:=C.initial_state(t.origin,t.encounter,t.get("threat",0),rules.rule_ids)
	if not expect(not s.is_empty(),"known Core state"): return {}
	var frames:=[]
	var phases:=[]
	var aux:={"aim":Vector2i(1,0),"sent":-1}
	var diag:={"lure_steps":0,"warmup_steps":0,"reach_steps":0,"axis_inputs":0,"follow_inputs":0,
		"outside_melee":0,"outside_pulse":0,"inside_pulse_off_axis":0,"open_centre_entries":0,
		"lobe_prearm_entries":0,"lobe_armed_entries":0}
	var meters:={"guard_offers":0,"follow_offers":0,"mine_offers":0,"dropped":0,"delayed":0,"angled":0,
		"move_deferred":0,"lane_offers":0,"lane_frames":0,"guard_late_sent":0,"follow_aim_frames":0,"mine_late_sent":0,
		"mine_aim_sent":0,"parry":0,"place":0,"mine_hit":0,"player_hits":0,"riposte":0,"light":0}
	var book:={"guard":{},"follow":{},"mine":{},"approach":false,"lane":{}}
	var dmg:=0
	var profile_dmg:=0
	var opportunities:=0
	var event_hash:=""
	while s.outcome=="running" and s.tick<C.MAX_TICK:
		var f:=perturb(s,seed_value,controller,book,meters)
		if approach_mode!="plain": counsel(s,f,book,aux,diag)
		var tested:=C.step(s,f)
		if not expect(tested.ok,"valid geometry-aware InputFrame"): return {}
		frames.append(f)
		var next:Dictionary=tested.state
		inspect_geometry(s,next,f,rules.rule_ids[0] if not rules.rule_ids.is_empty() else "",diag)
		s=next
		if not s.boss_phase in phases: phases.append(s.boss_phase)
		if not tested.events.is_empty(): event_hash=A.digest([event_hash,tested.events])
		for e in tested.events:
			if (t.origin=="counter" and e.kind=="parry") or (t.origin=="trapper" and e.kind=="place"):
				opportunities+=1
			if e.kind=="damage" and e.target==C.ENEMY:
				dmg+=e.amount
				if (t.origin=="counter" and e.skill_id=="riposte") or (t.origin=="trapper" and e.skill_id=="mine" and "prearmed" in e.tags):
					profile_dmg+=e.amount
	var row:={"tape":frames,"sha":A.digest(frames),"outcome":s.outcome,"dmg":dmg,"profile_dmg":profile_dmg,
		"opportunities":opportunities,"phases":phases,"event_sha":event_hash,"boss_hp":s.enemy_hp,"player_hp":s.hp}
	if not expect(s.outcome in ["victory","death","draw"],"natural terminal"): return {}
	var plain_rng:=A.digest(["inputs-v1",t.origin,controller,seed_value])
	_last_diagnostic={"mode":approach_mode,"base_rank_domain":plain_rng,"diag":diag,"meter":meters,
		"frame_sha":row.sha,"terminal":s.outcome,"boss_ticks":s.tick}
	return row

var _last_diagnostic:Dictionary={}

func execute_engineering(first:int,last:int) -> bool:
	var gear:=items_for_fixture()
	if gear.is_empty(): return false
	for orig in ARCHETYPES:
		var stock:=A.blank(M.new_pair(raw,"geometry_engineer",gear.values()))
		var qualified:=voyage(stock,6001,orig,"quarry_qualify",0,{},"","direct","reference")
		if qualified.is_empty() or not expect(victor(qualified,"quarry_qualify")==1,"actual clearance"):
			return false
		for seed in range(first,last+1):
			for tier in [0,1]:
				for mode in ARMS:
					approach_mode=mode
					for kit in ["neutral","profile"]:
						var base:Variant=selected_base(orig,kit)
						var id:="quarry_geometry_eng_%d"%seed
						var choice:={"relic_1":gear[base].instance_id}
						_last_diagnostic={}
						var standard:=voyage(qualified.state,seed,orig,id,tier,choice,"","direct",spec.input.primary[orig])
						if standard.is_empty(): return false
						var log_row:Dictionary=standard.log
						var active:Array=standard.active
						if not expect(log_row.boss_reached and not _last_diagnostic.is_empty() and
								active.size()==int(kit=="profile"),"both actual equipped arms reach valid boss with exact rules"):
							return false
						var taken:Dictionary=standard.loadout
						var signature_hash:=A.digest([taken.rating,taken.raw_rating,taken.base_stats,taken.capacity_used,
							taken.activation_surcharge,taken.equipped.relic_1.explicit_rolls])
						var row:={"seed":seed,"class":orig,"tier":tier,"strategy":mode,"kit":kit,"base":base,
							"budget_sha":signature_hash,"graph_sha":A.digest(standard.graph),"rules":active,
							"boss_damage":log_row.boss_damage_total,"profile_damage":log_row.boss_profile_damage,
							"opportunities":log_row.profile_opportunities,"verdict":_last_diagnostic.terminal,
							"boss_phase_count":log_row.boss_phases.size(),"trace":log_row.command_chain}
						row.merge(_last_diagnostic)
						print("GEOMETRY_ENGINEERING "+JSON.stringify(row))
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 or not args[1].is_valid_int() or not args[2].is_valid_int():
		printerr("pass frozen manifest and new engineering bounds 8301–8399")
		quit(2); return
	var first:=int(args[1])
	var last:=int(args[2])
	if first<8301 or last>8399 or last<first:
		printerr("no held-out launches permitted")
		quit(2); return
	manifest_sha=FileAccess.get_sha256(args[0])
	if manifest_sha!="50cd329e13206af0343d5abf9760e518f223063fc8291fed01561bdef13e13a8":
		quit(2); return
	spec=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var ok:=execute_engineering(first,last)
	if ok and problems==0: print("GEOMETRY ENGINEERING PASS")
	quit(0 if ok and problems==0 else 1)
