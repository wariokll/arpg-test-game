extends "res://training/spillway_probe/camp.gd"
## Presentation/input only: no Coordinator, journal path, receipt or loot.
signal reached_crossing
var _signalled:=false

# The west/east shapes are repeated as an illustration, not flow direction.
const BANK_CELS:={
	"calm":[
		["..............","..............","..ssssssss....",".smmhhmms.....","...smm....ss..",".......smmms..",".............."]
	],
	"warning":[
		["..............","....hh........","...hmmhs......","..smssmms.....",".smss..smms...","..s.......s...",".............."],
		[".....hh.......","....hmhh......","...hmmmmmhs...","..smsssmmms...",".smss...smms..","..s........s..",".............."]
	],
	"active":[
		[".....ff.......","...ffhff......","..fhmmhffs....",".fhmmssmhffs..",".shmmssmmmhs..",".ssmm..smmms..","...ss...ss...."],
		["....ff........","..ffhfff......",".fhmhffffs....",".fhmmssmhffs..",".shmmssmmmhs..",".ssmm..smmms..","....s...ss...."]
	]
}
const BANK_PALETTES:={
	"calm":{"s":Color("#223d4c"),"m":Color("#416d79"),"h":Color("#608995")},
	"warning":{"s":Color("#203947"),"m":Color("#52838d"),"h":Color("#96c2c6")},
	"active":{"s":Color("#203947"),"m":Color("#568a98"),"h":Color("#a8d1d1"),"f":Color("#e9f4e3")}
}
var _bank_reduced:=false

func set_reduced_effects(value:bool)->void:
	if value==_bank_reduced:return
	_bank_reduced=value
	queue_redraw()

static func _bank_cel(p:Dictionary,reduced:bool)->int:
	if reduced:return 0
	var water:Dictionary=p.water
	var z:Dictionary=water.zone
	var start:int=water.announced
	var finish:int=z.from_tick
	if water.phase=="active":
		start=z.from_tick
		finish=z.until_tick
	elif water.phase!="warning":
		return 0
	return int(2*(int(p.tick)-start)>=finish-start)

static func _bank_ops(r:Rect2,p:Dictionary,reduced:bool)->Array:
	var phase:String=p.water.phase
	if not BANK_CELS.has(phase):return []
	# Replaces only six complete stock crest marks on the south inner lip.
	var band:=Rect2(r.position.x+62,r.end.y-23,150,16)
	var rows:Array=BANK_CELS[phase][_bank_cel(p,reduced)]
	var colors:Dictionary=BANK_PALETTES[phase]
	var ops:Array=[[band,WATER]]
	for i:int in range(3):
		var at:=band.position+Vector2(5+54*i,2 if i==1 else 0)
		for y:int in range(rows.size()):
			var row:String=rows[y]
			var x:=0
			while x<row.length():
				var mark:=row.substr(x,1)
				var stop:=x+1
				while stop<row.length() and row.substr(stop,1)==mark:stop+=1
				if mark!=".":
					var offset:=x if i!=1 else row.length()-stop
					ops.append([Rect2(at+Vector2(offset*2,y*2),Vector2((stop-x)*2,2)),colors[mark]])
				x=stop
	return ops

func _spill_bed(r:Rect2,kind:String)->void:
	super._spill_bed(r,kind)
	for op:Array in _bank_ops(r,paint_state(),_bank_reduced):
		draw_rect(op[0],op[1])

func prepare_crossing(origin:String,seat:int)->bool:
	if is_inside_tree() or seat < -1:return false
	_seat=seat
	return setup(origin,maxi(seat,0))

func _ready()->void:
	super._ready()
	_camp_exit.text="К переправе · Esc / Back" if _seat>=0 else "К переправе · Esc"
	_camp_exit.tooltip_text="Новая попытка начнётся от входа."

func _room_caption()->String:
	return "СБРОС  /  ВОДНАЯ ПЕРЕПРАВА"

func _room_footer()->String:
	return "Esc / Back: вернуться к переправе" if _seat>=0 else "Esc: вернуться к переправе"

func _room_start()->String:
	return "Enter / A: начать переход" if _seat>=0 else "Enter: начать переход"

func step()->bool:
	var advanced:=super.step()
	if advanced and not _signalled and state.result=="crossed":
		_signalled=true
		quiesce()
		reached_crossing.emit()
	return advanced
