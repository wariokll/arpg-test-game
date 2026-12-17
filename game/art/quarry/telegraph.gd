extends Node2D
## Presentation only; consumer positions this node at the projected attack origin.
const Footprint := preload("res://art/quarry/footprint.gd")
var operations: Array = []

func set_footprint(projected_local_points: PackedVector2Array, phase: int) -> void:
	operations = Footprint.commands(projected_local_points, phase)
	queue_redraw()

func _draw() -> void:
	for op: Dictionary in operations:
		if op.type == "fill":
			draw_colored_polygon(op.points,op.color)
		else:
			draw_polyline(op.points,op.color,op.width,true)
