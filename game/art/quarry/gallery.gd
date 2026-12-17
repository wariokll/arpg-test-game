extends Node2D
const Study := preload("res://art/quarry/study.gd")
var textures := {}

func _ready() -> void:
	for key: String in Study.NAMES:
		textures[key] = load(Study.ROOT+key+".svg")
	get_viewport().size_changed.connect(queue_redraw)

func _draw() -> void:
	for op: Dictionary in Study.scene(get_viewport_rect().size):
		match op.type:
			"sprite": draw_texture_rect(textures[op.key],op.rect,false)
			"fill": draw_colored_polygon(op.points,op.color)
			"line": draw_polyline(op.points,op.color,op.width,true)
