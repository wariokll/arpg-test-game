extends Control
var projection:Control
var descriptor:Dictionary = {}
func _draw() -> void:
	if not projection or descriptor.is_empty():
		return
	var a:Vector2 = projection.screen_point(Vector2(descriptor.from))
	var b:Vector2 = projection.screen_point(Vector2(descriptor.to))
	var col := Color("71e4d7") if descriptor.usable else Color("93969d")
	if descriptor.kind=="push":
		if not descriptor.contact:
			return
		draw_line(a,b,col,2)
		draw_line(b,b+(a-b).normalized().rotated(0.55)*9,col,2)
		draw_line(b,b+(a-b).normalized().rotated(-0.55)*9,col,2)
	elif descriptor.marked:
		draw_dashed_line(a,b,col,1,6)
		draw_arc(b,7,0,TAU,8,col,2)
