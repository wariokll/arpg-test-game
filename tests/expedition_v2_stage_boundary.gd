extends SceneTree
const Boundary := preload("res://training/expedition_v2_stage/boundary.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const R := preload("res://training/action_registry/registry.gd")
const Co := preload("res://core/expedition/coordinator.gd")
const Auth := preload("res://core/expedition/authority.gd")
const ItemResource := preload("res://core/items/item_resource.gd")
var checks:=0
var failures:=0
var manifest:=R.rules_sha() # Test has a real manifest, but never calls the lab reducer.

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func entitlement(origin:String,ids:Array)->Dictionary:
	return {"profile_id":"same_player","origin":origin,"manifest_sha":manifest,
		"graph_sha":"staged_graph".sha256_text(),"eligible_ids":ids}

func attempt()->Dictionary:
	return {"run_id":"new-expedition","node":"room_boss","attempt":1,"route_head_sha":"verified_tip".sha256_text(),
		"encounter":"quarry_boss","threat":0}

func fingerprints(path:String)->Dictionary:
	var r:={}
	for name in DirAccess.get_files_at(path):
		r[name]=FileAccess.get_sha256(path.path_join(name))
	for folder in DirAccess.get_directories_at(path):
		r[folder]=fingerprints(path.path_join(folder))
	return r

func dump(path:String,data:Variant)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	check(f!=null,"cannot create private test fixture")
	if f!=null:
		f.store_buffer(var_to_bytes(data))
		f.close()

func prove_namespace(root:String, marker:Dictionary, frozen:Dictionary)->void:
	# These are TEST fixtures, never a production profile creator or writer.
	var old_path:=root.path_join("expedition_v2")
	var future_path:=root.path_join("expedition_combat_v2_stage/same_player")
	check(DirAccess.make_dir_absolute(old_path)==OK and DirAccess.make_dir_recursive_absolute(future_path)==OK,
		"fresh root only, namespaces remain separate")
	var raw:=ItemResource.copy_v1()
	var old:=Co.new()
	var classic:=old.open_session(old_path,raw,"same_player")
	check(classic.ok,"real V1 loader still works on its default namespace")
	var admitted:=old.dispatch({"kind":"launch","run_id":"legacy-run","seed":59,"archetype":"counter","selection":{},"insured":""})
	classic=old.view()
	check(admitted.ok and classic.phase=="choose" and classic.run_id=="legacy-run","real nonempty V1 profile and route data")
	var before_old:=fingerprints(old_path)
	# A foreign, valid envelope at the standard name forces V1 to reject on
	# its format check rather than mistaking this folder for an empty profile.
	dump(future_path.path_join("genesis"),{"data":marker,"digest":Auth.digest(marker)})
	dump(future_path.path_join("staged_launch_proof"),frozen)
	var before_future:=fingerprints(future_path)
	check(before_future.has("genesis") and before_future.has("staged_launch_proof"),"staged sentinel bytes actually present")
	var mistaken:=Co.new()
	var rejection:=mistaken.open_session(future_path,raw,"same_player")
	check(not rejection.ok and rejection.error=="genesis_mismatch" and not mistaken.view().ok,
		"real old loader refuses deliberately passed V2-stage path")
	check(fingerprints(future_path)==before_future and fingerprints(old_path)==before_old,
		"wrong loader leaves all existing file bytes and tree entries unchanged")
	check(not DirAccess.dir_exists_absolute(future_path.path_join("route.lock")) and
		not FileAccess.file_exists(future_path.path_join("route.pending")),"no persistent lock, fallback profile or pending write")
	var reopened:=Co.new().open_session(old_path,raw,"same_player")
	check(reopened.ok and reopened==classic and fingerprints(old_path)==before_old and fingerprints(future_path)==before_future,
		"separate later V1 launch still reads identical V1 state and ignores staged bytes")
	var old_genesis:Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(old_path.path_join("genesis")))
	check(Boundary.freeze_launch(old_genesis.data,entitlement("counter",[]),{"run_id":"new-expedition","slots":["","","",""]}).error=="wrong_profile_protocol",
		"staged boundary refuses real V1 genesis rather than auto-upgrading")

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty() \
		or not DirAccess.get_directories_at(args[0]).is_empty():
		printerr("Pass an empty temporary profile fixture root after --")
		quit(2)
		return
	for mode in [null,"auto","existing","expedition_v2",StringName(Boundary.CREATE_MODE)]:
		check(not Boundary.new_profile("same_player",mode).ok,"no automatic or ambiguous V2 profile negotiation")
	check(not Boundary.new_profile("../expedition_v2",Boundary.CREATE_MODE).ok,"traversal rejected")
	var mode:=Boundary.new_profile("same_player",Boundary.CREATE_MODE)
	check(mode.ok and mode.relative_root=="expedition_combat_v2_stage/same_player","explicit distinct staged profile")
	var marker:Dictionary=mode.marker
	var owner:=entitlement("counter",["guard","shove","stone_debt","break_stride","shoulder_vault"])
	var exposure:={"run_id":"new-expedition","slots":["guard","shove","","break_stride"]}
	var saved:=Boundary.freeze_launch(marker,owner,exposure)
	check(saved.ok and saved.launch.slots==["guard","shove","","break_stride"],"authorized selection holds exact slot order and hole")
	var persisted:=saved.launch_sha as String
	var proof := attempt()
	var issued:=Boundary.issue(marker,saved.launch,persisted,manifest,proof)
	check(issued.ok and issued.ticket.encounter=="quarry_boss" and issued.ticket.wire_version==2,"versioned boundary only, no fixture simulation")
	var bound:=Boundary.bind(marker,saved.launch,persisted,manifest,proof,issued.ticket)
	check(bound.ok and bound.lock.digest()==issued.ticket.stamp.sha and bound.lock.skill_at(1)=="shove" and bound.lock.skill_at(2)=="",
		"actual codec can bind server-frozen slot map")
	var frame:={"version":2,"tick":1,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_slot":4,"edge":1}
	var typed:=V.parse(frame,bound.lock,1,0)
	check(typed.ok and typed.frame.skill_id=="shove" and not typed.frame.to_map().has("skill_id"),"client sends ordinal only")
	frame["skill_id"]="guard"
	check(not V.parse(frame,bound.lock,1,0).ok,"client cannot send action identity")
	for kit in [["guard","ward_post","","break_stride"],["guard","shove","mine","break_stride"],
			["guard","shove","guard","break_stride"],["guard","shove"],["guard","shove",1,"break_stride"]]:
		check(not Boundary.freeze_launch(marker,owner,{"run_id":"new-expedition","slots":kit}).ok,
			"unentitled/cross-origin/duplicate/malformed slot selection")
	var counterfeit_owner:=owner.duplicate(true)
	counterfeit_owner.profile_id="other_player"
	check(not Boundary.freeze_launch(marker,counterfeit_owner,exposure).ok,"wrong entitlement owner")
	var counterfeit_proposal:=exposure.duplicate(true)
	counterfeit_proposal.manifest_sha=manifest
	check(not Boundary.freeze_launch(marker,owner,counterfeit_proposal).ok,"controller cannot issue rules metadata")
	var reordered:=Boundary.freeze_launch(marker,owner,{"run_id":"new-expedition","slots":["shove","guard","","break_stride"]})
	check(reordered.ok and reordered.launch_sha!=persisted and
		Boundary.issue(marker,reordered.launch,persisted,manifest,proof).error=="frozen_launch_mismatch",
		"legitimate fresh arrangement cannot replace committed launch")
	var invented:=Boundary.issue(marker,reordered.launch,reordered.launch_sha,manifest,proof)
	check(invented.ok and Boundary.bind(marker,saved.launch,persisted,manifest,proof,invented.ticket).error=="ticket_mismatch",
		"self-hashed counterfeit launch and stamp are not the owner's held hash")
	check(Boundary.issue(marker,saved.launch,persisted,"d".repeat(64),proof).error=="manifest_unavailable",
		"archive unavailable: no rewrite to current manifest or V1 fallback")
	exposure.slots[1]="guard"
	owner.eligible_ids.clear()
	owner.manifest_sha="e".repeat(64)
	check(Boundary.issue(marker,saved.launch,persisted,manifest,proof).ticket==issued.ticket,
		"post-launch UI or entitlement/manifest edits cannot rewrite frozen state")
	for change in [{"node":"other_room"},{"attempt":2},{"route_head_sha":"other_tip".sha256_text()},{"threat":1}]:
		var other:=proof.duplicate()
		other.merge(change,true)
		var different:=Boundary.issue(marker,saved.launch,persisted,manifest,other)
		check(different.ok and different.ticket.challenge!=issued.ticket.challenge and
			Boundary.bind(marker,saved.launch,persisted,manifest,other,issued.ticket).error=="ticket_mismatch",
			"node, attempt, route tip, threat each independently fences replay")
	for change in [{"encounter":"fixture"},{"attempt":0},{"threat":true},{"run_id":"other"},{"route_head_sha":"touched"}]:
		var bad:=proof.duplicate()
		bad.merge(change,true)
		check(not Boundary.issue(marker,saved.launch,persisted,manifest,bad).ok,"invalid or training-only attempt")
	var old_ticket: Dictionary =issued.ticket.duplicate(true)
	old_ticket.wire_version=1
	check(not Boundary.bind(marker,saved.launch,persisted,manifest,proof,old_ticket).ok,"no automatic downgrade")
	var hash_only: Dictionary =issued.ticket.duplicate(true)
	hash_only.stamp.sha="6".repeat(64)
	check(not Boundary.bind(marker,saved.launch,persisted,manifest,proof,hash_only).ok,"wrong held stamp")
	var tr_entitlement:=entitlement("trapper",["mine","return_thread","false_trail","draw_snare"])
	var trap:=Boundary.freeze_launch(marker,tr_entitlement,{"run_id":"new-expedition","slots":["mine","return_thread","false_trail","draw_snare"]})
	var trap_issued:=Boundary.issue(marker,trap.launch,trap.launch_sha,manifest,proof)
	var trap_bound:=Boundary.bind(marker,trap.launch,trap.launch_sha,manifest,proof,trap_issued.ticket)
	check(trap_bound.ok and trap_bound.lock.origin_id()=="trapper" and trap_bound.lock.skill_at(0)=="mine"
		and not Boundary.bind(marker,trap.launch,trap.launch_sha,manifest,proof,issued.ticket).ok,
		"second origin uses canonical different slot mapping; cross-origin rejected")
	prove_namespace(args[0],marker,saved)
	if failures==0:
		print("EXPEDITION V2 STAGE BOUNDARY PASS checks=",checks)
	quit(0 if failures==0 else 1)
