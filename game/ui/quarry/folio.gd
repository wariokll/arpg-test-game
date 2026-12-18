extends RefCounted
const Signature:=preload("res://ui/quarry/signature_readout.gd")
const S:=preload("res://ui/quarry/skin.gd")
const ART:={"camp":preload("res://ui/quarry/plates/camp.png"),"route":preload("res://ui/quarry/plates/route.png"),
	"seal":preload("res://ui/quarry/plates/seal.png"),"gate":preload("res://ui/quarry/plates/gate.png"),
	"beacon":preload("res://ui/quarry/plates/beacon.png")}
const LEGEND:={"hub":["camp","ПРИВАЛ","Подготовка"],"gear":["seal","АРСЕНАЛ","Комплект"],"choose":["route","ПЕРЕХОД","Следующий зал"],
	"battle":["gate","РУБЕЖ","Арена"],"offer":["beacon","МАЯК","Выбор трофея"],"finished":["gate","ВОЗВРАЩЕНИЕ","Итоги"]}
const END_ART:={"boss_victory":preload("res://ui/quarry/plates/breach_sealed.png"),
	"dead":preload("res://ui/quarry/plates/lantern_fallen.png")}
const AXES:={"timing":"Темп","range":"Дальность","guard":"Защита","sustain":"Стойкость"}
const HERO:={"counter":[preload("res://art/pixel_quarry/characters/guardian.png"),"Страж"],
	"trapper":[preload("res://art/pixel_quarry/characters/trapper.png"),"Ловчий"]}

static func banner(phase: String, confirm: bool, secured_name: String="", role: String="", settled_outcome: String="", trophy_name: String="") -> VBoxContainer:
	var rail:=VBoxContainer.new()
	rail.name="IllustratedRail"
	rail.custom_minimum_size.x=152
	rail.add_theme_constant_override("separation",7)
	var entry: Array=LEGEND.get(phase,["camp","ЗАПИСЬ","Карта"])
	var paper:=S.box(S.DEEP,S.EDGE,4,4)
	rail.add_child(paper)
	var plate:=TextureRect.new()
	plate.name="QuarryIllustration"
	plate.texture=END_ART[settled_outcome] if phase=="finished" and not confirm and END_ART.has(settled_outcome) else ART[entry[0]]
	plate.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	plate.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	plate.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plate.custom_minimum_size=Vector2(144,156)
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	paper.add_child(plate)
	rail.add_child(S.label("■   "+entry[1],13,S.AMBER))
	rail.add_child(S.label("Подтверждение" if confirm else entry[2],16,S.INK))
	var trophy:=phase=="finished" and not confirm and settled_outcome=="boss_victory" and not trophy_name.is_empty()
	if trophy or not secured_name.is_empty():
		var cue:=S.box(S.DEEP,S.EDGE,7,5)
		cue.name="HeartTrophyCue" if trophy else "BeaconReceiptCue"
		cue.mouse_filter=Control.MOUSE_FILTER_IGNORE
		rail.add_child(cue)
		var text:=VBoxContainer.new()
		text.mouse_filter=Control.MOUSE_FILTER_IGNORE
		text.add_theme_constant_override("separation",1)
		cue.add_child(text)
		var caption:=S.label("Трофей Сердца" if trophy else "ЗАКРЕПЛЕНО",12,S.AMBER if trophy else S.ICE)
		caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
		text.add_child(caption)
		var item:=S.label(trophy_name if trophy else secured_name,14,S.INK)
		item.mouse_filter=Control.MOUSE_FILTER_IGNORE
		item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		text.add_child(item)
	elif HERO.has(role):
		rail.add_child(_hero_trip(role))
	return rail

static func _hero_trip(role:String)->PanelContainer:
	var row:=S.box(S.DEEP,S.EDGE,7,5)
	row.name="HeroTripCue"
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var flow:=HBoxContainer.new()
	flow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	flow.add_theme_constant_override("separation",7)
	row.add_child(flow)
	var art:=TextureRect.new()
	art.name="HeroTripPortrait"
	art.texture=HERO[role][0]
	art.custom_minimum_size=Vector2(48,48)
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	flow.add_child(art)
	var labels:=VBoxContainer.new()
	labels.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	labels.mouse_filter=Control.MOUSE_FILTER_IGNORE
	labels.add_theme_constant_override("separation",0)
	flow.add_child(labels)
	for line:Label in [S.label("В ПОХОДЕ",11,S.SOFT),S.label(HERO[role][1],14,S.INK)]:
		line.mouse_filter=Control.MOUSE_FILTER_IGNORE
		labels.add_child(line)
	return row

static func action_icon(id: String) -> String:
	if id.begins_with("origin_counter"): return "guard"
	if id.begins_with("origin_trapper"): return "mine"
	if id.begins_with("room_") or id.begins_with("launch"): return "path"
	if id.begins_with("item_") or id.begins_with("equip_") or id.begins_with("slot_") or id=="gear": return "relic"
	if id=="insurance" or id=="accept": return "latch"
	if id=="fight": return "light"
	if id=="fan_practice": return "fan"
	if id=="early_response_practice": return "pulse"
	return ""

static func item_stats(item: Dictionary) -> Dictionary:
	var values:={}
	for a in AXES: values[a]=0
	for r in item.get("explicit_rolls",[]):
		var k: String=r.get("axis","")
		if k in AXES: values[k]+=int(r.value)
	return values

static func effective_item(item: Dictionary, rolls: Variant, wear: Dictionary={}) -> Dictionary:
	if item.is_empty(): return {}
	var out:=item.duplicate(true)
	if rolls is Array: out.explicit_rolls=rolls.duplicate(true)
	elif not wear.is_empty():
		for roll in out.get("explicit_rolls",[]):
			if roll.affix_id==wear.get("affix_id"): roll.value=int(wear.to)
	return out

static func trait_line(item: Dictionary, base: Dictionary) -> String:
	var vals:=item_stats(item)
	var bits:=PackedStringArray()
	for axis in AXES:
		if vals[axis]: bits.append("%s %d" % [AXES[axis],vals[axis]])
	return "%s   ·   Настройка %d   ·   %s" % ["Сигнатурный" if item.get("rarity")=="signature" else "Обычный",int(base.get("capacity",0))," / ".join(bits)]

static func compare(candidate: Dictionary, equipped: Dictionary, slot_label: String) -> String:
	if candidate.is_empty(): return ""
	var to:=item_stats(candidate)
	var before:=item_stats(equipped)
	var changes:=PackedStringArray()
	for k in AXES:
		var delta: int=to[k]-before[k]
		if delta==0: continue
		changes.append("%s %+d" % [AXES[k],delta])
	var effects:=Signature.delta(candidate,equipped)
	if not effects.is_empty():changes.append(effects)
	var what:="Пустой слот" if equipped.is_empty() else "Надето"
	return "%s · %s: %s" % [what,slot_label,"свойства без изменений" if changes.is_empty() else "  /  ".join(changes)]
