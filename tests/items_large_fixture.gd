extends RefCounted

static func populate(raw: Dictionary) -> Dictionary:
	var large := raw.duplicate(true)
	large.bases.clear()
	large.affixes.clear()
	for i in 128:
		var b: Dictionary = raw.bases[0].duplicate(true)
		b.id = "base_%03d" % i
		large.bases.append(b)
		var a: Dictionary = raw.affixes[0].duplicate(true)
		a.id = "affix_%03d" % i
		a.pool = "handling" if i < 64 else "finish"
		a.excludes = []
		a.weight = 10000
		large.affixes.append(a)
	return large
