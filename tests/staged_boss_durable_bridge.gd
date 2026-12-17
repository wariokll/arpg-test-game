extends SceneTree
const B := preload("res://training/expedition_v2_stage/boundary.gd")
const R := preload("res://training/expedition_v2_stage/boss_replay.gd")
const CONTRACT := "durable-quarry-boss-fixture/1"

## Intentionally hard-binds one disposable profile. No access to app user data,
## production authority, save directories, or loot.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [0,1]:
		quit(2)
		return
	var marker: Dictionary = B.new_profile("crit_proof", B.CREATE_MODE).marker
	var entitlement := {"profile_id":"crit_proof","origin":"counter","eligible_ids":["guard"],
		"manifest_sha":R.MANIFEST_SHA,"graph_sha":"c".repeat(64)}
	var fixed := B.freeze_launch(marker,entitlement,{"run_id":"quarry_c","slots":["","guard","",""]})
	var attempt := {"run_id":"quarry_c","node":"breach","attempt":1,"route_head_sha":"a".repeat(64),
		"encounter":"quarry_boss","threat":0}
	var issued := B.issue(marker,fixed.launch,fixed.launch_sha,R.MANIFEST_SHA,attempt)
	if not issued.ok:
		quit(2)
		return
	if args.is_empty():
		print("BRIDGE ",JSON.stringify({"contract":CONTRACT,"marker":marker,"launch":fixed.launch,
			"held_launch_sha":fixed.launch_sha,"attempt":attempt,"ticket":issued.ticket}))
	else:
		var encoded := args[0]
		if encoded.length()>50400 or encoded.length()%2!=0 or not encoded.is_valid_hex_number(false):
			print("BRIDGE ",JSON.stringify({"ok":false,"error":"frame_tape_size"}))
			quit()
			return
		var result := R.replay(marker,fixed.launch,fixed.launch_sha,attempt,issued.ticket,encoded.hex_decode())
		if result.ok:
			print("BRIDGE ",JSON.stringify({"ok":true,"outcome":result.state.outcome,"tick":result.state.tick,
				"proof_sha":result.proof_sha}))
		else:
			print("BRIDGE ",JSON.stringify({"ok":false,"error":result.error}))
	quit()
