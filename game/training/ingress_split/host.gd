extends "res://ui/expedition_host/host.gd"
const IngressSession:=preload("session.gd")
const IngressDuel:=preload("duel.gd")
const IngressDesk:=preload("desk.gd")
func _ready()->void:
	session=IngressSession.new()
	session.start()
	desk=Desk.instantiate()
	desk.set_script(IngressDesk)
	desk.visual_effects=visual_effects
	add_child(desk)
	desk.bind_session(session,Items.copy_v1())
	desk.combat_requested.connect(_open_duel)
	visual_effects.changed.connect(_on_visual_effects_changed)
func _make_duel(ticket:Dictionary)->Control:
	var trial:=Duel.instantiate()
	trial.set_script(IngressDuel)
	trial.room=ticket.node
	return trial
