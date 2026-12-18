extends "host.gd"
## Standalone front door. The existing private ingress runner owns all combat;
## do not call the campaign host's profile-opening implementation.
const PlayableDesk:=preload("playable_desk.gd")

func _ready()->void:
	session=IngressSession.new()
	session.start()
	desk=Desk.instantiate()
	desk.set_script(PlayableDesk)
	desk.visual_effects=visual_effects
	desk.trial_restarted.connect(_restart_trial)
	add_child(desk)
	desk.bind_session(session,Items.copy_v1())
	desk.combat_requested.connect(_open_duel)
	visual_effects.changed.connect(_on_visual_effects_changed)

func _restart_trial()->void:
	if is_instance_valid(active_duel) or not _ticket.is_empty() or _retired_duel_id!=0 or not session.is_complete():
		return
	session=IngressSession.new()
	session.start()
	last_submission={}
	desk.bind_session(session,Items.copy_v1())
