extends "res://ui/duel/duel_arena.gd"
const Rule:=preload("rules.gd")
var room:=""
const ObstacleArt:=preload("obstacle_art.gd")
const COVER_CUE_TICKS:=10
var _cover_tick:=-100
func _set_ops()->Array:
	var ops:=super._set_ops()
	if Rule.admitted(room):ops.append_array(ObstacleArt.commands(Rule.geometry(room),screen_point,size))
	if room=="gallery" and snapshot.get("outcome")=="running" and (
			int(snapshot.get("tick",-1))-_cover_tick in range(COVER_CUE_TICKS)):
		var g:=Rule.geometry(room)
		ops.append_array(ObstacleArt.cover_contact(screen_point(Vector2(g.center))))
	return ops

var _boundary_tick:=-100
var _boundary_cue:=""
func observe_snapshot(next:Dictionary,events:Array,accepted_frame:Dictionary={}) -> void:
	var t:=int(next.get("tick",-1))
	if t<snapshot.get("tick",0):
		_boundary_tick=-100
		_boundary_cue=""
		_cover_tick=-100
	if room=="gallery" and t==snapshot.get("tick",-2)+1 and accepted_frame.get("tick",-1)==t and (
			next.get("phase")=="active" and next.get("strike_spent",false)):
		for event:Dictionary in events:
			if event.get("tick")==t and _pillar_intercept(event):
				_cover_tick=t
				break
	if t>_boundary_tick and _boundary_cue=="mine_blocked" and next.get("mine_placed")==t:
		for event:Dictionary in events:
			if event.get("tick")==t and event.get("kind")=="place" and event.get("skill_id")=="mine" \
					and event.get("source")==C.PLAYER and event.get("target")==C.MINE:
				_boundary_tick=t
				_boundary_cue=""
				break
	if t>_boundary_tick:
		for event:Dictionary in events:
			if event.get("tick")==t and event.get("kind") in ["dash_slide","dash_blocked","mine_blocked"]:
				_boundary_tick=t
				_boundary_cue=event.kind
				break
	super.observe_snapshot(next,events,accepted_frame)

func _pillar_intercept(event:Dictionary)->bool:
	return (event.get("kind")=="cover_stops_contact" and event.get("effect_id")=="room_pillar" and
			event.get("skill_id")=="sentinel_slam" and event.get("source")==C.ENEMY and
			event.get("target")==C.PLAYER and event.get("amount")==0)

func art_commands()->Array:
	var ops:=super.art_commands()
	if snapshot.is_empty() or size.x<=0 or size.y<=0 or _boundary_cue.is_empty() or snapshot.tick-_boundary_tick not in range(8):return ops
	var p:=screen_point(Vector2(snapshot.x,snapshot.y))+Vector2(0,12)
	var bars:Array=[]
	if _boundary_cue in ["dash_blocked","mine_blocked"]:
		bars=[[Vector2(-5,-5),Vector2(5,5)],[Vector2(-5,5),Vector2(5,-5)]]
	else:
		var v:=Vector2(1,0.5).normalized()*6
		bars=[[-v+Vector2(0,-3),v+Vector2(0,-3)],[-v+Vector2(0,3),v+Vector2(0,3)]]
	var cue_start:=ops.size()
	for bar:Array in bars:
		var ends:=PackedVector2Array([p+bar[0],p+bar[1]])
		ops.append(F.line_cmd(ends,Color("#132024"),4.0))
		var mark:=F.line_cmd(ends,Color("#f3a451"),2.0)
		mark["private_motion"]=_boundary_cue
		ops.append(mark)
	var danger:=threat_view()
	if danger.is_empty():return ops
	var path:PackedVector2Array=danger.outline.duplicate()
	path.remove_at(path.size()-1)
	var active:bool=danger.mode=="active"
	var shape:=F.commands(path,F.Phase.ACTIVE if active else F.Phase.WINDUP)
	var suffix:=shape.slice(1,3) if active else shape.slice(1)
	suffix.append_array(_lunge_marker(danger.zone))
	var before_rim:=cue_start-suffix.size()
	if not suffix.is_empty() and before_rim>=0 and ops.slice(before_rim,cue_start)==suffix:
		return ops.slice(0,before_rim)+ops.slice(cue_start)+suffix
	# Unknown rendering contract: no motion mark may be drawn over a verified warning.
	return ops.slice(0,cue_start)

# Keep the actual device/arming pips. The outline only indicates the usable
# portion of the standard radius; geometry still belongs to the reducer.
func _mine_ops()->Array:
	var ops:=super._mine_ops()
	if not Rule.admitted(room) or ops.is_empty() or snapshot.archetype!="trapper" or snapshot.has("active_signature"):
		return ops
	var center:=Vector2i(snapshot.mine_x,snapshot.mine_y)
	var clipped:Array=[]
	var arc:=PackedVector2Array()
	for i in range(65):
		var at:=center+Vector2i((Vector2.RIGHT.rotated(TAU*float(i%64)/64.0)*float(C.MINE_RADIUS-1)).round())
		if Rule.mine_contact(room,center,at):
			arc.append(screen_point(Vector2(at)))
		else:
			if arc.size()>1:clipped.append(_private_mine_arc(arc))
			arc=PackedVector2Array()
	if arc.size()>1:clipped.append(_private_mine_arc(arc))
	return clipped+ops.slice(1)

func _private_mine_arc(points:PackedVector2Array)->Dictionary:
	var op:=F.line_cmd(points,Color(MINE,0.65),1.5)
	op["private_mine_arc"]=true
	return op
