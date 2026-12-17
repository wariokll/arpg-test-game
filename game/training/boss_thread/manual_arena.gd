extends "res://ui/duel/duel_arena.gd"
## Only manual.tscn instantiates this presentation adapter.
const Cue:=preload("res://art/pixel_quarry/thread_cues/presentation.gd")
# Purely cosmetic, measured in accepted ticks so pause, focus loss and replay
# never create or age a glyph off the actual fight clock. Both FX modes agree.
const TOKEN_TICKS:=18
var _cue_stage:=""
var _landing:=Vector2.ZERO
var _visual_token:Dictionary={}

func set_thread_projection(state:Dictionary, next_action:Dictionary)->void:
	_cue_stage=""
	if state.is_empty() or state.boss.outcome!="running":
		_visual_token={}
	else:
		if not _visual_token.is_empty() and state.boss.tick-_visual_token.tick>=TOKEN_TICKS:
			_visual_token={}
		if not state.anchor.is_empty():
			_landing=Vector2(state.anchor.at)
			_cue_stage="ready" if next_action.mode=="recall" and next_action.available else "planted"
	queue_redraw()

func observe_thread_effect(before:Dictionary, accepted:Dictionary, effects:Array)->void:
	# Placement/readiness are projected from the actual state, never inferred
	# from an input event. Echoes only appear on confirmed recall or expiry.
	if before.anchor.is_empty() or accepted.boss.outcome!="running":
		return
	var recall:=effects.has("thread_recalled")
	if not recall and not effects.has("thread_expired"):
		return
	_visual_token={"stage":"recalled" if recall else "expired", "tick":accepted.boss.tick,
		"landing":Vector2(accepted.boss.x,accepted.boss.y) if recall else Vector2(before.anchor.at),
		"departure":Vector2(before.boss.x,before.boss.y)}

func _below_enemy_signals(signal_ops:Array, lunge_ops:Array)->Array:
	if snapshot.is_empty():
		return []
	var stage:=_cue_stage
	var at:=_landing
	var departure:=_landing
	var progress:=0.0
	if stage.is_empty():
		if _visual_token.is_empty(): return []
		stage=_visual_token.stage
		at=_visual_token.landing
		departure=_visual_token.departure
		progress=float(snapshot.tick-_visual_token.tick)/TOKEN_TICKS
	var cues:=Cue.commands(stage,screen_point(at),screen_point(departure),_reduced_effects,progress,signal_ops+lunge_ops)
	for op:Dictionary in cues:
		op["type"]="thread_cue"
	return cues

func _draw_extra_op(op:Dictionary)->void:
	if op.type=="thread_cue":
		Cue.draw_cues(self,[op])
