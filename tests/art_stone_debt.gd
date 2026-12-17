extends SceneTree
const Art := preload("res://art/pixel_quarry/debt_cues/presentation.gd")
const D := preload("res://training/boss_debt/debt_replay.gd")
const B := preload("res://training/expedition_v2_stage/boundary.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const F := preload("res://art/quarry/footprint.gd")
const NAMES := ["earned","banked","spent","expired"]
var checks := 0
var failures := 0

class Trace:
	var result := {}
	var lock: V.Lock
	func _init():
		var marker: Dictionary = B.new_profile("debt_art",B.CREATE_MODE).marker
		var entitled := {"profile_id":"debt_art","origin":"counter","manifest_sha":D.manifest(),
			"graph_sha":"c".repeat(64),"eligible_ids":V.REGISTRY_WHITELIST.counter}
		var launch := B.freeze_launch(marker,entitled,{"run_id":"quarry_art","slots":["","guard","","stone_debt"]})
		var attempt := {"run_id":"quarry_art","node":"heart","attempt":1,"route_head_sha":"a".repeat(64),
			"encounter":"quarry_boss","threat":0}
		var ticket := B.issue(marker,launch.launch,launch.launch_sha,D.manifest(),attempt)
		var opened := D.start(marker,launch.launch,launch.launch_sha,attempt,ticket.ticket)
		lock=opened.lock
		result=opened
	func send(slot: int = 0) -> Dictionary:
		var s: Dictionary = result.state
		var edge := V.PRESS if slot else V.NONE
		if s.pressed:
			edge=V.HOLD if slot==s.pressed else V.RELEASE
			slot=s.pressed
		var frame := {"version":2,"tick":s.boss.tick+1,"actor_id":1,"move_x":0,"move_y":0,
			"aim_x":1,"aim_y":0,"action_slot":slot,"edge":edge}
		result=D.advance(s,lock,V.encode(frame,lock,frame.tick,s.pressed))
		return result

func check(ok: bool, info: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",info)

func _initialize() -> void:
	var glyphs := {}
	var worst_iou := 0.0
	for name: String in Art.TEXTURES:
		var shape := {}
		var im: Image = Art.TEXTURES[name].get_image()
		var gold := 0
		var binary := true
		for y in 24:
			for x in 24:
				var p := im.get_pixel(x,y)
				binary=binary and p.a in [0.0,1.0]
				if p.a>0.0:
					shape[Vector2i(x,y)]=true
					if p.r>0.82 and p.b < p.r*0.82 and p.r>p.g:
						gold+=1
		check(binary and im.get_size()==Vector2i(24,24) and not shape.is_empty(),"binary-alpha native badge "+name)
		check((gold>0)==(name=="banked"),"only banked sprite contains gold: "+name)
		if name in NAMES:
			for other: Dictionary in glyphs.values():
				var common := 0.0
				for pt in shape:
					if other.has(pt):
						common+=1.0
				worst_iou=maxf(worst_iou,common/(shape.size()+other.size()-common))
			glyphs[name]=shape
	check(worst_iou<0.76,"four different grayscale silhouettes, worst IoU %.3f"%worst_iou)
	var trace := Trace.new()
	var no_parry := trace.send(6)
	check(no_parry.ok and no_parry.effects.has("debt_unavailable") and Art.stage(no_parry)=="",
		"rejected slot press cannot show gold, parry or a consumed marker")
	trace.send()
	var earned := {}
	for i in range(200):
		var s: Dictionary = trace.result.state.boss
		var zone := C.hazard(s)
		var act := 4 if s.phase=="warning" and s.tick+1==zone.from_tick else 0
		var step := trace.send(act)
		if Art.stage(step)=="earned":
			earned=step.duplicate(true)
			break
	check(not earned.is_empty(),"genuine guard event creates the earned window")
	if earned.is_empty():
		quit(1)
		return
	trace.send()
	var banked := trace.send(6).duplicate(true)
	check(banked.ok and banked.effects.has("debt_banked") and Art.stage(banked)=="banked",
		"real accepted spend of charge makes banked gold")
	var bank_kept: Dictionary = banked.state.duplicate(true)
	check(Art.stage(D.preview(bank_kept))=="","read-only plan is never an authority for any mark")
	trace.send()
	var declined := trace.send(6)
	check(declined.effects.has("debt_unavailable") and Art.stage(declined)=="banked",
		"failed active/recovery spend preserves the actual bank and does not fake a payout")
	trace.send()
	for i in range(140):
		if D.preview(trace.result.state).available:
			break
		trace.send()
	var spent := trace.send(6).duplicate(true)
	check(spent.ok and spent.effects.has("debt_spent") and Art.stage(spent)=="spent","committed payout removes gold")
	check(Art.stage(spent,1.0)=="","accepted payout art stops when its token ends")
	trace.result = banked.duplicate(true)
	while trace.result.state.boss.tick<trace.result.state.bank_until-1:
		var s: Dictionary = trace.result.state.boss
		var zone := C.hazard(s)
		trace.send(4 if s.phase=="warning" and s.tick+1==zone.from_tick and C.contains(zone,s.x,s.y) else 0)
	var before: Dictionary = trace.result.duplicate(true)
	var expired := trace.send().duplicate(true)
	check(D.preview(before.state).expired and Art.stage(before)=="banked","no premature colour or expiry from next-tick forecast")
	check(expired.ok and expired.effects.has("debt_expired") and Art.stage(expired)=="expired",
		"only accepted expiry removes the held seal")
	var four := [earned,banked,spent,expired]
	var attached := Vector2(152.25,99.7)
	for i in four.size():
		var accepted: Dictionary = four[i]
		check(Art.stage(accepted)==NAMES[i],"correct stage from actual taped state")
		var copy := accepted.duplicate(true)
		var ordinary := Art.commands(accepted,attached,false,0.22)
		var reduced := Art.commands(accepted,attached,true,0.22)
		check(not reduced.is_empty() and reduced.size()==1 and ordinary[0]==reduced[0],"core silhouette preserved across FX")
		check(reduced[0].pivot==attached and reduced[0].rect.position+Art.PIVOT*Art.SCALE==attached,"identical shield attachment")
		check(accepted==copy,"art cannot mutate accepted state or replay")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="):
			_export(four,arg.trim_prefix("--proof-dir="))
	if failures==0:
		print("STONE DEBT ART PASS checks=%d max_silhouette_iou=%.3f"%[checks,worst_iou])
	quit(0 if failures==0 else 1)

func _xy(v: Vector2) -> Array:
	return [v.x,v.y]

func _channels(c: Color) -> Array:
	return [c.r,c.g,c.b,c.a]

func _rows(ops: Array) -> Array:
	var rows: Array = []
	for op: Dictionary in ops:
		var color := _channels(op.color)
		if op.type=="sprite":
			var omit: Array = []
			for q: Vector2 in op.get("omit",PackedVector2Array()):
				omit.append(_xy(q))
			rows.append({"type":"sprite","key":op.key,"rect":_xy(op.rect.position)+_xy(op.rect.size),"color":color,"omit":omit})
		else:
			var points: Array = []
			for p: Vector2 in op.points:
				points.append(_xy(p))
			rows.append({"type":op.type,"points":points,"color":color,"width":op.get("width",1.0)})
	return rows

func _threat(art: PackedVector2Array, base: Vector2, phase: int) -> Array:
	var poly := PackedVector2Array()
	for p in art:
		poly.append(base+p)
	return F.commands(poly,phase)

func _export(states: Array, folder: String) -> void:
	var cards: Array = []
	var samples: Array = []
	var marker := Vector2(150,110)
	for reduced in [false,true]:
		for i in range(4):
			var stage_name: String = NAMES[i]
			var outline := F.disk(43) if i%2==0 else F.lane(106,44,0.15)
			var offsets := [Vector2(-31,14),Vector2(-73,-39),Vector2(-46,45),Vector2(-59,12)]
			var base := marker+(offsets[i] as Vector2)
			var zone := _threat(outline,base,F.Phase.WINDUP if i<2 else F.Phase.ACTIVE)
			var badge := Art.commands(states[i],marker,reduced,0.2,zone)
			cards.append({"stage":stage_name,"reduced":reduced,"ops":_rows(badge+zone)})
			for phase in [F.Phase.WINDUP,F.Phase.ACTIVE]:
				for shape in ["disk","strip"]:
					var roomy := F.disk(52) if shape=="disk" else F.lane(142,79,0.0)
					var z := _threat(roomy,marker+Vector2(-41,-37) if shape=="strip" else marker,phase)
					samples.append({"name":"%s/%s/%d/%s"%[stage_name,shape,phase,reduced],"kind":"fill",
						"ops":_rows(Art.commands(states[i],marker,reduced,0.24,z)), "zone":_rows(z),
						"raw":_rows(Art.commands(states[i],marker,reduced,0.24))})
					var line: PackedVector2Array = z[1].points
					var edge := (line[4] if shape=="disk" else line[0].lerp(line[1],0.52))+Vector2(-0.25,9.65)
					samples.append({"name":"edge/%s/%s/%d/%s"%[stage_name,shape,phase,reduced],"kind":"edge",
						"ops":_rows(Art.commands(states[i],edge,reduced,0.24,z)),"zone":_rows(z),
						"raw":_rows(Art.commands(states[i],edge,reduced,0.24))})
	var out := FileAccess.open(folder.path_join("stone-debt-cues.json"),FileAccess.WRITE)
	check(out!=null,"write honest exact preview commands")
	if out:
		out.store_string(JSON.stringify({"cards":cards,"samples":samples}))
