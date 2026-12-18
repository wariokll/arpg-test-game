extends "./campaign_launcher.gd"
const Folio:=preload("res://ui/quarry/folio.gd")
var snapshots:Dictionary={}
func dump_ui(n:Node,out:Array)->void:
	if n is CanvasItem and not n.is_visible_in_tree():return
	if n is Label:
		out.append({"kind":"label","text":n.text,"ink":n.get_theme_color("font_color").to_html(true),"box":str(n.get_global_rect())})
	elif n is Button:
		out.append({"kind":"button","text":n.text,"box":str(n.get_global_rect()),"focus":n.has_focus(),"disabled":n.disabled})
	elif n is TextureRect and n.texture!=null:
		out.append({"kind":"plate","path":n.texture.resource_path,"box":str(n.get_global_rect())})
	for child:Node in n.get_children():dump_ui(child,out)
func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	var home:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if argv.size()!=1 or argv[0] not in ["before","after"] or not home.get_file().begins_with("campaign-proof.") or not user.begins_with(home+"/"):
		quit(2);return
	var candidate:=argv[0]=="after"
	ordinary=user.path_join("expedition_v2")
	campaign_parent=user.path_join(Launch.CAMPAIGN_HOME)
	campaign=campaign_parent.path_join(Launch.CAMPAIGN_ID)
	var initial:=tree(campaign)
	var old:=tree(ordinary)
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	mount()
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	var ds:Control=host.desk
	if not check(is_instance_valid(ds),"actual launcher mounts accepted finished campaign"):quit(1);return
	var s:Dictionary=host.session.view()
	if not check(s.outcome=="boss_victory" and s.receipts.size()==2 and s.owned[s.receipts[0].outcome.pending].base_id=="wayfarer_token"
			and ds._beacon_cue(s,"finished").name=="Печать эха" and tree(campaign)==initial,
			"confirmed real distinct Heart trophy vs old Beacon"):quit(1);return
	for size:Vector2i in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=size
		for reduced:bool in [false,true]:
			host.visual_effects.reduced=reduced
			ds.refresh("camp")
			await process_frame
			await process_frame
			var cue:=ds.find_child("HeartTrophyCue" if candidate else "BeaconReceiptCue",true,false) as Control
			check(cue!=null and cue.mouse_filter==Control.MOUSE_FILTER_IGNORE and cue.focus_mode==Control.FOCUS_NONE
				and root.gui_get_focus_owner()==ds._buttons.camp and tree(campaign)==initial,"actual cue and same camp focus, no mutation")
			var rows:Array=[]
			dump_ui(host,rows)
			var result_copy: String = "Сердце шлюза повержено, контракт закрыт." if candidate else "Страж побеждён, контракт закрыт."
			check(rows.filter(func(row:Dictionary)->bool:return row.get("kind")=="label" and row.get("text")==result_copy).size()==1,"finished outcome names the correct opponent")
			snapshots["%d-%s"%[size.x,"reduced" if reduced else "normal"]]=rows
	if candidate:
		check(ds._campaign_heart_trophy(s,"finished")=="Жетон путника","only actual confirmed award becomes trophy label")
		var item_id:String=s.receipts[0].outcome.pending
		for variant:int in range(6):
			var c:Dictionary=s.duplicate(true)
			match variant:
				0:c.pending[item_id]=c.owned[item_id]
				1:c.receipts[1].outcome.secured_now=[]
				2:c.receipts=c.receipts.slice(0,1)
				3:c.receipts[1].run_id="foreign"
				4:c.outcome="dead"
				5:c.outcome="evacuated"
			check(ds._campaign_heart_trophy(c,"finished").is_empty(),"malformed pending/receipt/terminal does not show a trophy")
		var ordinary_view:=Hub.new()
		check(ordinary_view._campaign_heart_trophy(s,"finished").is_empty(),"literal ordinary flag stays unchanged")
		ordinary_view.free()
		for outcome in ["dead","evacuated",""]:
			var banner:=Folio.banner("finished",false,"Печать эха","",outcome,"Жетон путника")
			check(is_instance_valid(banner.find_child("BeaconReceiptCue",true,false))
				and not is_instance_valid(banner.find_child("HeartTrophyCue",true,false)),"ordinary and non-boss illustration unaffected")
			banner.free()
		check(ds._campaign_heart_trophy(s,"hub").is_empty(),"no boss award UI after returning to camp")
	pad(JOY_BUTTON_A)
	await process_frame
	await process_frame
	check(not is_instance_valid(ds.find_child("HeartTrophyCue",true,false))
		and is_instance_valid(ds.find_child("BeaconReceiptCue",true,false))
		and root.gui_get_focus_owner()==ds._buttons.get("origin_"+ds._selected)
		and tree(campaign)==initial and tree(ordinary)==old,"focused actual return keeps earlier Beacon history and both profiles exact")
	var f:=FileAccess.open(home.path_join("ui.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(snapshots," "))
	print("CAMPAIGN HEART TROPHY ",argv[0]," checks=",checks," failures=",failures)
	discard_host()
	quit(int(failures!=0))
