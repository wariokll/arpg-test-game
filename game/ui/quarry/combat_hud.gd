extends RefCounted
const Signature := preload("res://ui/quarry/signature_readout.gd")
const S := preload("res://ui/quarry/skin.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const InputAdapter := preload("res://ui/duel/duel_input.gd")
const DESC := {
	"light":["Удар","Атака по направлению прицела.","light_ready",C.LIGHT],
	"dash":["Рывок","Короткий рывок по направлению прицела.","dash_ready",C.DASH],
	"guard":["Парирование","Отразите удар в последний момент и контратакуйте.","guard_ready",C.GUARD],
	"mine":["Мина","Поставьте мину на пути врага. Одновременно активна одна мина.","mine_ready",C.PLACE]
}
const PAD_NAMES := {JOY_BUTTON_A:"A",JOY_BUTTON_B:"B",JOY_BUTTON_X:"X",JOY_BUTTON_Y:"Y"}
const READY_TEXT := "●  Готово"
const REPLY_TEXT := "◆  Ответ"
var pad_mode := false
var health_number: Label
var enemy_number: Label
var origin_name: Label
var player_bar: ProgressBar
var enemy_bar: ProgressBar
var title: Label
var state_text: Label
var instruction: Label
var origin_buttons: Array[Button] = []
var enemy_name: Label
var cards := []
var bottom_panel: PanelContainer
var top_panel: PanelContainer

static func key_for(id: String, pad: bool) -> String:
	var flag: int = DESC[id][3]
	var table: Dictionary = InputAdapter.PAD if pad else InputAdapter.KEYS
	for key in table:
		if table[key] == flag:
			if pad: return PAD_NAMES[key]
			if key == KEY_SPACE: return "Пробел"
			return (OS.get_keycode_string(key) + " / ЛКМ") if flag == C.LIGHT else OS.get_keycode_string(key)
	return "—"

static func detail(id: String, pad: bool) -> String:
	return "%s   [%s]\n%s" % [DESC[id][0],key_for(id,pad),DESC[id][1]]

func build(duel: Control, arena: Control) -> void:
	var bg := ColorRect.new()
	bg.color=S.BG
	bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	duel.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",0)
	duel.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_panel=S.box(S.DEEP,S.EDGE,12,4)
	body.add_child(top_panel)
	var top_col:=VBoxContainer.new()
	top_col.add_theme_constant_override("separation",2)
	top_panel.add_child(top_col)
	var caption:=HBoxContainer.new()
	top_col.add_child(caption)
	title=S.label("КАРЬЕР",13,S.AMBER)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	caption.add_child(title)
	for values in [["1  Страж","counter"],["2  Ловчий","trapper"],["R  Повторить","repeat"]]:
		var button:=Button.new()
		button.text=values[0]
		button.focus_mode=Control.FOCUS_NONE
		S.button(button)
		button.add_theme_font_size_override("font_size",13)
		caption.add_child(button)
		origin_buttons.append(button)
	var bossline:=HBoxContainer.new()
	bossline.add_theme_constant_override("separation",8)
	top_col.add_child(bossline)
	enemy_name=S.label("",17)
	bossline.add_child(enemy_name)
	enemy_bar=ProgressBar.new()
	S.meter(enemy_bar,S.EMBER,8)
	enemy_bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	enemy_bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	bossline.add_child(enemy_bar)
	enemy_number=S.label("",15,S.SOFT)
	bossline.add_child(enemy_number)
	# Reserve space for the host's real pause button without shrinking the arena.
	var reserve:=Control.new()
	reserve.custom_minimum_size.x=96
	reserve.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bossline.add_child(reserve)
	state_text=S.label("",15,S.INK)
	top_col.add_child(state_text)
	arena.size_flags_vertical=Control.SIZE_EXPAND_FILL
	arena.mouse_filter=Control.MOUSE_FILTER_IGNORE
	arena.clip_contents=true
	body.add_child(arena)
	bottom_panel=S.box(S.DEEP,S.EDGE,10,5)
	body.add_child(bottom_panel)
	var dock:=VBoxContainer.new()
	dock.add_theme_constant_override("separation",2)
	bottom_panel.add_child(dock)
	var row:=HBoxContainer.new()
	row.alignment=BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation",6)
	dock.add_child(row)
	var hpbox:=S.box(S.PLATE,S.EDGE,9,3)
	row.add_child(hpbox)
	var vitals:=HBoxContainer.new()
	hpbox.add_child(vitals)
	vitals.add_child(S.glyph("heart",26))
	var readout:=VBoxContainer.new()
	readout.custom_minimum_size.x=112
	readout.add_theme_constant_override("separation",0)
	vitals.add_child(readout)
	origin_name=S.label("",12,S.SOFT)
	health_number=S.label("",20)
	player_bar=ProgressBar.new()
	S.meter(player_bar,S.EMBER,5)
	for node in [origin_name,health_number,player_bar]: readout.add_child(node)
	for i in 3:
		var frame:=S.box(S.PLATE,S.EDGE,7,3)
		frame.mouse_filter=Control.MOUSE_FILTER_STOP
		row.add_child(frame)
		var pair:=HBoxContainer.new()
		pair.mouse_filter=Control.MOUSE_FILTER_IGNORE
		frame.add_child(pair)
		var icon:=S.glyph("light",24)
		pair.add_child(icon)
		var column:=VBoxContainer.new()
		column.mouse_filter=Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation",0)
		pair.add_child(column)
		var key:=S.label("",12,S.AMBER)
		var name_label:=S.label("",15)
		var ready:=S.label("",13,S.ICE)
		for n in [key,name_label,ready]: column.add_child(n)
		cards.append({"frame":frame,"icon":icon,"key":key,"name":name_label,"ready":ready,"id":""})
	instruction=S.label("",13,S.SOFT)
	instruction.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	dock.add_child(instruction)

func observe_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.3):
		pad_mode=true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad_mode=false

## Snapshot advice for the next physical light action, not an accepted hit.
static func can_follow_up(s: Dictionary) -> bool:
	var next:=int(s.get("tick",-1))+1
	return (s.get("outcome")=="running" and s.get("archetype")=="counter"
		and next<int(s.get("riposte_until",0)) and next>=int(s.get("light_ready",0)) and next>=int(s.get("dash_until",0)))

static func _reply_text(card:Dictionary)->String:
	var label:Label=card.ready
	var font:=label.get_theme_font("font")
	var size:=label.get_theme_font_size("font_size")
	# A shorter label must not recenter the entire combat dock at a parry.
	if not card.has("normal_ready_min_x"):
		card["normal_ready_min_x"]=label.custom_minimum_size.x
	var available:=font.get_string_size(READY_TEXT,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	label.custom_minimum_size.x=maxf(float(card.normal_ready_min_x),available)
	for text:String in [REPLY_TEXT,"Ответ"]:
		if font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x<=available:return text
	return READY_TEXT

func sync(s: Dictionary, outward: bool, campaign_riposte := false) -> void:
	health_number.text="%d / %d" % [s.hp,int(player_bar.max_value)]
	origin_name.text="СТРАЖ  /  ЖИЗНЬ" if s.archetype=="counter" else "ЛОВЧИЙ  /  ЖИЗНЬ"
	enemy_number.text="%d / %d" % [s.enemy_hp,int(enemy_bar.max_value)]
	var actions:=["light","dash","guard" if s.archetype=="counter" else "mine"]
	var actionable:=campaign_riposte and can_follow_up(s)
	for i in actions.size():
		var id: String=actions[i]
		var card: Dictionary=cards[i]
		var sig:=Signature.live(s,id)
		var icon_id: String=sig.get("icon",id)
		if card.id!=id or card.icon.get_meta("quarry_mark")!=icon_id:
			card.id=id
			card.icon.texture=S.icon(icon_id)
			card.icon.set_meta("quarry_mark",icon_id)
			card.name.text=sig.get("name",DESC[id][0])
		card.key.text=key_for(id,pad_mode)
		card.frame.tooltip_text=detail(id,pad_mode)
		if not sig.is_empty(): card.frame.tooltip_text+="\n"+str(sig.desc)
		var remaining:=maxi(0,int(s[DESC[id][2]]) - (int(s.tick)+1))
		if id!="dash": remaining=maxi(remaining,int(s.dash_until)-(int(s.tick)+1))
		var status: String
		var reply:=id=="light" and actionable and str(sig.get("status","")).is_empty()
		if not reply and card.has("normal_ready_min_x"):
			card.ready.custom_minimum_size.x=card.normal_ready_min_x
			card.erase("normal_ready_min_x")
		if s.outcome!="running": status="—  Бой окончен"
		elif not str(sig.get("status","")).is_empty(): status=sig.status
		elif reply: status=_reply_text(card)
		elif id=="mine" and s.mine_placed>=0: status="◆  Установлена"
		elif remaining>0: status="◷  %.1f с" % (ceilf(float(remaining)*10.0/C.HZ)/10.0)
		elif id!="light" and s.prev_action==DESC[id][3]: status="◇  Отпустите"
		else: status=READY_TEXT
		card.ready.text=status
		var tone:=S.ICE if status==READY_TEXT or sig.get("strong",false) else S.SOFT
		card.ready.add_theme_color_override("font_color",S.INK if reply and status!=READY_TEXT else tone)
	instruction.text=("Ходьба: левый стик / крестовина   ·   Прицел: правый стик" if pad_mode else "Ходьба: WASD / стрелки   ·   Прицел: мышь")
	if not outward: instruction.text+=("   ·   Start: повтор   ·   Back: смена" if pad_mode else "   ·   1 / 2: смена   ·   R: повтор")
