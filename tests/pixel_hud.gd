extends SceneTree
const Duel:=preload("res://ui/duel/duel.tscn")
const S:=preload("res://ui/quarry/skin.gd")
const H:=preload("res://ui/quarry/combat_hud.gd")
var checks:=0
var bad:=0
func ck(value: bool, why: String):
	checks+=1
	if not value:
		printerr("FAIL: ",why)
		bad+=1
func _initialize(): call_deferred("_test")
func _test():
	var d=Duel.instantiate()
	root.add_child(d)
	d.set_physics_process(false)
	for dims in [Vector2i(800,600),Vector2i(960,640),Vector2i(1440,810)]:
		root.content_scale_size=Vector2i.ZERO
		root.size=dims
		await process_frame
		await process_frame
		var vp:=Rect2(Vector2.ZERO,Vector2(dims))
		var play: Rect2=d.arena.get_global_rect()
		ck(play.size.y>dims.y*0.68 and vp.encloses(play),"clear playable center")
		for c in d.hud.cards:
			ck(vp.encloses(c.frame.get_global_rect()) and not play.intersects(c.frame.get_global_rect()),"real ability slot outside playfield "+c.id)
		ck(d.hud.health_number.text=="12 / 12" and d.hud.enemy_number.text=="12 / 12","independent real health displays")
	ck(d.hud.cards[2].id=="guard" and d.hud.cards[2].key.text=="Q" and d.hud.cards[0].key.text.contains("ЛКМ"),"counter bindings")
	var e:=InputEventJoypadButton.new(); e.button_index=JOY_BUTTON_B; e.pressed=true
	d.route_event(e);d.advance_seconds(1.0/60)
	ck(d.hud.cards[1].key.text=="B" and d.hud.cards[1].ready.text.contains("с") and d.hud.cards[1].frame.tooltip_text==H.detail("dash",true),"real pad cooldown + consistent help")
	e.pressed=false;d.route_event(e)
	for i in 26: d.advance_seconds(1.0/60)
	ck(d.hud.cards[1].ready.text.contains("Готово"),"readiness returns with actual cooldown")
	d.start("trapper","quarry_boss")
	var k:=InputEventKey.new(); k.physical_keycode=KEY_E; k.pressed=true
	d.route_event(k);d.advance_seconds(1.0/60)
	ck(d.hud.cards[2].id=="mine" and d.hud.cards[2].key.text=="E" and d.hud.cards[2].ready.text.contains("Установлена"),"deployed mine is not reported ready")
	ck(d.hud.enemy_number.text=="30 / 30" and d.title_label.text.ends_with("I"),"boss phase I and health")
	for id in S.MARKS:
		var texture:=S.icon(id)
		ck(texture.get_width()==12 and texture.get_height()==12 and texture.get_image().get_used_rect().has_area(),"12px glyph "+id)
	print("PIXEL HUD checks=%d failures=%d" % [checks,bad])
	d.queue_free()
	await process_frame
	quit(1 if bad else 0)
