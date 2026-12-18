extends "res://ui/hub/hub.gd"
func _launch_entropy()->PackedByteArray:
	return "05000000000000000000000000000000".hex_decode()

const IngressSession:=preload("session.gd")
func _state()->Dictionary:
	var s:=super._state()
	if not s.is_empty() and _session is IngressSession and _session.is_complete():
		s=s.duplicate(true)
		s["private_ingress_complete"]=true
		s["choices"]=[]
	return s
func _show_landing_note(s:Dictionary)->void:
	super._show_landing_note(s)
	if s.get("private_ingress_complete",false):
		_label(_list,"Упражнение завершено. Выбор у Маяка засчитан только в этой пробе; дальнейший маршрут недоступен.",20,INK).name="IngressComplete"
