extends SceneTree
## Executed from the archived legacy game only; imports no V2-stage code.
const Old := preload("res://core/expedition/coordinator.gd")
const Items := preload("res://core/items/item_resource.gd")

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(2)
		return
	var root:=args[0]
	var archived:=Old.new()
	var refusal:=archived.open_session(root.path_join("expedition_combat_v2_stage/same_player"),Items.copy_v1(),"same_player")
	if refusal.ok or refusal.get("error")!="genesis_mismatch" or archived.view().ok:
		printerr("FAIL: archived old loader should refuse V2 marker ",refusal)
		quit(1)
		return
	var v1:=Old.new().open_session(root.path_join("expedition_v2"),Items.copy_v1(),"same_player")
	if not v1.ok or v1.phase!="choose" or v1.run_id!="legacy-run":
		printerr("FAIL: archived loader no longer sees existing V1 route")
		quit(1)
		return
	print("V2 LEGACY LOADER FENCE PASS (format refused; existing V1 route readable)")
	quit(0)
