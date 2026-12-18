extends Control
## Read-only presentation. The combat camera and input inverse stay in world units.
const C := preload("res://core/combat/fixture_combat.gd")
const F := preload("res://art/quarry/footprint.gd")
const Animator := preload("res://art/pixel_quarry/animator.gd")
const WardGlyph:=preload("res://art/pixel_quarry/trail_ward_cues/presentation.gd")
const HeartShutter:=preload("res://ui/duel/heart_shutter.gd")
const GalleryStrata:=preload("res://ui/duel/gallery_strata.gd")
const HeartLunge:=preload("res://ui/duel/heart_lunge.gd")
const SignatureView := preload("res://ui/duel/signature_view.gd")
const FAN_COLD := Color("#91bfc2")
const FAN_LIVE := Color("#80e5de")
const INK := Color("#19262b")
const TEXT := Color("#f0eee3")
const WARD := Color("#75ddc7")
const THREAT := Color("#ff9c8b") # HUD fill, not a second hazard palette.
const MINE := Color("#9ab9ba")
const TILE := 256
const ART_ROOT := "res://art/pixel_quarry/"
const ASSETS := {
	"cavern": preload("res://art/pixel_quarry/cavern.png"),
	"slab_0": preload("res://art/pixel_quarry/slab_0.png"),
	"slab_1": preload("res://art/pixel_quarry/slab_1.png"),
	"slab_2": preload("res://art/pixel_quarry/slab_2.png"),
	"slab_3": preload("res://art/pixel_quarry/slab_3.png"),
	"slab_4": preload("res://art/pixel_quarry/slab_4.png"),
	"slab_5": preload("res://art/pixel_quarry/slab_5.png"),
	"slab_6": preload("res://art/pixel_quarry/slab_6.png"),
	"slab_7": preload("res://art/pixel_quarry/slab_7.png"),
	"set_bench": preload("res://art/pixel_quarry/bench.png"),
	"set_furnace": preload("res://art/pixel_quarry/furnace.png"),
	"set_breach_sluice": preload("res://art/pixel_quarry/breach_sluice.png"),
	"set_gallery_inlay": preload("res://art/pixel_quarry/gallery_inlay.png"),
	"set_fissure": preload("res://art/pixel_quarry/fissure.png"),
	"set_crystals": preload("res://art/pixel_quarry/crystals.png"),
	"set_wreck": preload("res://art/pixel_quarry/wreck.png"),
	"set_rocks": preload("res://art/pixel_quarry/rocks.png"),
	"hit_0": preload("res://art/pixel_quarry/hit_0.png"),
	"hit_1": preload("res://art/pixel_quarry/hit_1.png"),
	"hit_2": preload("res://art/pixel_quarry/hit_2.png"),
	"hurt_0": preload("res://art/pixel_quarry/hurt_0.png"),
	"hurt_1": preload("res://art/pixel_quarry/hurt_1.png"),
	"hurt_2": preload("res://art/pixel_quarry/hurt_2.png"),
}
var _actors: Dictionary = {}
var _actor_mask_images:Dictionary={}
var animator := Animator.new()
var snapshot := {}
var _pulse := {}
var art_enabled := true # Regression view: do not hide hazards when no actor art is shown.

var _reduced_effects := false
var _gallery_detail := false
var _ordinary_gallery_strata:=false
var _strata_textures:Dictionary={}
var _ordinary_elite_visual := false
const ELITE_CROSSCUT:=preload("res://art/pixel_quarry/characters/elite_crosscut_brace.png")

func set_ordinary_elite_visual(on:bool)->void:
	if _ordinary_elite_visual!=on:
		_ordinary_elite_visual=on
		queue_redraw()

func set_gallery_detail(on:bool)->void:
	if _gallery_detail!=on:
		_gallery_detail=on
		queue_redraw()

func set_ordinary_gallery_strata(on:bool)->void:
	if _ordinary_gallery_strata==on:return
	_ordinary_gallery_strata=on
	queue_redraw()

func set_reduced_effects(reduced: bool) -> void:
	if _reduced_effects == reduced:
		return
	_reduced_effects = reduced
	queue_redraw()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)
	_actors["elite_crosscut_brace"]=ELITE_CROSSCUT
	for base: String in ["guardian","trapper","sentinel","elite","heart_phase1","heart_phase2"]:
		var keys: Array = [base]
		for pose: String in Animator.POSES:
			keys.append(base+"_"+pose)
		for key: String in keys:
			var file := ART_ROOT+"characters/"+key+".png"
			if ResourceLoader.exists(file):
				_actors[key] = load(file)

func pixel_texture(key: String) -> Texture2D:
	return ASSETS.get(key,_actors.get(key,_strata_textures.get(key)))

func observe_snapshot(next: Dictionary, events: Array, accepted_frame: Dictionary = {}) -> void:
	if next.get("tick",0)<snapshot.get("tick",0) or next.get("active_signature")!=snapshot.get("active_signature"):
		_pulse={}
	var observed := SignatureView.pulse(next,events,accepted_frame)
	if not observed.is_empty() and _pulse.get("tick")!=observed.tick:
		_pulse=observed
	animator.observe(snapshot,next,events)
	snapshot = next
	set_process(not next.is_empty() and next.get("outcome") != "running" and animator.settled < Animator.TERMINAL_SECONDS)
	queue_redraw()

func _process(delta: float) -> void:
	advance_terminal_art(delta)

## Fade the last particles and settle the corpse without advancing the actual battle.
func advance_terminal_art(delta: float) -> void:
	if snapshot.is_empty() or snapshot.get("outcome") == "running":
		return
	animator.tick_terminal(delta)
	if animator.settled >= Animator.TERMINAL_SECONDS:
		set_process(false)
	queue_redraw()

func scale_pixels() -> float:
	return minf(size.x / 3150.0, size.y / 1500.0)

static func _iso(p: Vector2) -> Vector2:
	return Vector2(p.x - p.y, (p.x + p.y) * 0.5)

func project_at(p: Vector2, player: Vector2) -> Vector2:
	return size * Vector2(0.5, 0.53) + (_iso(p) - _iso(player) * 0.84) * scale_pixels()

func pointer_world_at(p: Vector2, player: Vector2) -> Vector2:
	var isop := (p - size * Vector2(0.5, 0.53)) / maxf(scale_pixels(), 0.001) + _iso(player) * 0.84
	return Vector2(isop.y + isop.x * 0.5, isop.y - isop.x * 0.5)

func screen_point(p: Vector2) -> Vector2:
	return project_at(p, Vector2(snapshot.x, snapshot.y))

func threat_view() -> Dictionary:
	if snapshot.is_empty():
		return {}
	var z := C.hazard(snapshot)
	if z.is_empty():
		return {}
	var p := Vector2(z.x, z.y)
	var outline := PackedVector2Array()
	if z.shape == "disk":
		# Preserve the existing training outline, refine the ellipse for the elite.
		outline = _disk(p, z.radius, 128 if snapshot.has("encounter") else 48)
	elif z.shape == "strip":
		var tx := Vector2(z.half_x, 0)
		var ty := Vector2(0, z.half_y)
		for corner in [p-tx-ty, p+tx-ty, p+tx+ty, p-tx+ty, p-tx-ty]:
			outline.append(screen_point(corner))
	else:
		return {}
	return {"zone": z, "center": screen_point(p), "outline": outline,
		"mode": snapshot.phase, "ticks_remaining": maxi(0, z.from_tick - snapshot.tick)}

func _disk(at: Vector2, radius: float, sides: int = 48) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(sides + 1):
		var rad := TAU * float(i % sides) / sides
		pts.append(screen_point(at + Vector2(cos(rad), sin(rad)) * radius))
	return pts

func _sprite(key: String, point: Vector2, pivot: Vector2, magnification: float, col := Color.WHITE) -> Dictionary:
	return {"type":"sprite", "key":key, "rect":Rect2(point-pivot*magnification,pixel_texture(key).get_size()*magnification),
		"pivot":point, "color":col}

func _fill(pts: PackedVector2Array, col: Color) -> Dictionary:
	return {"type":"fill", "points":pts, "color":col}

func _field_ops() -> Array:
	var edge := C.LIMIT
	var field := PackedVector2Array([screen_point(Vector2(-edge,-edge)), screen_point(Vector2(edge,-edge)),
		screen_point(Vector2(edge,edge)), screen_point(Vector2(-edge,edge)), screen_point(Vector2(-edge,-edge))])
	var ops: Array = [_fill(field, Color("#26373d"))]
	if art_enabled:
		var mag := TILE*scale_pixels()/32.0
		var clip := Rect2(Vector2.ZERO, size)
		# Cull in world axes before constructing sprite rectangles. The margin includes
		# the farthest lower slab edge; the canvas clips the remaining partial tiles.
		var low := Vector2(INF,INF)
		var high := Vector2(-INF,-INF)
		var player := Vector2(snapshot.x,snapshot.y)
		for p: Vector2 in [Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]:
			var world := pointer_world_at(p,player)
			low = low.min(world)
			high = high.max(world)
		for gx in range(maxi(-edge/TILE,floori(low.x/TILE)-1), mini(edge/TILE,ceili(high.x/TILE)+1)):
			for gy in range(maxi(-edge/TILE,floori(low.y/TILE)-1), mini(edge/TILE,ceili(high.y/TILE)+1)):
				var hash := gx*103+gy*291+gx*gy*323+gx*gx*17
				var rim_ore := (gx==3 and gy==-3) or (gx==-4 and gy==2)
				var variant := 6 + posmod(hash,2) if rim_ore else posmod(hash,6)
				# Lit rock is warmer near the worked central vein; keep the edges cool and dim.
				var fade := clampf(Vector2(gx,gy).length()/6.4,0.0,1.0)
				var light := 1.01 - 0.36*fade + posmod(hash,4)*0.012
				var cool := Color(light*(1.0-0.12*fade),light,light*(1.0+0.04*fade))
				var tile := _sprite("slab_%d" % variant,screen_point(Vector2(gx*TILE+TILE/2,gy*TILE+TILE/2)),
					Vector2(32,16),mag,cool)
				if clip.intersects(tile.rect):
					ops.append(tile)
		# Dark strata from the abandoned channels; these lines are not obstacles.
		for bend: Array in [[Vector2(-2048,-480),Vector2(-1165,-510),Vector2(-640,-460),Vector2(285,-480),Vector2(1040,-425),Vector2(2048,-440)],
			[Vector2(-520,-2048),Vector2(-518,-1190),Vector2(-488,-762),Vector2(-481,-560),Vector2(-505,340),Vector2(-460,1130),Vector2(-466,2048)]]:
			var seam := PackedVector2Array()
			for p: Vector2 in bend:
				seam.append(screen_point(p))
			ops.append(F.line_cmd(seam,Color("#1c2c34"),4.5))
			ops.append(F.line_cmd(seam,Color("#405755"),1.3))
	ops.append(F.line_cmd(field,Color("#101d24"),6.0))
	ops.append(F.line_cmd(field,Color("#78918e"),2.3))
	return ops

func _gallery_strata_ops()->Array:
	if not art_enabled or not _gallery_detail or not _ordinary_gallery_strata:return []
	var frame:=GalleryStrata.cel(snapshot,_reduced_effects)
	var key:=GalleryStrata.PREFIX+str(frame)
	if not _strata_textures.has(key):_strata_textures[key]=GalleryStrata.make(frame)
	var piece:=_sprite(key,screen_point(GalleryStrata.ANCHOR),GalleryStrata.PIVOT,GalleryStrata.SCALE)
	return [piece] if Rect2(Vector2.ZERO,size).intersects(piece.rect) else []

func _set_ops() -> Array:
	if not art_enabled:
		return []
	# Set dressing only, attached to world points; actors and every telegraph are always drawn above.
	var dressing:="set_gallery_inlay" if _gallery_detail else "set_furnace"
	if not _gallery_detail and get_meta("campaign_breach_dressing",false) and snapshot.get("encounter")=="quarry_boss":
		dressing="set_breach_sluice"
	var objects: Array = [
		["set_fissure",Vector2(-570,390),Vector2(46,23),2.0,Color.WHITE],
		["set_fissure",Vector2(890,710),Vector2(50,24),1.0,Color(0.64,0.73,0.75)],
		[dressing,Vector2(660,-440),Vector2(35,45),2.0,Color.WHITE],
		["set_crystals",Vector2(-840,550),Vector2(21,40),2.0,Color(0.77,0.90,0.87)],
		["set_rocks",Vector2(-1040,500),Vector2(24,30),1.0,Color(0.64,0.76,0.78)],
		["set_wreck",Vector2(1040,-690),Vector2(26,31),1.0,Color(0.71,0.77,0.79)],
		["set_rocks",Vector2(-460,-780),Vector2(24,30),1.0,Color(0.66,0.76,0.79)],
		["set_crystals",Vector2(660,1060),Vector2(21,40),1.0,Color(0.67,0.79,0.81)],
		["set_rocks",Vector2(1060,1130),Vector2(24,30),1.0,Color(0.60,0.73,0.76)],
	]
	objects.sort_custom(func(a: Array,b: Array) -> bool: return a[1].x+a[1].y<b[1].x+b[1].y)
	# A single fractured, ungridded bench hides repetitive seams where the fight starts.
	var ops: Array = [_sprite("set_bench",screen_point(Vector2(68,14)),Vector2(106,52),scale_pixels()*6.2)]
	for item: Array in objects:
		var p := screen_point(item[1])
		var piece := _sprite(item[0],p,item[2],item[3],item[4])
		if Rect2(Vector2.ZERO,size).intersects(piece.rect):
			ops.append(piece)
	return ops

func _impact_ops() -> Array:
	var ops: Array = []
	if not art_enabled:
		return ops
	for effect: Dictionary in animator.impacts:
		var age: int = snapshot.tick-effect.tick+floori(animator.settled*C.HZ)
		if age < 0 or age >= Animator.IMPACT_TICKS:
			continue
		if _reduced_effects:
			ops.append_array(_quiet_impact(effect))
			continue
		var phase := mini(2,floori(age/3.0))
		ops.append(_sprite("%s_%d"%[effect.key,phase],screen_point(effect.at)+Vector2(0,-27),Vector2(22,22),2.0))
	return ops

func _quiet_impact(effect: Dictionary) -> Array:
	# Two static, compact silhouettes with a dark backing; no gradient,
	# fill flash, growth or repeated blink. Queued only for confirmed damage.
	# Two corner brackets = enemy hit. A crossed notch = player hurt.
	# Separate both indicators laterally even when the sprites overlap.
	var p := (screen_point(effect.at)+Vector2(-60 if effect.key=="hurt" else 64,-36)).round()
	p = p.clamp(Vector2(11,11),Vector2(maxf(size.x-11,11),maxf(size.y-11,11)))
	var marks: Array[PackedVector2Array] = []
	if effect.key == "hurt":
		marks.append(PackedVector2Array([p+Vector2(-6,-6),p+Vector2(6,6)]))
		marks.append(PackedVector2Array([p+Vector2(-6,6),p+Vector2(6,-6)]))
	else:
		marks.append(PackedVector2Array([p+Vector2(-7,-1),p+Vector2(-7,-7),p+Vector2(-1,-7)]))
		marks.append(PackedVector2Array([p+Vector2(1,7),p+Vector2(7,7),p+Vector2(7,1)]))
	var ops: Array = []
	for mark in marks:
		ops.append(F.line_cmd(mark,INK,4.0))
		ops.append(F.line_cmd(mark,Color("#bfbdaf"),1.7))
	for op: Dictionary in ops:
		op["quiet_impact"]=effect.key
	return ops

func signature_mine_view() -> Dictionary:
	var visual := SignatureView.mine(snapshot)
	if not visual.is_empty():
		var p := Vector2(visual.zone.x,visual.zone.y)
		var panels := []
		for hull: PackedVector2Array in visual.hulls:
			var projected := PackedVector2Array()
			for q in hull:
				projected.append(screen_point(p+q))
			panels.append(projected)
		visual.panels=panels
	return visual

func _fan_ops(visual: Dictionary) -> Array:
	var ops: Array = []
	var tint := FAN_LIVE if visual.eligible else FAN_COLD
	for p: PackedVector2Array in visual.panels:
		if visual.eligible:
			var fill := _fill(p,Color(tint,0.22))
			fill["signature_visual"]="fan_lobe"
			ops.append(fill)
		var rim := p.duplicate()
		rim.append(p[0])
		var edges := [F.line_cmd(rim,INK,4.0),F.line_cmd(rim,tint,2.1 if visual.eligible else 1.5)]
		for edge: Dictionary in edges:
			edge["signature_visual"]="fan_rim"
			ops.append(edge)
	var at := Vector2(visual.zone.x,visual.zone.y)
	var heading := Vector2(visual.zone.heading_x,visual.zone.heading_y).normalized()
	var device := screen_point(at-heading*30)
	# Square charge ticks behind the mouth, never a centered blast marker.
	for i in 6:
		var pip := device + Vector2((i-2.5)*5,0)
		var bar := PackedVector2Array([pip+Vector2(-1,0),pip+Vector2(1,0)])
		ops.append(F.line_cmd(bar,INK,5.0))
		ops.append(F.line_cmd(bar,tint if visual.progress>=float(i+1)/6.0 else Color("#51737a"),2.6))
	return ops

func signature_pulse_ops() -> Array:
	if _pulse.is_empty():
		return []
	var age: int = snapshot.tick-_pulse.tick+floori(animator.settled*C.HZ)
	if age<0 or age>=SignatureView.PULSE_TICKS:
		return []
	var axis: Vector2 = _pulse.aim.normalized()
	var normal := Vector2(-axis.y,axis.x)
	var at: Vector2 = _pulse.at
	# A foot-side UI glyph, not a world-space hit marker. Offset uniformly
	# so it remains readable over the nearest-native character silhouettes.
	var cue_offset := Vector2(0,18)
	var tip := screen_point(at+axis*110)+cue_offset
	var base := at+axis*82
	var stem := PackedVector2Array([screen_point(at+axis*62)+cue_offset,tip])
	var head := PackedVector2Array([screen_point(base+normal*17)+cue_offset,tip,screen_point(base-normal*17)+cue_offset])
	var bright := Color(Color("#b5fff1") if _pulse.hit else FAN_COLD,1.0-float(age)/SignatureView.PULSE_TICKS)
	var ops := [F.line_cmd(stem,INK,5),F.line_cmd(head,INK,5),F.line_cmd(stem,bright,2.7),F.line_cmd(head,bright,2.7)]
	for op: Dictionary in ops:
		op["signature_visual"]="pulse_direction"
	return ops

func _mine_ops() -> Array:
	if snapshot.mine_placed < 0:
		return []
	if snapshot.get("active_signature") == "trap_fan":
		var visual := signature_mine_view()
		return _fan_ops(visual) if not visual.is_empty() else []
	var at := Vector2(snapshot.mine_x, snapshot.mine_y)
	var p := screen_point(at)
	var device := PackedVector2Array([p+Vector2(0,-6),p+Vector2(10,0),p+Vector2(0,6),p+Vector2(-10,0),p+Vector2(0,-6)])
	var armed: bool = snapshot.tick >= snapshot.mine_placed + C.MINE_ARM
	# Warm outlines are reserved for the enemy; stationary ground hardware has a cold double diamond.
	var ops: Array = [F.line_cmd(_disk(at,C.MINE_RADIUS),Color(MINE,0.60),1.5),
		_fill(device, Color("#233841")),
		F.line_cmd(device,MINE,1.6)]
	if armed:
		ops.append(_fill(PackedVector2Array([p+Vector2(0,-3),p+Vector2(4,0),p+Vector2(0,3),p+Vector2(-4,0)]),MINE))
	else:
		ops.append(F.line_cmd(PackedVector2Array([p-Vector2(4,0),p+Vector2(4,0)]),MINE,1.6))
	return ops

## Pure presentation of an already accepted Phase-I disk warning, including
## a resumed one. Ticks, tells, poses outside the shutter and Reduced stay base.
func _campaign_shutter_pose()->String:
	if not get_meta("campaign_heart_anticipation",false) or _reduced_effects or snapshot.outcome!="running":
		return ""
	var zone:=C.hazard(snapshot)
	var age:int=snapshot.tick-snapshot.warn_tick
	if zone.get("shape")!="disk" or zone.get("from_tick",-1)-snapshot.warn_tick!=18 or zone.get("until_tick",-1)-zone.get("from_tick",-1)!=3 or age<6 or age>=18:
		return ""
	var late:=age>=12
	var key:="heart_phase1_shutter_b" if late else "heart_phase1_shutter_a"
	if not _actors.has(key):
		var cel:=HeartShutter.make(late)
		if cel==null:return ""
		_actors[key]=cel
	return key

## Folding armor on the second half of an already accepted Phase-II lunge.
## Same opacity, pivot and painter slot: no new threat or occlusion behavior.
func _campaign_lunge_pose()->String:
	if not get_meta("campaign_heart_lunge",false) or _reduced_effects or snapshot.outcome!="running" or snapshot.phase!="active":
		return ""
	var zone:=C.hazard(snapshot)
	if zone.get("behavior")!="lunge" or zone.until_tick-zone.from_tick!=4 or snapshot.tick-zone.from_tick not in [2,3]:
		return ""
	if not _actors.has(HeartLunge.KEY):
		var cel:=HeartLunge.make()
		if cel==null:return ""
		_actors[HeartLunge.KEY]=cel
	return HeartLunge.KEY

func _actor_ops(p: Vector2, enemy: bool) -> Array:
	var ops: Array = []
	if not enemy and (snapshot.tick < snapshot.riposte_until or snapshot.tick < snapshot.guard_until):
		var ring := PackedVector2Array()
		for i in range(25):
			var direction := Vector2.RIGHT.rotated(i*TAU/24.0)
			ring.append(p+direction*Vector2(16,8))
		ops.append(F.line_cmd(ring,WARD,2.0))
	var encounter: String = snapshot.get("encounter","fixture")
	var key := "guardian" if snapshot.archetype=="counter" else "trapper"
	if enemy:
		match encounter:
			"quarry_boss": key = "heart_phase2" if snapshot.get("boss_phase",0)==1 else "heart_phase1"
			"quarry_elite": key = "elite"
			_: key = "sentinel"
	var alive: bool = snapshot.enemy_hp > 0 if enemy else snapshot.hp > 0
	var pose := animator.frame(snapshot,enemy)
	var posed_key := key+"_"+pose
	if art_enabled and enemy and alive and key=="heart_phase1" and pose=="windup":
		var shutter:=_campaign_shutter_pose()
		if not shutter.is_empty():posed_key=shutter
	if art_enabled and enemy and alive and key=="heart_phase2" and pose=="attack":
		var lunge:=_campaign_lunge_pose()
		if not lunge.is_empty():posed_key=lunge
	if _ordinary_elite_visual and not _reduced_effects and enemy and alive and key=="elite" and pose=="windup" \
			and snapshot.get("outcome")=="running":
		var danger:=C.hazard(snapshot)
		if danger.get("shape")=="strip" and not danger.get("behavior")=="lunge" \
				and int(danger.get("from_tick",0))-int(snapshot.tick) in range(1,9):
			posed_key="elite_crosscut_brace"
	if _actors.has(posed_key):
		key = posed_key
	elif pose=="dash" and _actors.has(key+"_walk_b"):
		key += "_walk_b"
	var col := Color.WHITE if alive or key.ends_with("_death_a") or key.ends_with("_death_b") else Color(0.64,0.69,0.71,0.62)
	if art_enabled and _actors.has(key):
		var dim: Vector2 = _actors[key].get_size()
		# Actors never inherit camera zoom; their nearest-native pixels stay 2 screen units.
		ops.append(_sprite(key,p,Vector2(dim.x/2,dim.y-4),2.0,col))
	else:
		var mark := PackedVector2Array([p+Vector2(0,-10),p+Vector2(8,0),p+Vector2(0,8),p+Vector2(-8,0)])
		ops.append(_fill(mark,TEXT if enemy else WARD))
	# A small foot reference is distinct from the actual hit area.
	ops.append(F.line_cmd(PackedVector2Array([p-Vector2(3,0),p+Vector2(3,0)]),Color(TEXT,0.75*col.a),1.6))
	return ops

func _lunge_marker(zone: Dictionary) -> Array:
	if zone.get("behavior") != "lunge":
		return []
	var center := Vector2(zone.x,zone.y)
	var heading := Vector2(zone.heading_x,zone.heading_y)
	var perpendicular := Vector2(-heading.y, heading.x)
	var half_length: float = zone.half_x if zone.heading_x != 0 else zone.half_y
	var half_width: float = zone.half_y if zone.heading_x != 0 else zone.half_x
	var tip := center + heading * half_length * 0.62
	var tail := center - heading * half_length * 0.62
	var base := tip - heading * half_length * 0.24
	var arrow := PackedVector2Array([screen_point(base + perpendicular * half_width * 0.28),
		screen_point(tip), screen_point(base - perpendicular * half_width * 0.28)])
	var stem := PackedVector2Array([screen_point(tail),screen_point(tip)])
	return [F.line_cmd(stem,INK,5.0),F.line_cmd(arrow,INK,5.0),
		F.line_cmd(stem,F.BONE,2.3),F.line_cmd(arrow,F.BONE,2.3)]

func _travel_ops(player: Vector2, for_protection:=false) -> Array:
	var ops: Array = []
	if not art_enabled or (_reduced_effects and not for_protection) or animator.last_travel.is_empty():
		return ops
	for i in animator.last_travel.size():
		var behind := screen_point(animator.last_travel[i])
		var leading := player if i+1==animator.last_travel.size() else screen_point(animator.last_travel[i+1])
		if behind.distance_squared_to(leading)>3.0:
			var tint := Color("#65b6b98a").darkened(float(animator.last_travel.size()-i)*0.12)
			ops.append(F.line_cmd(PackedVector2Array([behind.lerp(leading,0.4)+Vector2(0,4),leading+Vector2(0,4)]),tint,2.0))
	return ops

## Optional screen-space presentation layer. Production arenas add nothing;
## passed operations are the actual enemy signals about to be drawn.
func _below_enemy_signals(signal_ops:Array,lunge_ops:Array)->Array:
	var trail:Dictionary=snapshot.get("trail_study",{}).get("marker",{})
	if not trail.is_empty() and snapshot.outcome=="running":
		var accepted:={"ok":true,"state":{"boss":snapshot,"marker":trail},"events":[],"effects":[]}
		var marker_ops:=WardGlyph.commands("false_trail",accepted,{},screen_point(Vector2(trail.at)),_reduced_effects,0.0,signal_ops+lunge_ops)
		var tucked:=_trail_tucked_sole_ops(marker_ops,signal_ops,lunge_ops)
		if not tucked.is_empty():return tucked
		for op:Dictionary in marker_ops:op["type"]="live_trail_study_glyph"
		return marker_ops
	var ward:Dictionary=snapshot.get("ward_study",{}).get("ward",{})
	if ward.is_empty() or snapshot.outcome!="running":return []
	var view:={"ok":true,"state":{"boss":snapshot,"ward":ward},"events":[],"effects":[]}
	var ops:=WardGlyph.commands("ward_post",view,{},screen_point(Vector2(ward.center)),_reduced_effects,0.0,signal_ops+lunge_ops)
	for op:Dictionary in ops:op["type"]="live_ward_study_glyph"
	return ops

## Keep two footprints distinct under an actual opaque stride.
## These pixels belong only to the same committed ground-projected marker.
func _trail_tucked_sole_ops(marks:Array,signals:Array,arrows:Array)->Array:
	if not art_enabled or snapshot.phase!="approach" or not signals.is_empty() or not arrows.is_empty() or marks.size()!=1 or marks[0].get("src")!=WardGlyph.source(1,0):
		return []
	var base:Vector2=marks[0].rect.position
	var sample_size:=WardGlyph.SCALE
	var foe:=screen_point(Vector2(snapshot.enemy_x,snapshot.enemy_y))
	var covered:=0
	for actor:Dictionary in _actor_ops(foe,true):
		if actor.get("type")!="sprite":continue
		if actor.has("src") or actor.has("flip_h") or actor.has("flip_v") or actor.has("transpose") or actor.get("color",Color.WHITE).a!=1.0:
			return []
		var k:String=actor.key
		if not _actor_mask_images.has(k):
			var tex:=pixel_texture(k)
			if tex==null:return []
			_actor_mask_images[k]=tex.get_image()
		var img:Image=_actor_mask_images[k]
		if img==null or img.is_empty():return []
		var rect:Rect2=actor.rect
		if rect.size.x<=0 or rect.size.y<=0:return []
		for sample:Vector2 in [Vector2(20,8),Vector2(21,8),Vector2(22,7),Vector2(23,7),Vector2(24,7),Vector2(25,8)]:
			var p:=base+(sample+Vector2(0.5,0.5))*sample_size
			if not rect.has_point(p):continue
			var uv:=Vector2i(((p-rect.position)/rect.size*Vector2(img.get_size())).floor())
			if Rect2i(Vector2i.ZERO,img.get_size()).has_point(uv) and img.get_pixelv(uv).a>0.5:covered+=1
		break
	if covered<5:return []
	var ops:Array=[]
	var shapes:Array=[[Vector2(2,13),["..####.",".##++##","#++++#.","#C+CC#.",".####.."]],[Vector2(3,18),["..###..",".##++#.","#C+CC##",".#####."]]]
	var colors:Dictionary={"#":Color("#18202b"),"+":Color("#716591"),"C":Color("#e5e2f2")}
	for i in shapes.size():
		var origin:Vector2=shapes[i][0]
		var rows:Array=shapes[i][1]
		for iy in rows.size():
			var line:String=rows[iy]
			var lo:=0
			while lo<line.length():
				var key:String=line[lo]
				var hi:=lo+1
				while hi<line.length() and line[hi]==key:hi+=1
				if colors.has(key):
					var p:=base+(origin+Vector2(lo,iy))*sample_size
					var q:=p+Vector2(hi-lo,1)*sample_size
					var op:=_fill(PackedVector2Array([p,Vector2(q.x,p.y),q,Vector2(p.x,q.y)]),colors[key])
					op["live_trail_tucked_sole"]=i
					ops.append(op)
				lo=hi
	return ops

func _notch_sprite_mask(ops:Array)->Dictionary:
	for op:Dictionary in ops:
		if op.get("type")!="sprite":continue
		if op.has("src") or op.has("flip_h") or op.has("flip_v") or op.has("transpose") or op.get("color",Color.WHITE).a!=1.0:
			return {}
		var rect:Rect2=op.rect
		if rect.size.x<=0 or rect.size.y<=0:return {}
		var key:String=op.key
		if not _actor_mask_images.has(key):
			var tex:=pixel_texture(key)
			if tex==null:return {}
			_actor_mask_images[key]=tex.get_image()
		var img:Image=_actor_mask_images[key]
		if img==null or img.is_empty():return {}
		return {"rect":rect,"image":img}
	return {}

func _notch_alpha(mask:Dictionary,p:Vector2)->float:
	var rect:Rect2=mask.rect
	if not rect.has_point(p):return 0.0
	var img:Image=mask.image
	var uv:=Vector2i(((p-rect.position)/rect.size*Vector2(img.get_size())).floor())
	return img.get_pixelv(uv).a if Rect2i(Vector2i.ZERO,img.get_size()).has_point(uv) else 0.0

func _stroke_over_tab(tab:Rect2,travel:Array)->bool:
	var vertices:=[tab.position,Vector2(tab.end.x,tab.position.y),tab.end,Vector2(tab.position.x,tab.end.y)]
	for stroke:Dictionary in travel:
		var pts:PackedVector2Array=stroke.points
		var r_sq:float=stroke.width*stroke.width*0.25
		for i in range(pts.size()-1):
			var a:=pts[i]
			var b:=pts[i+1]
			if a.distance_squared_to(a.clamp(tab.position,tab.end))<=r_sq or b.distance_squared_to(b.clamp(tab.position,tab.end))<=r_sq:
				return true
			for n in vertices.size():
				var corner:Vector2=vertices[n]
				if corner.distance_squared_to(Geometry2D.get_closest_point_to_segment(corner,a,b))<=r_sq \
						or Geometry2D.segment_intersects_segment(corner,vertices[(n+1)%vertices.size()],a,b)!=null:
					return true
	return false

## An existing hidden foot reference can get one quiet recovery tab. It is
## an open stamp on bare floor, not another target, ray, dodge or hit signal.
func _occluded_player_notch(p:Vector2,e:Vector2,hero:Array,foe:Array,rim:Array,arrows:Array,ground:Array,travel:Array)->Array:
	if not get_meta("campaign_player_notch",false) or not art_enabled or snapshot.outcome!="running" or snapshot.phase!="active" or p.y>e.y:
		return []
	var player_mask:=_notch_sprite_mask(hero)
	var enemy_mask:=_notch_sprite_mask(foe)
	if player_mask.is_empty() or enemy_mask.is_empty():return []
	var hidden:=0
	for x in range(-3,4):
		if _notch_alpha(enemy_mask,p+Vector2(x,0))>0.5:hidden+=1
	if hidden<5:return []

	var away:float=-1.0 if e.x>=p.x else 1.0
	var root:=p.round()
	var bounds:=Rect2(root+Vector2(-20 if away<0 else 9,8),Vector2(12,8))
	if not Rect2(Vector2.ZERO,size).encloses(bounds):return []
	# A conservative exclusion of all old stroke widths and filled danger.
	for cmd:Dictionary in rim+arrows+hero+foe+ground:
		if cmd.get("type")=="line":
			var pts:PackedVector2Array=cmd.points
			for i in range(pts.size()-1):
				var a:=pts[i]
				var b:=pts[i+1]
				var margin:float=cmd.width*0.65+1.5
				if bounds.intersects(Rect2(a.min(b),(b-a).abs()).grow(margin)):return []
	for cmd:Dictionary in rim+ground:
		if cmd.has("rect") and bounds.intersects(cmd.rect):return []
		if cmd.get("type")!="fill":continue
		var poly:PackedVector2Array=cmd.points
		for i in poly.size():
			var a:=poly[i]
			var b:=poly[(i+1)%poly.size()]
			if bounds.intersects(Rect2(a.min(b),(b-a).abs()).grow(0.75)):return []
		for point:Vector2 in [bounds.position,bounds.position+Vector2(bounds.size.x,0),bounds.end,bounds.position+Vector2(0,bounds.size.y)]:
			if Geometry2D.is_point_in_polygon(point,cmd.points):return []

	var pattern:=["##....","#c....","#ccCC#",".#####"]
	var colors:Dictionary={"#":Color("#172125"),"c":Color("#5da99e"),"C":Color("#e1f4ef")}
	var ops:Array=[]
	for y in pattern.size():
		var row:String=pattern[y]
		for x in row.length():
			var key:String=row[x]
			if not colors.has(key):continue
			var u:=x if away<0 else 5-x
			var a:=bounds.position+Vector2(u,y)*2.0
			for j in 2:
				for i in 2:
					var sample:=a+Vector2(i+0.5,j+0.5)
					if _notch_alpha(player_mask,sample)>0.0 or _notch_alpha(enemy_mask,sample)>0.0:return []
			# Test the whole painted tile, not only its logical pixel centers.
			if _stroke_over_tab(Rect2(a,Vector2(2,2)),travel):return []
			var b:=a+Vector2(2,2)
			var op:=_fill(PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),colors[key])
			op["campaign_player_notch"]=true
			ops.append(op)
	return ops


func _draw_extra_op(op:Dictionary)->void:
	if op.type in ["live_ward_study_glyph","live_trail_study_glyph"]:WardGlyph.paint(self,[op])

func art_commands() -> Array:
	var ops: Array = []
	if art_enabled:
		ops.append({"type":"sprite","key":"cavern","rect":Rect2(Vector2.ZERO,size),"color":Color.WHITE})
	else:
		ops.append(_fill(PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]),INK))
	if snapshot.is_empty() or size.x <= 0 or size.y <= 0:
		return ops
	ops.append_array(_field_ops())
	ops.append_array(_gallery_strata_ops())
	ops.append_array(_set_ops())
	var fan_rim := []
	var mine_ops:=_mine_ops()
	for op: Dictionary in mine_ops:
		if op.get("signature_visual") == "fan_rim":
			fan_rim.append(op)
		else:
			ops.append(op)
	var player := screen_point(Vector2(snapshot.x,snapshot.y))
	var travel_ops:=_travel_ops(player)
	ops.append_array(travel_ops)
	var danger := threat_view()
	var signal_ops: Array = []
	if not danger.is_empty():
		var points: PackedVector2Array = danger.outline.duplicate()
		points.remove_at(points.size()-1) # F adds closure; the exact projection supplies the corners.
		signal_ops = F.commands(points,F.Phase.WINDUP if danger.mode=="warning" else F.Phase.ACTIVE)
	var lunge_ops := _lunge_marker(danger.zone) if not danger.is_empty() else []
	var ground_skill:=_below_enemy_signals(signal_ops,lunge_ops)
	ops.append_array(ground_skill)
	if not signal_ops.is_empty():
		ops.append(signal_ops[0])
		if danger.mode=="active":
			ops.append_array(signal_ops.slice(3)) # Hatching stays on the ground.
	var enemy := screen_point(Vector2(snapshot.enemy_x,snapshot.enemy_y))
	var hero:=_actor_ops(player,false)
	var foe:=_actor_ops(enemy,true)
	if player.y <= enemy.y:
		ops.append_array(hero)
		ops.append_array(foe)
	else:
		ops.append_array(foe)
		ops.append_array(hero)
	var travel_mask:=_travel_ops(player,true) if _reduced_effects and get_meta("campaign_player_notch",false) and snapshot.phase=="active" else travel_ops
	ops.append_array(_occluded_player_notch(player,enemy,hero,foe,signal_ops,lunge_ops,mine_ops+ground_skill,travel_mask))
	ops.append_array(_impact_ops())
	# Keep silhouettes from masking the lobe boundary. Enemy warnings still
	# receive the final rim layer and therefore the higher visual priority.
	ops.append_array(fan_rim)
	ops.append_array(signature_pulse_ops())
	var above := mini(3,signal_ops.size()) if danger.get("mode")=="active" else signal_ops.size()
	for i in range(1,above):
		ops.append(signal_ops[i])
	ops.append_array(lunge_ops)
	return ops

func _draw() -> void:
	for op: Dictionary in art_commands():
		match op.type:
			"sprite": draw_texture_rect(pixel_texture(op.key),op.rect,false,op.color)
			"fill": draw_colored_polygon(op.points,op.color)
			"line": draw_polyline(op.points,op.color,op.width,not art_enabled)
			_: _draw_extra_op(op)
