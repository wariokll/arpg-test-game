extends RefCounted
## Human-readable projection only. Never seeds combat or authorizes a loadout.
const C:=preload("res://core/combat/fixture_combat.gd")
const R:=preload("res://core/combat/signature_rules.gd")
const DISPLAY:={
	R.COUNTER:{"title":"Ответный импульс","origin":"counter","role":"Страж",
		"short":"Контрудар дальше, но только в узком секторе перед собой."},
	R.TRAP:{"title":"Веер ловушек","origin":"trapper","role":"Ловчий",
		"short":"Два дальних боковых лепестка; цель по центру не задевает."},
}

static func item_rules(item: Dictionary)->Array[String]:
	var out: Array[String]=[]
	var own: Variant=item.get("rule_ids",[])
	if not own is Array:return out
	# These are possible item effects only. Don't infer active combat from rarity/base.
	for id: String in [R.COUNTER,R.TRAP]:
		if id in own:out.append(id)
	return out

static func item_names(item: Dictionary)->PackedStringArray:
	var out:=PackedStringArray()
	for id in item_rules(item):out.append(DISPLAY[id].title)
	return out

static func describe(id: String)->String:
	if id==R.COUNTER:
		return "%s После парирования: дальность ×%.2f, обычный удар не меняется." % [DISPLAY[id].short,float(R.PULSE_RANGE)/C.MELEE_REACH]
	if id==R.TRAP:
		return "%s Взвод %.2f с вместо %.2f с." % [DISPLAY[id].short,float(R.FAN_ARM_TICKS)/C.HZ,float(C.MINE_ARM)/C.HZ]
	return ""

static func item_brief(item: Dictionary, origin: String)->String:
	var lines:=PackedStringArray()
	for id in item_rules(item):
		var d: Dictionary=DISPLAY[id]
		lines.append(d.short if origin==d.origin else "%s · только класс %s" % [d.short,d.role])
	return "\n".join(lines)

static func item_text(item: Dictionary, origin: String)->String:
	var lines:=PackedStringArray()
	for id in item_rules(item):
		var d: Dictionary=DISPLAY[id]
		var status: String=("для класса %s" % d.role) if origin==d.origin else ("только класс %s" % d.role)
		lines.append("%s (%s). %s" % [d.title,status,describe(id)])
	return "\n".join(lines)

static func delta(item: Dictionary, current: Dictionary)->String:
	var before:=item_rules(current)
	var after:=item_rules(item)
	var changes:=PackedStringArray()
	for id in after:
		if id not in before:changes.append("+ %s" % DISPLAY[id].title)
	for id in before:
		if id not in after:changes.append("− %s" % DISPLAY[id].title)
	return "  /  ".join(changes)

## Observe the reducer's *already certified* field. A drop in the stash,
## an eligible-looking item, the selected class, or a stale hint is not enough.
static func live(s: Dictionary, action: String) -> Dictionary:
	var id: Variant=s.get("active_signature","")
	if not id is String or not DISPLAY.has(id) or DISPLAY[id].origin!=s.get("archetype",""):
		return {}
	if (id==R.COUNTER and action!="light") or (id==R.TRAP and action!="mine"):
		return {}
	var out: Dictionary={"name": "Удар / импульс" if id==R.COUNTER else "Мина-веер",
		"icon": "pulse" if id==R.COUNTER else "fan","desc":describe(id),"status":"","strong":false}
	if s.get("outcome")!="running":return out
	var tick: int=int(s.tick)
	if id==R.COUNTER:
		# Inputs requested after the displayed snapshot apply to the following tick.
		var next:=tick+1
		var expires:=int(s.riposte_until)
		if tick<expires and next<expires:
			if next>=int(s.light_ready) and next>=int(s.dash_until):
				out.status="◆  Импульс готов"
				out.strong=true
			else:
				out.status="◇  Окно импульса"
		return out
	var zone:=C.mine_geometry(s)
	if zone.get("shape")!="fan":return out
	var remaining:=int(zone.armed_tick)-tick
	if remaining>0:
		out.status="◷  Взвод %.2f с" % (ceilf(float(remaining)*100.0/C.HZ)/100.0)
	else:
		out.status="◆  Взведена"
		out.strong=true
	return out
