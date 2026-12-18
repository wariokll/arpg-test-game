extends SceneTree
## Separate-process reader: no old Host/Coordinator or receipt objects exist.
const Session := preload("res://training/expedition_draw_exit/session.gd")
const Cat := preload("res://core/items/item_resource.gd")
var checked := 0
var bad := 0
func _initialize()->void: call_deferred("_run")
func ck(p: bool,m: String)->bool:
	checked+=1
	if not p: bad+=1;printerr("FAIL cold draw: ",m)
	return p
func files(path: String)->Dictionary:
	var out:={}
	for f: String in DirAccess.get_files_at(path):
		out[f]=FileAccess.get_sha256(path.path_join(f))
	for folder: String in DirAccess.get_directories_at(path):
		var sub:=files(path.path_join(folder))
		for k: String in sub: out[folder.path_join(k)]=sub[k]
	return out
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or args[0].get_file()!="test_profiles":
		quit(2)
		return
	var raw:=Cat.copy_v1()
	for spec in [["exit",40,false,true],["before_beacon",35,false,false],["pending",43,true,true]]:
		var path:=args[0].path_join(spec[0])
		var before:=files(path)
		var c:=Session.new()
		var s:=c.open_session(path,raw,"local_player")
		if not ck(s.get("outcome")=="withdrew_after_draw" and s.phase=="finished" and s.last_battle=="draw"
			and not s.has("draw_exit") and s.ticket.is_empty() and s.receipts.size()==1,"terminal "+str(spec)):continue
		var los:Dictionary=s.receipts[0].outcome
		ck(los.secured_now.is_empty() and los.lost.size()==int(spec[2]) and (not los.landmark_choice.is_empty())==spec[3]
			and (los.landmark_choice.is_empty() or s.owned.has(los.landmark_choice))
			and los.wear==s.wear.get(los.wear.get("instance_id"),{}),"paid only certified loss, kept verified Beacon "+str(spec))
		var e:Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(path.path_join("%06d.event"%spec[1])))
		ck(e.data.command.kind=="draw_withdraw" and c.dispatch(e.data.command).get("error")=="withdraw_already_confirmed"
			and files(path)==before,"exact request replay leaves immutable history "+str(spec))
	for spec in [["retry",1],["race",0]]:
		var path:=args[0].path_join(spec[0])
		var before:=files(path)
		var c:=Session.new()
		var s:=c.open_session(path,raw,"local_player")
		if not ck(s.get("phase")=="battle" and s.last_battle=="draw" and s.battle_resumable
			and not s.has("draw_exit"),"retry already open "+str(spec)):continue
		var continued:=c.resume_battle(s.ticket)
		ck(continued.get("ok",false) and continued.state.tick==spec[1]
			and continued.frames.size()==spec[1] and files(path)==before,"exact t0/t1 and no extra ticket "+str(spec))
	print("DRAW EXIT COLD checks=",checked," failures=",bad)
	quit(0 if bad==0 else 1)
