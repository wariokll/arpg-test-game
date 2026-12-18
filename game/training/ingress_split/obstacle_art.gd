extends RefCounted
const F:=preload("res://art/quarry/footprint.gd")
const GALLERY_RISE:=78.0
static func _fill(pts:PackedVector2Array, color:Color, tag:String)->Dictionary:
	return {"type":"fill","points":pts,"color":color,"private_material":tag}
static func _line(pts:PackedVector2Array,color:Color,width:float,tag:String)->Dictionary:
	var row:=F.line_cmd(pts,color,width)
	row["private_material"]=tag
	return row
static func _poly(p:Callable,corners:Array)->PackedVector2Array:
	var pts:=PackedVector2Array()
	for v:Vector2 in corners:pts.append(p.call(v))
	return pts
static func _ring(p:Callable, center:Vector2, radius:float, n:int, lift:=0.0)->PackedVector2Array:
	var pts:=PackedVector2Array()
	for i:int in range(n+1):
		var loc:Vector2=p.call(center+Vector2.RIGHT.rotated(TAU*float(i)/n)*radius)
		pts.append(loc+Vector2(0,-lift))
	return pts
static func _gallery(g:Dictionary,p:Callable)->Array:
	var ops:Array=[]
	var c:=Vector2(g.center)
	var base:=_ring(p,c,float(g.radius),24)
	var rise:=GALLERY_RISE
	var top:=_ring(p,c,float(g.radius),24,rise)
	var middle:Vector2=p.call(c)
	# Visible stone facets grow vertically from the exact circular contact, with no footprint expansion.
	ops.append(_fill(base,Color("#2b2b32"),"gallery_stone"))
	for i:int in range(24):
		var mid:Vector2=base[i].lerp(base[i+1],0.5)
		if mid.y<=middle.y:continue
		var shade:=Color("#514743") if mid.x<middle.x else Color("#353947")
		if i in [3,4,5]:shade=Color("#6b5546")
		ops.append(_fill(PackedVector2Array([base[i],base[i+1],top[i+1],top[i]]),shade,"gallery_stone"))
		ops.append(_fill(PackedVector2Array([base[i],base[i+1],base[i+1]-Vector2(0,4),base[i]-Vector2(0,4)]),Color("#272c34"),"gallery_foot"))
		if i in [2,6,9]:
			ops.append(_line(PackedVector2Array([base[i]-Vector2(0,6),top[i]+Vector2(0,5)]),Color("#2b2830"),1.0,"gallery_cut"))
	ops.append(_fill(top,Color("#a38c68"),"gallery_cap"))
	ops.append(_fill(_ring(p,c,float(g.radius)*0.68,12,rise),Color("#65554a"),"gallery_cap"))
	var notch:=_poly(p,[c+Vector2(-9,0),c+Vector2(-2,3),c+Vector2(0,-2),c+Vector2(9,-3)])
	for j:int in range(notch.size()):notch[j]-=Vector2(0,rise)
	ops.append(_line(notch,Color("#9e744f"),2.0,"gallery_cut"))
	var contact:=_line(base,Color("#a09177"),2.0,"gallery_foot")
	contact["private_boundary"]="pillar"
	ops.append(contact)
	return ops
static func _banks(g:Dictionary,p:Callable,viewport:Vector2)->Array:
	var ops:Array=[]
	var limit:float=float(g.half_x)
	var bank:float=float(g.half_y)
	ops.append(_fill(_poly(p,[Vector2(-limit,-bank),Vector2(limit,-bank),Vector2(limit,bank),Vector2(-limit,bank)]),Color("#5d798447"),"sluice_floor"))
	for side:int in [-1,1]:
		var y:=float(side)*bank
		var outer:=y+float(side)*16.0
		var inner_edge:=_poly(p,[Vector2(-limit,y),Vector2(limit,y)])
		var outer_edge:=_poly(p,[Vector2(-limit,outer),Vector2(limit,outer)])
		# Tinted corridor spans only legal y; the iron web and rivets stand on the OUTSIDE of limiting rails.
		ops.append(_fill(PackedVector2Array([inner_edge[0],inner_edge[1],outer_edge[1],outer_edge[0]]),Color("#293744"),"sluice_web"))
		ops.append(_line(outer_edge,Color("#1a2638"),2.0,"sluice_web"))
		ops.append(_line(inner_edge,Color("#1a2638"),5.0,"sluice_track"))
		var rail:=_line(inner_edge,Color("#90a0ae"),2.0,"sluice_track")
		rail["private_boundary"]="banks"
		ops.append(rail)
		for k:int in range(-13,14):
			var pin:Vector2=p.call(Vector2(float(k)*144.0,y+float(side)*11.0))
			if not Rect2(Vector2.ZERO,viewport).grow(4.0).has_point(pin):continue
			pin=pin.round()
			ops.append(_fill(PackedVector2Array([pin+Vector2(-2,-1),pin+Vector2(1,-1),pin+Vector2(2,0),pin+Vector2(1,1),pin+Vector2(-2,1)]),Color("#647881"),"sluice_rivet"))
		for i:int in [0,1]:
			ops.append(_line(PackedVector2Array([inner_edge[i],outer_edge[i]]),Color("#6f8691"),3.0,"sluice_cap"))
	return ops
static func commands(g:Dictionary,project_point:Callable,viewport:Vector2)->Array:
	if g.get("kind")=="pillar":return _gallery(g,project_point)
	if g.get("kind")=="banks":return _banks(g,project_point,viewport)
	return []

static func _chip(anchor:Vector2, outline:Array, color:Color)->Dictionary:
	var pts:=PackedVector2Array()
	for offset:Vector2 in outline:pts.append(anchor+offset)
	return {"type":"fill","points":pts,"color":color,"private_cover":"contact"}

## A short masonry stamp, attached to the top of the existing pillar. Not a
## floor outline or range cue. Its silhouette reads without color or flashing.
static func cover_contact(foot:Vector2)->Array:
	var at:=(foot-Vector2(0,GALLERY_RISE+20.0)).round()
	return [
		_chip(at,[Vector2(-1,4),Vector2(2,4),Vector2(2,20),Vector2(-1,20)],Color("#272a32")),
		_chip(at,[Vector2(0,6),Vector2(1,6),Vector2(1,18),Vector2(0,18)],Color("#827b67")),
		_chip(at,[Vector2(-7,-5),Vector2(-5,-5),Vector2(-5,-6),Vector2(7,-6),
			Vector2(7,4),Vector2(5,4),Vector2(5,6),Vector2(-7,6)],Color("#211f26")),
		_chip(at,[Vector2(-5,-4),Vector2(5,-4),Vector2(5,-2),Vector2(-5,-2)],Color("#dfceab")),
		_chip(at,[Vector2(-5,1),Vector2(1,1),Vector2(1,0),Vector2(5,0),Vector2(5,3),
			Vector2(-5,3)],Color("#9e967f")),
	]
