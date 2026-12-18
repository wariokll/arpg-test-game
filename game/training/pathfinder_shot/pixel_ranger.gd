extends RefCounted
## Original Pathfinder cels. Pixel layout only: no input, timing or collisions.
const HOOD:=[
	"......ooo......",
	".....ocmco.....",
	"....ocmmhco....",
	"....ochhhco....",
	"..o.ocfksco....",
	".oqo.occco.....",
	".oqoocscsoco...",
	".oqocsjjccsco..",
	"oqoocsjjjcsho..",
	"oqoccssjjccho..",
	".oocsccdccco...",
	"..oddcdddco....",
	"..oddoddo......",
	"...oo.oo......."
]
const DYES:={
	"o":Color("#101b25"), "c":Color("#25565e"), "m":Color("#3c7c78"),
	"h":Color("#77afa0"), "s":Color("#477f81"), "f":Color("#bf9670"),
	"k":Color("#624944"), "q":Color("#b97949"), "j":Color("#9d5a40"),
	"d":Color("#223d4c"),
}
const OUTLINE:=Color("#101b25")
const BOOT:=Color("#53413d")
const WOOD:=Color("#c4824b")
const BRASS:=Color("#f4bd6f")
const STRING:=Color("#b7c5aa")
const STEEL:=Color("#f6efe0")
const SHAFT:=Color("#d49c57")
const FEATHER:=Color("#84c4b8")

static func _cell(out:Array,p:Vector2,ink:Color,clip:Rect2)->void:
	var r:=Rect2(p-Vector2.ONE,Vector2(2,2)).intersection(clip)
	if r.has_area():out.append([r,ink])

static func _at(out:Array,p:Vector2,f:Vector2,u:int,v:int,ink:Color,clip:Rect2)->void:
	var n:=Vector2(-f.y,f.x)
	_cell(out,p+(f*u+n*v).round()*2,ink,clip)

static func _bow(out:Array,p:Vector2,f:Vector2,pose:String,clip:Rect2)->void:
	var reach:int={"brace":7,"release":8,"recover":5}.get(pose,4)
	var grip:=p if pose in ["brace","release"] else p+Vector2(0,4)
	var chord:=reach-3
	var pull:=chord-(3 if pose=="brace" else 0)
	for v:int in range(-4,5):
		var u:=roundi(lerpf(pull,chord,absf(float(v))*0.25))
		_at(out,grip,f,u,v,STRING,clip)
	for sign_side:int in [-1,1]:
		for i:int in range(5):
			var bend:int=[0,0,-1,-2,-3][i]
			_at(out,grip,f,reach+bend,i*sign_side,OUTLINE,clip)
			_at(out,grip,f,reach+bend+1,i*sign_side,BRASS if i in [1,4] else WOOD,clip)
	_at(out,grip,f,reach,0,WOOD,clip)
	if pose=="brace":
		_at(out,grip,f,pull,1,BRASS,clip)
	elif pose=="release":
		_at(out,grip,f,pull-2,2,BRASS,clip)

static func hero(anchor:Vector2,aim:Vector2i,pose:String,step:int,clip:Rect2)->Array:
	var out:Array=[]
	var mirror:=-1 if aim.x<0 else 1
	var f:=Vector2.RIGHT if aim==Vector2i.ZERO else Vector2(aim).normalized()
	var left:=Vector2i(-3,7+int(step<0)*2)
	var right:=Vector2i(1,7+int(step>0)*2)
	for boot:Vector2i in [left,right]:
		for dx:int in range(2):
			_cell(out,anchor+Vector2((boot.x+dx)*mirror,boot.y)*2,BOOT,clip)
			_cell(out,anchor+Vector2((boot.x+dx)*mirror,boot.y+1)*2,OUTLINE,clip)
	if aim.y<0:_bow(out,anchor,f,pose,clip)
	for y:int in range(HOOD.size()):
		var row:String=HOOD[y]
		for x:int in range(row.length()):
			var c:=row.substr(x,1)
			if c!=".":
				_cell(out,anchor+Vector2((x-7)*mirror,y-7)*2,DYES[c],clip)
	if aim.y>=0:_bow(out,anchor,f,pose,clip)
	return out

static func arrow(at:Vector2,dir:Vector2,clip:Rect2)->Array:
	var out:Array=[]
	if dir==Vector2.ZERO:return out
	var f:=dir.normalized()
	for i:int in range(-7,0):_at(out,at,f,i,0,SHAFT,clip)
	for side:int in [-1,1]:
		_at(out,at,f,-7,side,FEATHER,clip)
		_at(out,at,f,-6,side,FEATHER,clip)
		_at(out,at,f,-2,side,SHAFT,clip)
		_at(out,at,f,-1,side,STEEL,clip)
	_at(out,at,f,-1,0,STEEL,clip)
	_at(out,at,f,0,0,STEEL,clip)
	return out
