extends SceneTree

const Store := preload("res://core/meta/checkpoint_store.gd")
const Meta := preload("res://core/meta/expedition.gd")
const Items := preload("res://core/items/items.gd")
var raw: Dictionary
var failed := false

func expect(value: bool, message: String) -> void:
	if not value:
		failed = true
		printerr("FAIL: ",message)

func command(state: Dictionary, id: String, kind: String, body := {}) -> Dictionary:
	return {"id":id,"profile_id":"operator","run_id":"trial1","profile_rev":state.profile.revision,
		"run_rev":state.run.revision,"kind":kind,"body":body}

func takeover_fault(target: String) -> Callable:
	return func(stage: String) -> void:
		if stage == target:
			print("REACHED ",stage)
			OS.kill(OS.get_process_id())

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var root: String = args[0]
	var action: String = args[1]
	var gate := root.get_base_dir()
	raw = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../data/items/catalog_v1.json")))
	var state := Store.load(root)
	match action:
		"init":
			var result := Store.initialize(root,Meta.new_pair(raw,"operator"))
			expect(result.ok and result.get("generation")==0,"initialize")
			expect(not Store.initialize(root,Meta.new_pair(raw,"operator")).ok,"cannot overwrite genesis")
			expect(not Store.inspect("user://").ok,"explicit absolute private root")
			expect(not Store.inspect(ProjectSettings.globalize_path("res://")).ok,"reject project path")
		"init_geared":
			var relic: Dictionary = Items.roll(raw,1,"relic","echo_seal","starting").item
			var tool: Dictionary = Items.roll(raw,1,"tool","trail_staff","starting").item
			var result := Store.initialize(root,Meta.new_pair(raw,"operator",[relic,tool]))
			expect(result.ok and result.profile.payload.owned.size()==2,"geared profile")
		"launch_geared":
			var relic: Dictionary = Items.roll(raw,1,"relic","echo_seal","starting").item
			var tool: Dictionary = Items.roll(raw,1,"tool","trail_staff","starting").item
			var body := {"seed":7,"selection":{"relic_1":relic.instance_id,"main_hand":tool.instance_id},"insured":tool.instance_id}
			var result := Store.commit(root,raw,command(state,"launch1","launch",body),state.head)
			expect(result.ok and result.run.payload.risk.instance_id==relic.instance_id,"risk stored before actual death")
		"die":
			var result := Store.commit(root,raw,command(state,"death1","die"),state.head)
			expect(result.ok and result.run.payload.stage=="dead" and result.receipt.outcome.lost.size()==1,"death loses pending")
			expect(result.profile.payload.owned.size()==3 and result.profile.payload.knowledge.has("first_landmark"),"persistent milestone and original gear retained")
			expect(result.profile.payload.wear.size()==1 and result.receipt.outcome.wear==state.run.payload.risk,"exactly one real wear entry")
		"death_read":
			var relic: Dictionary = Items.roll(raw,1,"relic","echo_seal","starting").item
			expect(state.ok and state.generation==4 and state.profile.payload.owned[relic.instance_id]==relic and state.profile.payload.wear.has(relic.instance_id),"read worn profile in a new process without mutating item")
			expect(state.receipt.outcome.wear.instance_id==relic.instance_id and state.receipt.outcome.wear.to+1==state.receipt.outcome.wear.from,"named one-point loss in durable receipt")
		"launch":
			var result := Store.commit(root,raw,command(state,"launch1","launch",{"seed":7,"selection":{},"insured":""}),state.head)
			expect(result.ok and result.get("generation")==1 and result.run.payload.stage=="outbound","launch")
		"found", "alternate":
			var base := "echo_seal" if action == "found" else "angle_lens"
			var loot: Dictionary = Items.roll(raw,7,"common",base,"trial1").item
			var result := Store.commit(root,raw,command(state,"loot1","found",{"item":loot}),state.head)
			expect(result.ok and result.get("generation")==2 and result.run.payload.pending[loot.instance_id]==loot,"reloaded drop")
		"landmark":
			var first: Dictionary = Items.roll(raw,7,"left","angle_lens","trial1").item
			var second: Dictionary = Items.roll(raw,7,"right","echo_seal","trial1").item
			var result := Store.commit(root,raw,command(state,"land1","landmark",{"options":[first,second],"choice":first.instance_id}),state.head)
			expect(result.ok and result.get("generation")==3 and result.profile.payload.owned.has(first.instance_id),"reloaded landmark")
		"leave", "fault_before", "fault_after", "fault_profile", "pause":
			var phase := Callable()
			match action:
				"fault_before":
					phase = takeover_fault("before_marker")
				"fault_after":
					phase = takeover_fault("after_marker")
				"fault_profile":
					phase = takeover_fault("after_profile")
				"pause":
					phase = func(stage: String) -> void:
						if stage == "after_profile":
							var ready := FileAccess.open(gate.path_join("writer-ready"),FileAccess.WRITE)
							ready.store_string("ok")
							ready.close()
							for i in range(500):
								if FileAccess.file_exists(gate.path_join("writer-resume")):
									return
								OS.delay_msec(10)
							expect(false,"writer gate timed out")
			var op := command(state,"leave1","evacuate")
			var result := Store.commit(root,raw,op,state.head,phase)
			expect(result.ok and result.run.payload.stage=="evacuated" and result.receipt.outcome.secured_now.size()==1,"reloaded evacuation")
		"retry":
			var op := command(state,"leave1","evacuate")
			op.run_rev -= 1
			op.profile_rev -= 1
			var result := Store.commit(root,raw,op,[])
			expect(result.ok and result.retry and result.generation==state.generation and result.receipt==state.receipt,"retry same receipt after restart without new marker")
			op.kind = "die"
			expect(Store.commit(root,raw,op,[]).get("error") == "op_id_conflict","alternate terminal outcome rejected after restart")
		"stale_equal":
			var current := Store.load(root)
			var other := Store.load(args[2])
			expect(current.generation==other.generation and current.profile.revision==other.profile.revision and current.run.revision==other.run.revision and current.head!=other.head,"diverged pair with equal revisions")
			var result := Store.commit(root,raw,command(other,"leave1","evacuate"),other.head)
			expect(result.get("error") == "stale_heads","alternate expected pair rejected")
			var older := command(current,"other-evac","evacuate")
			older.run_rev -= 1
			expect(Store.commit(root,raw,older,current.head).get("error")=="stale_revision","old revision rejected on latest pair")
		"locked":
			expect(state.get("error")=="locked","read fails closed while lock persists")
			expect(Store.commit(root,raw,{},[]).get("error")=="lock_unavailable","do not steal lock")
		"inspect":
			var diagnosis := Store.inspect(root)
			var expected := int(args[2])
			var reason: String = args[3]
			var last: Dictionary = diagnosis if diagnosis.ok else diagnosis.get("last_complete",{})
			expect(last.get("generation",-1)==expected,"last complete generation")
			expect(diagnosis.get("error","ok")==reason,"inspect reason: %s" % str(diagnosis.get("error")))
			if args.size() > 4:
				expect(diagnosis.lock_present==(args[4]=="locked"),"observed writer lock")
			if reason!="ok" and not diagnosis.lock_present:
				expect(not state.ok and Store.commit(root,raw,{},[]).get("error")==reason,"no implicit fallback/write")
		"corrupt_metadata", "mixed_pair":
			var path := root.path_join(Store._name(int(args[2]),"commit"))
			var prior := FileAccess.get_file_as_bytes(path)
			var marker: Dictionary = bytes_to_var(prior.slice(64))
			if action == "mixed_pair":
				# Both payloads and the marker checksum are individually valid.
				# Updating the external SHA must not permit a mixed pair.
				var copied := FileAccess.get_file_as_bytes(root.path_join(Store._name(int(args[2])-1,"profile")))
				var file_out := FileAccess.open(root.path_join(Store._name(int(args[2]),"profile")),FileAccess.WRITE)
				file_out.store_buffer(copied)
				file_out.close()
				marker.profile_sha = Store._sha(copied)
			else:
				marker.generation = 12345
			var bytes := var_to_bytes(marker)
			var file := FileAccess.open(path,FileAccess.WRITE)
			file.store_buffer(Store._sha(bytes).to_ascii_buffer()+bytes)
			file.close()
		_:
			expect(false,"unexpected command")
	if not failed:
		print("STORE PASS ",action)
	quit(1 if failed else 0)
