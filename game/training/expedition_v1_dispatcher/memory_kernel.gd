extends RefCounted
## New unified rehearsal kernel, NOT the independently released-version Ward
## or Trail study runners. Only their already pinned pure geometry is reused.
const C:=preload("res://core/combat/fixture_combat.gd")
const Registry:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const S:=preload("res://core/expedition/signature_policy.gd")
const Ward:=preload("res://training/boss_ward/ward_replay.gd")
const Trail:=preload("res://training/boss_false_trail/trail_replay.gd")
const EXEC_SHA:="f6889b9cb6c6778646318dab7b9cf4511f15d97ebccd403c877de54c5ff5f534"
const FORMAT:="quarry-v1-paired-memory-kernel/1"
const WARD_PROOF:="6f171e258342c94da543ebe68cc68541a8eb59ad3c89bedd53c7684f204151b7"
const TRAIL_PROOF:="325687b8bdb82862be7d9e9e48b34d1edb254db8c41146599efb31fe18a9c6ac"

class Bound extends RefCounted:
	# One compiled, privately held binding for this opened attempt. The host
	# never gives this object to a caller or reconstructs it from a prefix.
	var _descriptor:Dictionary
	var _pin:String
	var _initializer:Callable
	var _reducer:Callable

	func _init(descriptor:Dictionary,pin:String,initializer:Callable,reducer:Callable)->void:
		_descriptor=descriptor.duplicate(true)
		_pin=pin
		_initializer=initializer
		_reducer=reducer

	func initial()->Dictionary:
		return _initializer.call()

	func step(previous:Dictionary,input:Variant)->Dictionary:
		if _pin!=EXEC_SHA or previous.get("mode")!=_descriptor.mode or previous.get("rank")!=_descriptor.rank:
			return Registry.bad("wrong_bound_kernel")
		return _reducer.call(previous,input)

static func inject(descriptor:Dictionary,loaded_sha:String)->Dictionary:
	var frozen:=descriptor.duplicate(true)
	var opened:=start(frozen,loaded_sha)
	if not opened.ok:return opened
	# The functions are compiled here. No caller registry row, envelope, or
	# raw resource path can supply a Callable or change this object.
	var fresh:=func()->Dictionary:return start(frozen,loaded_sha)
	var reducer:=func(state:Dictionary,wire:Variant)->Dictionary:return advance(state,wire)
	return {"ok":true,"binding":Bound.new(frozen,loaded_sha,fresh,reducer),"state":opened.state}

static func start(descriptor:Dictionary,loaded_sha:String)->Dictionary:
	if loaded_sha!=EXEC_SHA or not Registry.hex64(EXEC_SHA) or Ward.manifest()!=WARD_PROOF or Trail.manifest()!=TRAIL_PROOF:
		return Registry.bad("memory_kernel_manifest")
	var chosen:=Registry.choose(descriptor.get("mode"),descriptor.get("rank"))
	if not chosen.ok or not S._typed_equal(descriptor,chosen.descriptor):
		return Registry.bad("memory_kernel_descriptor")
	var base:=C.initial_state(descriptor.origin,"quarry_boss",0,[descriptor.required_rule])
	if base.is_empty():return Registry.bad("memory_kernel_initial")
	return {"ok":true,"state":{"mode":descriptor.mode,"rank":descriptor.rank,"boss":base,"field":{},
		"charge":Ward.Charge if descriptor.mode=="ward_post" else Trail.Charge,"ready_at":1,"held":false}}

static func advance(previous:Dictionary,wire:Variant)->Dictionary:
	var chosen:=Registry.choose(previous.mode,previous.rank)
	if not chosen.ok:return Registry.bad("memory_kernel_context")
	var descriptor:Dictionary=chosen.descriptor
	var stage:Dictionary=previous.boss
	if not Registry.exact_keys(wire,C.FRAME_KEYS):
		return Registry.bad("wire_shape")
	for key:String in C.FRAME_KEYS:
		if typeof(wire[key])!=TYPE_INT:return Registry.bad("wire_integer")
	if wire.action_bits in [16,32] and wire.action_bits!=descriptor.opcode:
		return Registry.bad("foreign_study_opcode")
	var use_skill:bool=wire.action_bits==descriptor.opcode
	var f:Dictionary=wire.duplicate()
	if use_skill:f["action_bits"]=0
	if not C._valid_snapshot(stage) or stage.outcome!="running":return Registry.bad("post_terminal_frame")
	var invalid:=C._validate_frame(stage,f)
	if not invalid.is_empty():return Registry.bad(invalid)
	var tick:int=f.tick
	var trace:Array[String]=[]
	var own_ward:bool=descriptor.mode=="ward_post"
	var field:Dictionary=previous.field.duplicate()
	var charge:int=previous.charge
	var cooldown:int=previous.ready_at
	if not field.is_empty() and tick>=field.expires:
		field={}
		trace.append("ward_expired" if own_ward else "trail_expired")
	if use_skill and not previous.held:
		var aim:=Vector2i(f.aim_x,f.aim_y)
		if own_ward:
			var plan:=Ward.preview({"boss":stage,"ward":field,"energy":charge,"ready_at":cooldown},aim)
			if plan.available:
				field={"center":plan.center,"facing":plan.facing,"arms":plan.arms,"expires":plan.expires}
				charge-=Ward.Cost
				cooldown=tick+Ward.Cooldown
				trace.append("ward_placed")
			else:trace.append("ward_unavailable")
		else:
			var plan:=Trail.preview({"boss":stage,"marker":field,"energy":charge,"ready_at":cooldown},aim)
			if plan.available:
				field={"at":plan.point,"arms":plan.arms_at,"expires":plan.expires_at}
				charge-=Trail.Cost
				cooldown=tick+Trail.Cooldown
				trace.append("trail_placed")
			else:trace.append("trail_unavailable")
	var next:Dictionary
	if own_ward and not field.is_empty() and stage.phase in ["warning","active"]:
		next=Ward._hook(stage,f,field,trace)
	elif not own_ward and not field.is_empty() and stage.phase=="approach":
		next=Trail._step_hook(stage,f,field,trace)
	else:
		next=C.step(stage,f)
	if not next.ok:return next
	var result:={"mode":descriptor.mode,"rank":descriptor.rank,"boss":next.state,
		"field":{} if next.get("spent",false) or next.get("used",false) else field,
		"charge":charge,"ready_at":cooldown,"held":use_skill}
	return {"ok":true,"state":result,"events":next.events,"effects":trace}
