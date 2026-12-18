extends SceneTree
const Entry:=preload("res://main.tscn")
func _initialize()->void: call_deferred("_open")
func _open()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=2 or not argv[0].is_absolute_path() or argv[1] not in ["choose","finished"]:
		quit(2)
		return
	var root_host:=Entry.instantiate()
	root_host.data_dir_override=argv[0]
	root.add_child(root_host)
	for count:int in range(3): await process_frame
	var s:Dictionary=root_host.session.view()
	var banner:Node=root_host.desk.find_child("BeaconReceiptCue",true,false)
	if s.phase!=argv[1] or s.owned.size()!=1 or not s.pending.is_empty() or banner==null:
		printerr("old-cue missing")
		quit(3)
		return
	var labels:Array[Node]=banner.find_children("*","Label",true,false)
	if labels.size()!=2 or labels[1].text!=root_host.desk._item_name(s.owned.values()[0]):
		printerr("old receipt / named exact inventory not linked")
		quit(3)
		return
	print("BEACON RECEIPT OLD ",s.phase," PASS")
	quit()
