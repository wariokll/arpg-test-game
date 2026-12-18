extends "./default_beacon_plate.gd"
var _owned_id:=""
var _known_name:=""

func _sample(id:String,a:Control=null)->void:
	await super._sample(id,a)
	var cue:=host.desk.find_child("BeaconReceiptCue",true,false) as PanelContainer
	var wanted:bool=id in ["secured","lift_confirm","finished","gear"]
	expect((cue!=null)==wanted,"one receipt cue on committed screens only: "+id)
	if cue==null: return
	var snapshot:Dictionary=host.session.view()
	if _owned_id.is_empty() and snapshot.owned.size()==1:
		_owned_id=snapshot.owned.keys()[0]
		_known_name=host.desk._item_name(snapshot.owned[_owned_id])
	var box:=cue.get_global_rect()
	var sc:Rect2=host.desk._scroll.get_global_rect()
	expect(not _known_name.is_empty() and box.end.x<=sc.position.x and box.end.y<=root.size.y and box.has_area(),
		"receipt stays in the existing left rail "+id)
	expect(cue.mouse_filter==Control.MOUSE_FILTER_IGNORE and cue.focus_mode==Control.FOCUS_NONE,
		"static receipt cannot claim pointer or focus")
	var labels:=cue.find_children("*","Label",true,false)
	expect(labels.size()==2 and labels[0].text=="ЗАКРЕПЛЕНО" and labels[1].text==_known_name,
		"actual named inventory item shown")
	if id=="secured":
		expect(snapshot.pending.is_empty() and snapshot.owned.has(_owned_id),"Beacon directly owns item; no pending loot")
		for modifier:String in ["wrong_run","pending","wrong_instance","no_receipt","repeat_receipt","wrong_phase"]:
			var rival:=snapshot.duplicate(true)
			match modifier:
				"wrong_run": rival.run_id="different"
				"pending": rival.pending[_owned_id]=rival.owned[_owned_id].duplicate(true)
				"wrong_instance": rival.owned[_owned_id].instance_id="another"
				"no_receipt": rival.receipts=[]
				"repeat_receipt": rival.receipts.append(rival.receipts[0].duplicate(true))
				"wrong_phase": rival.phase="offer"
			expect(host.desk._beacon_cue(rival,"choose").is_empty(),"receipt does not claim "+modifier)
	if id=="lift_confirm":
		expect(host.desk._confirm.text=="Эвакуироваться на подъёмнике? Этот поход завершится.",
			"no fictitious future pickup in empty evacuation")
	if id=="finished":
		expect(snapshot.receipts[0].outcome.secured_now.is_empty() and host.desk._list.get_child(0).text==
			"Поход завершён. Контракт на разлом не закрыт.","no fictitious previous pickup in empty evacuation")

func _route()->void:
	await super._route()
	var gear_snapshot:Dictionary=host.session.view()
	if not activate("slot_relic_1"): return
	await settle()
	expect(host.desk._buttons.has("equip_"+_owned_id) and host.session.view()==gear_snapshot,
		"the named secured relic is present in Arsenal without any new mutation")
