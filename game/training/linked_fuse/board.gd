extends Control
## Canvas consumes only measured room marks. The two lane guides are cues,
## never collision geometry, permissions, or a predicted enemy path.
const FLOOR:=Color("#152634")
const BOARD:=Color("#0c1721")
const TEXT:=Color("#eaf3f2")
const MUTED:=Color("#708b94")
const CHARGING:=Color("#f0ba70")
const LIVE:=Color("#8df5e4")
const TARGET:=Color("#f29075")
var _model:Dictionary={}

func present(data:Dictionary)->void:
	_model=data.duplicate(true)
	queue_redraw()

func marks()->Dictionary:
	var out:=_model.duplicate(true)
	if out.is_empty():return out
	var x0:=minf(-520,Vector2(out.hero).x-110)
	var x1:=maxf(1050,Vector2(out.enemy).x+100)
	var y:=maxf(250,maxf(absf(Vector2(out.hero).y),absf(Vector2(out.enemy).y))+130)
	for n:Vector2i in out.nodes:y=maxf(y,absf(n.y)+95)
	var area:=Rect2(Vector2(14,14),size-Vector2(28,28))
	var scale_px:=maxf(0.01,minf(area.size.x/(x1-x0),area.size.y/(2*y)))
	out.area=area
	out.scale_px=scale_px
	out.zero=area.get_center()-Vector2(x0+x1,0)*0.5*scale_px
	return out

func _world(v:Vector2i,m:Dictionary)->Vector2:
	return m.zero+Vector2(v)*m.scale_px

func _dashes(a:Vector2,b:Vector2,color:Color,width:float)->void:
	var segments:=maxi(1,int(a.distance_to(b)/9.0))
	for i:int in range(0,segments,2):
		draw_line(a.lerp(b,float(i)/segments),a.lerp(b,float(i+1)/segments),color,width)

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),BOARD)
	var m:=marks()
	if m.is_empty():return
	draw_rect(m.area,FLOOR)
	for lane:int in [-1,1]:
		var color:=Color("#558e94") if lane==m.route else Color("#375763")
		var y:int=lane*119
		_dashes(_world(Vector2i(-330,y),m),_world(Vector2i(430,y),m),color,1.0)
		var pin:=_world(Vector2i(430,y),m)
		draw_string(ThemeDB.fallback_font,pin+Vector2(8,4),"Верх" if lane<0 else "Низ",HORIZONTAL_ALIGNMENT_LEFT,-1,14,TEXT)
	var hazard:Dictionary=m.hazard
	if not hazard.is_empty():
		var at:=_world(Vector2i(hazard.x,hazard.y),m)
		if hazard.shape=="disk":
			draw_arc(at,hazard.radius*m.scale_px,0,TAU,48,TARGET,2.0,true)
		elif hazard.shape=="strip":
			var half:Vector2=Vector2(hazard.half_x,hazard.half_y)*float(m.scale_px)
			draw_rect(Rect2(at-half,half*2),TARGET,false,2.0)
	var kind:String=m.kind
	if kind=="disk":
		var at:=_world(m.nodes[0],m)
		draw_arc(at,m.radius*m.scale_px,0,TAU,40,LIVE if m.armed else CHARGING,2.0,true)
		draw_circle(at,4.0,CHARGING)
	elif kind=="fuse":
		if m.nodes.size()==2:
			var a:=_world(m.nodes[0],m)
			var b:=_world(m.nodes[1],m)
			if m.armed:draw_line(a,b,LIVE,3.0,true)
			else:_dashes(a,b,CHARGING,2.0)
		for n:Vector2i in m.nodes:
			draw_arc(_world(n,m),6.0,0,TAU,18,CHARGING,2.0,true)
	var hero:=_world(m.hero,m)
	var enemy:=_world(m.enemy,m)
	draw_circle(hero,9.0,TEXT)
	draw_circle(enemy,15.0,TARGET)
	draw_line(hero,hero+Vector2(m.aim).normalized()*23.0,LIVE,2.0)
	draw_rect(m.area,MUTED,false,1.0)
