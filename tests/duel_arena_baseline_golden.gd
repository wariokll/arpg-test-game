extends SceneTree
## Hash actual ordered draw commands for replayed native circle, strip and lunge.
const C:=preload("res://core/combat/fixture_combat.gd")
const Arena:=preload("res://ui/duel/duel_arena.gd")
# Captured from the unmodified 574bd54 DuelArena on Godot 4.8.
const BASELINE:Dictionary={
	"normal:disk:active": "9fdb726a1471a14d9d534aa62cb82e178e5c5ff9c99edb30ff0c77d867aa1eed",
	"normal:disk:warning": "29d4f8e57eff95df32e68e13aef84dab3209799c31fb26581261c8d5697935cf",
	"normal:lunge:active": "b7b33f0db4a724c9d12d0f50abf8f597156c3ede4784e7469b83c96294d0994e",
	"normal:lunge:warning": "10658938df6559dc7c582158da9e6d41c8dd92c47732250df7c343a8291cf058",
	"normal:strip:active": "214b658010f21842d4443561dbaa8a851fa808ddd9493eb673734ef596d64cca",
	"normal:strip:warning": "917493a5ce9dc6c22e46dcd75867c520ff95d3fa09763823dfaf3dc877c93c8b",
	"reduced:disk:active": "9fdb726a1471a14d9d534aa62cb82e178e5c5ff9c99edb30ff0c77d867aa1eed",
	"reduced:disk:warning": "e8c35844f3c556c548139799e8d710abbc553bc68d04e948c145897c395ed74a",
	"reduced:lunge:active": "4ef6d177c57405b608b4269e7797e603d0bd8361ba59d336d3855012cc2247e6",
	"reduced:lunge:warning": "10658938df6559dc7c582158da9e6d41c8dd92c47732250df7c343a8291cf058",
	"reduced:strip:active": "214b658010f21842d4443561dbaa8a851fa808ddd9493eb673734ef596d64cca",
	"reduced:strip:warning": "0fa326f4e848492c7b467e41454635387451f8fc2059ad24b12bf5643a229691"
}
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var arena:=Arena.new()
	root.add_child(arena)
	arena.size=Vector2(728,370)
	var got:Dictionary={}
	for reduced in [false,true]:
		arena.set_reduced_effects(reduced)
		for tier in [0,1]:
			var snap:=C.initial_state("trapper","quarry_boss",tier)
			arena.observe_snapshot(snap,[])
			while snap.outcome=="running" and snap.tick<450:
				var z:=C.hazard(snap)
				var move:=Vector2i.ZERO
				var action:=0
				var aim:=Vector2i(signi(snap.enemy_x-snap.x),signi(snap.enemy_y-snap.y))
				if aim==Vector2i.ZERO: aim=Vector2i.RIGHT
				var span:=maxi(absi(snap.enemy_x-snap.x),absi(snap.enemy_y-snap.y))
				var t:int=snap.tick+1
				if snap.phase=="approach" and snap.mine_placed<0 and span>340 and t>=snap.mine_ready: action=C.PLACE
				if snap.phase in ["recover","relocate"]: move=Vector2i(-signi(snap.x),-signi(snap.y))
				elif not z.is_empty() and C.contains(z,snap.x,snap.y):
					move=Vector2i.LEFT if z.shape=="strip" and z.half_x<z.half_y else Vector2i.DOWN
				var f:={"tick":t,"actor_id":C.PLAYER,"move_x":move.x,"move_y":move.y,"aim_x":aim.x,"aim_y":aim.y,"action_bits":action}
				var progressed:=C.step(snap,f)
				if not progressed.ok:
					printerr(progressed.error)
					quit(1)
					return
				snap=progressed.state
				arena.observe_snapshot(snap,progressed.events,f)
				if snap.phase not in ["warning","active"]: continue
				z=C.hazard(snap)
				var kind:String="lunge" if z.get("behavior")=="lunge" else z.shape
				var label:="%s:%s:%s"%["reduced" if reduced else "normal",kind,snap.phase]
				if got.has(label): continue
				var ctx:=HashingContext.new()
				ctx.start(HashingContext.HASH_SHA256)
				ctx.update(var_to_bytes(arena.art_commands()))
				got[label]=ctx.finish().hex_encode()
	if OS.get_cmdline_user_args().has("--print-golden"):
		print(JSON.stringify(got,"\t",true))
	elif got.size()!=12 or got!=BASELINE:
		printerr("ARENA GOLDEN: mismatch ",JSON.stringify(got,"",true))
		quit(1)
		return
	print("ARENA GOLDEN: ",got.size()," ordered native command hashes")
	quit(0 if got.size()==12 else 1)
