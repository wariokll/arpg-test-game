extends "res://ui/duel/duel.gd"
const Private:=preload("authority.gd")
var adjudicator:Private.Fight

func begin_private(match_:Private.Fight)->bool:
	if adjudicator!=null or match_==null or match_.view().tick!=0:return false
	adjudicator=match_
	var t:=match_.ticket()
	return begin_challenge(t,[],match_.record.bind(t.duplicate(true)))

func _step_challenge(before:Dictionary,frame:Variant)->Dictionary:
	if adjudicator==null:return C._bad(before,"private_steady_required")
	return adjudicator.preview_step(before,frame)

func _sync_view()->void:
	super._sync_view()
	if adjudicator!=null:
		title_label.text="ЧАСТНАЯ ПРОБА   /   МОСТКИ"
