extends "./meta_threat.gd"
## Vectors taken from published 068edba before any live threat stamp.
const LEGACY := {
	"boss_challenge":"d8c740a1af54c56f4c21251fb68fb4e02a310a5ec5193a1f17a0d42e97477172",
	"heads":["2492f793a14edd36b40256273977256f0e6e9b3069fd1266dd4ba43d500bc1d0","9295a9b82f0e1dc234df5c17b6a316a849e895ceb639f5f54cdb786429ffafee"],
	"last_tip":"68d988e1cfe31a5e6a9f2e365a940210c9014326352bdd9281845a033e6c8e07",
	"launch_file":"05fd31dff259817aa2bd5207ccb6c27562e2e3d8b65809de6ec983bd77712595"}
const BASE := {
	"boss_challenge":"2338c1ba4e7d259e96015ffe16e5b40473d282a11159e4d4784bc21a2a90a2aa",
	"heads":["2492f793a14edd36b40256273977256f0e6e9b3069fd1266dd4ba43d500bc1d0","10fb12dfbaefe5301cdd27d5772a9809f77ddf795330526856881b6ba6c880fe"],
	"last_tip":"e254d015630ee6d0176d226623e1c8911dc3dbaedddaa44b195f3f640368d07b",
	"launch_file":"2068bb3531959b21734941ca5cecaa2b68a0a42f34551a6b73940ceac8973c5b"}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	raw=Catalog.copy_v1()
	starters=[]
	for old in [true,false]:
		var seq := fixture()
		if not record_route(seq,old,false):
			quit(1)
			return
		var dir: String = args[0].path_join("old" if old else "base")
		if DirAccess.make_dir_absolute(dir) != OK:
			quit(2)
			return
		var co := Co.new()
		check(co.open_session(dir,raw,"scout",[]).ok,"open vector source profile")
		for index in seq.commands.size():
			var live: Dictionary = seq.commands[index].duplicate(true)
			live.erase("boss_rules")
			var r: Dictionary = co._locked(live,false) if old and index==0 else co.dispatch(live)
			check(r.ok,"unchanged replay command")
		var state := Store.load(dir.path_join("ledger"))
		var vector := {"launch_file":FileAccess.get_sha256(dir.path_join("000001.event")),
			"last_tip":FileAccess.get_sha256(dir.path_join("%06d.tip" % seq.commands.size())),
			"boss_challenge":seq.commands.back().challenge,"heads":state.head}
		check(vector==(LEGACY if old else BASE),"exact historical event SHA, final marker, boss challenge and Meta heads")
		var reopened := Co.new().open_session(dir,raw,"scout")
		check(reopened.ok and reopened.outcome=="boss_victory" and reopened.get("threat")==0,"old journal replays as base tier")
	print("THREAT LEGACY: %d checks, %d failures" % [checks,failures])
	quit(0 if failures==0 else 1)
