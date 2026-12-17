extends SceneTree
const F:=preload("res://ui/quarry/folio.gd")
const Sheet:=preload("res://ui/quarry/pause_panel.gd")
const S:=preload("res://ui/quarry/skin.gd")
const Desk:=preload("res://ui/hub/hub.tscn")
var n:=0
var bad:=0
func ck(v: bool,msg: String):
	n+=1
	if not v: bad+=1;printerr("FAIL: ",msg)
func _initialize(): call_deferred("_test")
func _test():
	var a:={"instance_id":"a","base_id":"echo_seal","rarity":"signature","explicit_rolls":[{"axis":"range","value":2,"affix_id":"r"}]}
	var b:={"instance_id":"b","base_id":"angle_lens","rarity":"signature","explicit_rolls":[{"axis":"range","value":3,"affix_id":"r"},{"axis":"guard","value":1,"affix_id":"g"}]}
	ck(F.compare(a,b,"I")=="Надето · I: Дальность -1  /  Защита -1","text deltas with negative sign")
	ck(F.compare(a,{},"I").contains("Дальность +2"),"empty slot explicit")
	var eff:=F.effective_item(b,null,{"affix_id":"r","to":2})
	ck(not F.compare(a,eff,"I").contains("Дальность") and F.compare(a,eff,"I").contains("Защита -1") and b.explicit_rolls[0].value==3,"wear-adjusted comparison, input unchanged")
	var d=Desk.instantiate();root.add_child(d)
	d._bases={"echo_seal":{"slot":"relic"}}
	var compared: String=d._offer_compare(a,{"loadout":{"equipped":{"relic_1":b,"relic_2":b},"effective_rolls":{"b":[{"axis":"range","value":1,"affix_id":"r"}]}}})
	ck(compared.contains("Реликвия I: Дальность +1") and compared.contains("Реликвия II: Дальность +1"),"both actual deployed relic slots and effective values")
	var sheet=Sheet.build("trapper",true);root.add_child(sheet)
	for dims in [Vector2i(800,600),Vector2i(960,640),Vector2i(1440,810)]:
		root.content_scale_size=Vector2i.ZERO;root.size=dims
		await process_frame;await process_frame
		ck(sheet.get_global_rect()==Rect2(Vector2.ZERO,Vector2(dims)),"pause fits")
		ck(Rect2(Vector2.ZERO,Vector2(dims)).encloses(sheet.resume_button.get_global_rect()),"resume available")
	for key in F.ART:
		ck(F.ART[key].get_width()==96 and F.ART[key].get_height()==104,"bitmap plate "+key)
	d.queue_free();sheet.queue_free();await process_frame
	print("PIXEL FOLIO checks=%d failures=%d" % [n,bad])
	quit(1 if bad else 0)
