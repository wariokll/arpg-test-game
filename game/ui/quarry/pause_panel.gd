extends Control
## Presentation only: host owns the pause flag and the authoritative duel.
signal resume_requested
const S:=preload("res://ui/quarry/skin.gd")
const H:=preload("res://ui/quarry/combat_hud.gd")
var resume_button: Button
static func build(origin: String, pad: bool) -> Control:
	var sheet=load("res://ui/quarry/pause_panel.gd").new()
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter=Control.MOUSE_FILTER_STOP
	var veil:=ColorRect.new();veil.color=Color("#101722e6")
	veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sheet.add_child(veil);veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new();center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sheet.add_child(center);center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pane:=S.box(S.DEEP,S.EDGE,20,16);center.add_child(pane)
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",9);pane.add_child(col)
	col.add_child(S.label("■   КАРЬЕР РАЗЛОМОВ  /  БОЙ",13,S.AMBER))
	col.add_child(S.label("Пауза",27,S.INK))
	col.add_child(S.label("Бой продолжится с этого момента.",16,S.SOFT))
	var acts:=HBoxContainer.new();acts.add_theme_constant_override("separation",7);col.add_child(acts)
	for id: String in ["light","dash","guard" if origin=="counter" else "mine"]:
		var slot:=S.box(S.PLATE,S.EDGE,8,7);acts.add_child(slot)
		var v:=VBoxContainer.new();slot.add_child(v)
		v.add_child(S.glyph(id,24))
		v.add_child(S.label(str(H.DESC[id][0]),15))
		v.add_child(S.label(H.key_for(id,pad),13,S.AMBER))
		var tip:=S.label(str(H.DESC[id][1]),13,S.SOFT)
		tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		tip.custom_minimum_size.x=125
		v.add_child(tip)
		slot.mouse_filter=Control.MOUSE_FILTER_STOP
		slot.tooltip_text=H.detail(id,pad)
	sheet.resume_button=Button.new()
	sheet.resume_button.text="Продолжить"
	sheet.resume_button.custom_minimum_size.y=44
	S.button(sheet.resume_button,true)
	col.add_child(sheet.resume_button)
	sheet.resume_button.pressed.connect(func(): sheet.resume_requested.emit())
	return sheet
