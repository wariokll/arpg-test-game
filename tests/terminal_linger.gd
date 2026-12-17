extends SceneTree
## Exercise native presentation semantics without waiting on, or requiring, a native window.
const Host := preload("res://ui/expedition_host/host.gd")
const C := preload("res://core/combat/fixture_combat.gd")

class Probe extends "res://ui/expedition_host/host.gd":
	var arms := 0
	var armed_id := 0
	var froze_before_arm := false
	var persisted_before_arm := false
	func _terminal_linger_enabled() -> bool:
		return true
	func _arm_terminal_timer(view_id: int) -> void:
		arms+=1
		armed_id=view_id
		var visible_view: Control = instance_from_id(view_id)
		froze_before_arm = active_duel==null and _ticket.is_empty() and visible_view.visible 			and not visible_view.is_processing_input() and not visible_view.is_physics_processing() and not desk.visible
		# A second Coordinator must read the terminal decision from disk before the timer can exist.
		var reopened := Coordinator.new()
		var opened := reopened.open_session(data_dir_override,Items.copy_v1(),"local_player",[])
		persisted_before_arm = opened.get("ok",false) and reopened.view()==session.view() 			and session.view().last_battle=="death" and last_submission.get("ok",false)

var failures := 0
var checks := 0

func expect(ok: bool, why: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",why)

func _initialize() -> void:
	call_deferred("_test")

func _open(p: Node) -> Control:
	for id in ["origin_counter","launch"]:
		p.desk._buttons[id].pressed.emit()
	var state: Dictionary = p.session.view()
	p.desk._buttons["room_"+state.choices[0].id].pressed.emit()
	p.desk._buttons.fight.pressed.emit()
	var duel: Control = p.active_duel
	duel.set_physics_process(false) # Drive exact ticks without wall clock.
	return duel

func _test() -> void:
	var normal := Host.new()
	expect(not normal._terminal_linger_enabled(),"headless runs never incur a wall-clock linger")
	normal.free()
	root.size=Vector2i(960,640)
	var paths := "user://terminal-hold-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var probe := Probe.new()
	probe.data_dir_override=ProjectSettings.globalize_path(paths.path_join("committed"))
	root.add_child(probe)
	var duel := _open(probe)
	var old_ticket: Dictionary = probe._ticket.duplicate(true)
	while is_instance_valid(probe.active_duel) and duel.snapshot.tick<250:
		duel.advance_seconds(1.0/C.HZ)
	expect(probe.arms==1 and probe.persisted_before_arm and probe.froze_before_arm,
		"validated journal and fenced input tick exist before cosmetics start")
	expect(is_instance_valid(probe._retired_duel) and not probe.desk.visible and duel.snapshot.outcome=="death",
		"players may see genuine terminal death instead of an early cleared arena")
	var saved: Dictionary = probe.session.view()
	var match_id := probe.armed_id
	var terminal: Dictionary = duel.snapshot.duplicate(true)
	var payload := {"kind":"battle","frames":[],"node":old_ticket.node,"run_id":old_ticket.run_id,"challenge":old_ticket.challenge}
	probe._on_terminal(payload,duel)
	expect(probe.arms==1 and probe.session.view()==saved and duel.advance_seconds(0.1)==0,
		"the old envelope cannot submit again and no new combat ticks run")
	duel.arena.advance_terminal_art(0.15)
	expect(duel.arena.animator.frame(duel.snapshot,false)=="death_b" and duel.snapshot==terminal,
		"death finishes cosmetically without touching the recorded combat result")
	probe._end_terminal_linger(match_id-1)
	expect(is_instance_valid(probe._retired_duel) and not probe.desk.visible,"an unrelated timer cannot clear the display")
	probe._end_terminal_linger(match_id)
	expect(probe._retired_duel==null and probe.desk.visible and probe.session.view()==saved,
		"timer completion returns focus without a second write")
	var reject := Probe.new()
	reject.data_dir_override=ProjectSettings.globalize_path(paths.path_join("rejected"))
	root.add_child(reject)
	duel=_open(reject)
	var before: Dictionary=reject.session.view()
	var ticket: Dictionary=reject._ticket
	reject._on_terminal({"kind":"battle","frames":[],"node":ticket.node,"run_id":ticket.run_id,"challenge":ticket.challenge},duel)
	expect(not reject.last_submission.get("ok",false) and reject.arms==0 and reject._retired_duel==null
		and reject.active_duel==null and reject.desk.visible,"authoritative refusal remains immediate")
	expect(reject.session.view()==before,"failed replay neither writes nor turns into a loss")
	if failures==0:
		print("TERMINAL LINGER PASS checks=%d"%checks)
	quit(1 if failures else 0)
