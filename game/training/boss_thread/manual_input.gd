extends RefCounted
## Reuse the existing physical movement/aim adapter; only the action wire is V2.
const Movement := preload("res://ui/duel/duel_input.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const KITS := {
	"trapper":{"primary":"mine","special":"return_thread"},
	"counter":{"primary":"guard","special":"stone_debt"},
}
const KEY_SHARED := {KEY_SPACE:V.SHARED_DASH, KEY_F:V.SHARED_LIGHT}
const PAD_SHARED := {JOY_BUTTON_B:V.SHARED_DASH, JOY_BUTTON_A:V.SHARED_LIGHT}
var _key_slots:=KEY_SHARED.duplicate()
var _pad_slots:=PAD_SHARED.duplicate()
var motion := Movement.new()
var _held := {}
var _queued: Array[int] = []
# Shared by adapter generations in this screen. Keys are device/button IDs,
# values have no skill slot, authority context, or accepted input history.
var _blocked:Dictionary

static func slots_for(origin:String)->Array:
	if not KITS.has(origin): return []
	var kit:Dictionary=KITS[origin]
	return ["",kit.primary,"",kit.special]

func _init(lock:V.Lock=null, physical_blocked:Dictionary={})->void:
	_blocked=physical_blocked
	if lock==null: return
	var slots:Array=[]
	for i in range(V.SLOT_COUNT): slots.append(lock.skill_at(i))
	configure_projection(lock.origin_id(),slots)

func configure_projection(origin:String,slots:Array)->void:
	# The route host passes a detached input hint, never its mutable Lock.
	if not KITS.has(origin) or slots.size()!=V.SLOT_COUNT: return
	var kit:Dictionary=KITS[origin]
	for i in range(V.SLOT_COUNT):
		var skill:Variant=slots[i]
		if skill==kit.primary:
			_key_slots[KEY_E]=V.FIRST_OPTIONAL+i
			_pad_slots[JOY_BUTTON_Y]=V.FIRST_OPTIONAL+i
		elif skill==kit.special:
			_key_slots[KEY_Q]=V.FIRST_OPTIONAL+i
			_pad_slots[JOY_BUTTON_RIGHT_SHOULDER]=V.FIRST_OPTIONAL+i

static func pad_binding(device:int,id:int)->String:
	return "j%d:%d"%[device,id]

func suspend() -> void:
	# Held before pause is NOT a new press afterward. Gate each involved
	# physical binding until release, without retaining movement or intent.
	for binding in _held: _blocked[binding]=true
	_held.clear()
	_queued.clear()
	motion=Movement.new()

func accept_event(ev: InputEvent, live := true) -> void:
	if live: motion.accept_event(ev)
	if ev is InputEventKey and not ev.echo:
		var key: int = ev.physical_keycode if ev.physical_keycode else ev.keycode
		if KEY_SHARED.has(key) or key in [KEY_Q,KEY_E]:
			_update("k%d:%d"%[ev.device,key],_key_slots.get(key,V.NONE),ev.pressed,live)
	elif ev is InputEventJoypadButton:
		var id:int=ev.button_index
		if PAD_SHARED.has(id) or id in [JOY_BUTTON_Y,JOY_BUTTON_RIGHT_SHOULDER]:
			_update(pad_binding(ev.device,id),_pad_slots.get(id,V.NONE),ev.pressed,live)
	elif ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT:
		_update("m%d:%d"%[ev.device,ev.button_index],V.SHARED_LIGHT,ev.pressed,live)

func _update(binding: String, slot: int, down: bool, live: bool) -> void:
	if down:
		if not live or slot==V.NONE:
			_blocked[binding]=true
			return
		if _blocked.has(binding): return
		if not _held.has(binding) and not slot in _held.values() and not _queued.has(slot):
			_queued.append(slot)
		_held[binding]=slot
	else:
		_held.erase(binding)
		_blocked.erase(binding)

func frame(s: Dictionary, world_mouse: Vector2) -> Dictionary:
	var axes := motion.frame(s.boss,world_mouse)
	var slot: int = s.pressed
	var edge := V.NONE
	if slot != V.NONE:
		# Pending intents wait through RELEASE; a quick tap isn't dropped when
		# switching from another skill. One frame can only carry one edge.
		edge = V.HOLD if slot in _held.values() and _queued.is_empty() else V.RELEASE
	else:
		if not _queued.is_empty():
			slot = _queued.pop_front()
		elif V.SHARED_LIGHT in _held.values():
			# Light can continue after releasing a competing action; only a
			# fresh queued physical edge may start a one-shot skill.
			slot = V.SHARED_LIGHT
		if slot != V.NONE: edge = V.PRESS
	return {"version":V.VERSION,"tick":axes.tick,"actor_id":V.ACTOR,
		"move_x":axes.move_x,"move_y":axes.move_y,"aim_x":axes.aim_x,"aim_y":axes.aim_y,
		"action_slot":slot,"edge":edge}
