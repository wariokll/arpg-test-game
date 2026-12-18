extends RefCounted
## Separate V1 opcode for a new-profile opt-in. No V2 frame, stamp or WAL.
## Base Core and its historical InputFrame contract stay untouched.
const C:=preload("res://core/combat/fixture_combat.gd")
const S:=preload("res://core/expedition/signature_policy.gd")
const Ward:=preload("res://training/boss_ward/ward_replay.gd")
const Trail:=preload("res://training/boss_false_trail/trail_replay.gd")
const WARD:="ward_post"
const TRAIL:="false_trail"
const TRAIL_OPCODE:=32
const SCOPE:={WARD: {"origin":"counter","base":"echo_seal","rule":"counterpulse"}, TRAIL: {"origin":"trapper","base":"angle_lens","rule":"trap_fan"}}

static func choice(origin:Variant)->String:
	if typeof(origin)!=TYPE_STRING:return ""
	if origin=="counter":return WARD
	if origin=="trapper":return TRAIL
	return ""

static func matches_item(item:Variant,mode:String)->bool:
	return item is Dictionary and SCOPE.has(mode) and item.get("base_id")==SCOPE[mode].base and item.get("rule_ids")==[SCOPE[mode].rule]

static func option(mode:String)->String:
	return str(SCOPE.get(mode,{}).get("rule",""))

const VERSION:="quarry-earned-kit/3"
const JOURNAL:="expedition_journal_v2_earned_kit_3"
const STAMP_KEY:="ward_study_stamp"
const TICKET_KEY:="ward_study"
const ADMISSION_KEY:="ward_study_genesis"
const LOWER_PREFIX:="ward_study_"
const OPCODE:=16
const EARNED_KEY:="ward_study_extractions"
const SELECTED_KEY:="ward_study_selected"
const RELICS:=["relic_1","relic_2"]

# Only the accepted, explicit Lift branch calls this after its Meta op.
# Rebuilt from commands on every replay, not accepted from the UI or file.
static func remember_lift(s:Dictionary,receipt:Dictionary)->void:
	if not active_admission(s) or receipt.get("kind")!="evacuate":return
	var ids:Array=receipt.outcome.secured_now.duplicate()
	var landmark:Variant=receipt.outcome.landmark_choice
	if landmark is String and not landmark.is_empty() and not ids.has(landmark):
		ids.append(landmark)
	var owned:Dictionary=s.profile.payload.owned
	var witnessed:Dictionary=s.get(EARNED_KEY,{})
	for id:String in ids:
		var item:Variant=owned.get(id)
		var mode:=WARD if matches_item(item,WARD) else (TRAIL if matches_item(item,TRAIL) else "")
		if mode.is_empty() or item.get("instance_id")!=id or witnessed.has(id):
			continue
		witnessed[id]={"source_run":receipt.run_id,"lift_receipt":receipt.op_id,"item":id,
			"source":"pending" if receipt.outcome.secured_now.has(id) else "landmark"}
	if not witnessed.is_empty():s[EARNED_KEY]=witnessed

static func earned_selection(s:Dictionary,selection:Variant,mode:String=WARD)->Dictionary:
	if not active_admission(s) or not selection is Dictionary:return {}
	var owned:Dictionary=s.profile.payload.owned
	var witnessed:Dictionary=s.get(EARNED_KEY,{})
	for slot:String in RELICS:
		var id:Variant=selection.get(slot)
		if id is String and witnessed.has(id) and matches_item(owned.get(id),mode):
			var result:Dictionary=witnessed[id].duplicate(true)
			result["slot"]=slot
			return result
	return {}

const RULE_SHA:="b88ead9d3b6ae09ba16534d3a912a71a27a08417625d44de650e709c08e27a61"

static func profile_id_valid(id:String)->bool:
	var prefix:=LOWER_PREFIX if id.begins_with(LOWER_PREFIX) else "trail_study_"
	if not id.begins_with(prefix) or id.length()<=prefix.length() or id.length()>32:return false
	for c:String in id:
		if not "abcdefghijklmnopqrstuvwxyz0123456789_".contains(c):return false
	return true

static func stamp(mode:String=WARD)->Dictionary:
	if not SCOPE.has(mode):return {}
	return {"version":VERSION,"rule_sha":RULE_SHA,"proof_sha":Ward.manifest() if mode==WARD else Trail.manifest(),"skill":mode}

static func genesis_binding(profile_id:String,digest:String)->Dictionary:
	if not profile_id_valid(profile_id) or digest.length()!=64:return {}
	for ch:String in digest:
		if not "0123456789abcdef".contains(ch):return {}
	return {"profile_id":profile_id,"genesis_sha":digest}

static func _checked_binding(value:Variant)->Dictionary:
	if not value is Dictionary or not value.get("profile_id") is String or not value.get("genesis_sha") is String:
		return {}
	var bound:=genesis_binding(value.profile_id,value.genesis_sha)
	return bound if S._typed_equal(bound,value) else {}

static func active_admission(state:Dictionary)->bool:
	var bound:=_checked_binding(state.get(ADMISSION_KEY))
	return not bound.is_empty() and bound.profile_id==state.profile.payload.id

static func companion(bound:Dictionary,earned:Dictionary,mode:String=WARD)->Dictionary:
	var proof:=stamp(mode)
	proof["genesis"]=bound.duplicate(true)
	proof["earned"]=earned.duplicate(true)
	return proof

static func eligible(s:Dictionary,signature:Variant,mode:String=WARD)->bool:
	var marker:=stamp(mode)
	return active_admission(s) and not marker.is_empty() and S._typed_equal(signature,S.stamp()) and marker.proof_sha.length()==64 and RULE_SHA.length()==64

static func valid_earned(e:Variant)->bool:
	if not e is Dictionary or e.size()!=5 or not e.has_all(["source_run","lift_receipt","item","source","slot"]):return false
	if not e.item is String or e.item.length()!=64 or not e.lift_receipt is String or e.lift_receipt.length()!=67 \
			or not e.lift_receipt.begins_with("rt_") or not e.source_run is String or e.source_run.is_empty() \
			or e.source not in ["pending","landmark"] or e.slot not in RELICS:return false
	for c:String in e.item+e.lift_receipt.substr(3):
		if not "0123456789abcdef".contains(c):return false
	return true

static func initial(ticket:Dictionary)->Dictionary:
	if not ticket.get("origin") is String or not ticket.get("encounter") is String or not ticket.get("challenge") is String:
		return {}
	var base:=S.decode_ticket(ticket.origin,ticket)
	if not base.ok:return {}
	var core:=C.initial_state(ticket.origin,ticket.encounter,ticket.get("threat",0),base.rule_ids)
	if core.is_empty() or not ticket.has(TICKET_KEY):return core
	var offered:Variant=ticket[TICKET_KEY]
	var bound:=_checked_binding(offered.get("genesis")) if offered is Dictionary else {}
	var mode:=choice(ticket.origin)
	if (mode.is_empty() or ticket.encounter!="quarry_boss" or ticket.get("node")!="breach" \
		or ticket.has("threat") or base.rule_ids!=[option(mode)] \
		or bound.is_empty() or not valid_earned(offered.get("earned")) \
		or not S._typed_equal(offered,companion(bound,offered.earned,mode))
		or stamp(mode).proof_sha.length()!=64 or RULE_SHA.length()!=64):return {}
	if mode==WARD:core["ward_study"]={"ward":{},"energy":Ward.Charge,"ready_at":1,"held":false}
	else:core["trail_study"]={"marker":{},"energy":Trail.Charge,"ready_at":1,"held":false}
	return core

static func bind(ticket:Dictionary)->Dictionary:
	# Do not silently drop an unknown historical/private companion at a
	# consumer which already has the route-owned ticket.
	var fixed:=["run_id","node","challenge","origin","encounter"]
	if not ticket.has_all(fixed) or ticket.size()!=fixed.size()+int(ticket.has("threat"))+int(ticket.has(S.TICKET_KEY))+int(ticket.has(TICKET_KEY)):
		return {}
	for k:String in fixed:
		if typeof(ticket[k])!=TYPE_STRING or ticket[k].is_empty():return {}
	if ticket.challenge.length()!=64:return {}
	for ch:String in ticket.challenge:
		if not "0123456789abcdef".contains(ch):return {}
	if ticket.has("threat") and (typeof(ticket.threat)!=TYPE_INT or ticket.threat!=1):return {}
	var state:=initial(ticket)
	if state.is_empty():return {}
	var frozen:=ticket.duplicate(true)
	var mode:=snapshot_mode(state)
	var advance:=func(s:Dictionary,f:Variant)->Dictionary:
		if snapshot_mode(s)!=mode or s.get("archetype")!=frozen.origin or s.get("encounter","fixture")!=frozen.encounter \
				or s.get("threat",0)!=frozen.get("threat",0):
			return {"ok":false,"error":"combat_profile_mismatch"}
		return step(s,f)
	var matches:=func(current:Dictionary)->bool: return S._typed_equal(current,frozen)
	return {"initial":state,"advance":advance,"matches":matches,"skill":mode}

static func snapshot_mode(s:Dictionary)->String:
	if s.has("ward_study") and s.has("trail_study"):return "mixed"
	if s.has("ward_study"):return WARD if s.get("archetype")=="counter" and s.get("active_signature")=="counterpulse" else "mixed"
	if s.has("trail_study"):return TRAIL if s.get("archetype")=="trapper" and s.get("active_signature")=="trap_fan" else "mixed"
	return ""

static func step(previous:Dictionary,frame:Variant)->Dictionary:
	match snapshot_mode(previous):
		"":return C.step(previous,frame)
		TRAIL:return _trail_step(previous,frame)
		WARD:pass
		_:return {"ok":false,"error":"combat_profile_mismatch"}
	var stage:=previous.duplicate()
	var extra:Dictionary=stage.ward_study.duplicate(true)
	stage.erase("ward_study")
	if not frame is Dictionary:return {"ok":false,"error":"frame_shape"}
	var ward_edge:bool=typeof(frame.get("action_bits"))==TYPE_INT and frame.action_bits==OPCODE
	var neutral:Dictionary=frame.duplicate()
	if ward_edge:neutral["action_bits"]=0
	if not C._valid_snapshot(stage) or stage.outcome!="running":return {"ok":false,"error":"invalid_boss_state"}
	var invalid:=C._validate_frame(stage,neutral)
	if invalid!="":return {"ok":false,"error":invalid}
	var notes:Array[String]=[]
	var ward:Dictionary=extra.ward
	if not ward.is_empty() and frame.tick>=ward.expires:
		ward={}
		notes.append("ward_expired")
	if ward_edge and not extra.held:
		var p:=Ward.preview({"boss":stage,"ward":ward,"energy":extra.energy,"ready_at":extra.ready_at},Vector2i(frame.aim_x,frame.aim_y))
		if p.available:
			ward={"center":p.center,"facing":p.facing,"arms":p.arms,"expires":p.expires}
			extra.energy-=Ward.Cost
			extra.ready_at=frame.tick+Ward.Cooldown
			notes.append("ward_placed")
		else:
			notes.append("ward_unavailable")
	# Pure Ward geometry and Core, not the V2 combat codec or its state.
	var next:=Ward._hook(stage,neutral,ward,notes) if not ward.is_empty() and stage.phase in ["warning","active"] else C.step(stage,neutral)
	if not next.ok:return next
	extra["ward"]={} if next.get("spent",false) else ward
	extra["held"]=ward_edge
	next.state["ward_study"]=extra
	next["effects"]=notes
	return next

# Ordinary V1 frame -> the existing pure Trail geometry. No V2 codec or
# loaned outcome. Only a genuinely new static warning can spend the decoy.
static func _trail_step(previous:Dictionary,frame:Variant)->Dictionary:
	var core:=previous.duplicate()
	var extra:Dictionary=core.trail_study.duplicate(true)
	core.erase("trail_study")
	if not frame is Dictionary:return {"ok":false,"error":"frame_shape"}
	var edge:bool=typeof(frame.get("action_bits"))==TYPE_INT and frame.action_bits==TRAIL_OPCODE
	var neutral:Dictionary=frame.duplicate()
	if edge:neutral["action_bits"]=0
	if not C._valid_snapshot(core) or core.outcome!="running":return {"ok":false,"error":"invalid_boss_state"}
	var invalid:=C._validate_frame(core,neutral)
	if invalid!="":return {"ok":false,"error":invalid}
	if edge and frame.aim_x==0 and frame.aim_y==0:return {"ok":false,"error":"missing_aim"}
	var effects:Array[String]=[]
	var mark:Dictionary=extra.marker
	if not mark.is_empty() and frame.tick>=mark.expires:
		mark={}
		effects.append("trail_expired")
	if edge and not extra.held:
		var plan:=Trail.preview({"boss":core,"marker":mark,"energy":extra.energy,"ready_at":extra.ready_at},Vector2i(frame.aim_x,frame.aim_y))
		if plan.available:
			mark={"at":plan.point,"arms":plan.arms_at,"expires":plan.expires_at}
			extra.energy-=Trail.Cost
			extra.ready_at=frame.tick+Trail.Cooldown
			effects.append("trail_placed")
		else:effects.append("trail_unavailable")
	var next:=Trail._step_hook(core,neutral,mark,effects) if core.phase=="approach" and not mark.is_empty() else C.step(core,neutral)
	if not next.ok:return next
	extra["marker"]={} if next.get("used",false) else mark
	extra["held"]=edge
	next.state["trail_study"]=extra
	next["effects"]=effects
	return next
