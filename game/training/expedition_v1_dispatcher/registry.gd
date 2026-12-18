extends RefCounted
## Canonical descriptors only. No Script, Callable, loaded library or executor
## is accepted or returned by this registry.
const Typed:=preload("res://core/expedition/signature_policy.gd")
const FORMAT:="quarry-study-registry/1"
const RULE_SHA:="ed63551583a121e0e3ebaeb5adcff4b494b3fe8aa06c0a057d32378f235405dd"
const ORDER:=["ward_post","false_trail"]
const CORES:={
	"ward_post":{
		"mode":"ward_post","rank":1,"origin":"counter","required_base":"echo_seal",
		"required_rule":"counterpulse","opcode":16,"historical_candidate_sha":"f1952e63566aee66430442930f11b902395e78ed6fae7c45ba96b47bfe5daa28",
	},
	"false_trail":{
		"mode":"false_trail","rank":2,"origin":"trapper","required_base":"angle_lens",
		"required_rule":"trap_fan","opcode":32,"historical_candidate_sha":"7fa18bb8dcb13fbd350a8bb40459783868fa0db3dc63c9b2308fc0a3f7057a8e",
	},
}
const ROW_KEYS:=["mode","rank","origin","required_base","required_rule","opcode","historical_candidate_sha"]
const DOMAIN:="arpg/quarry-study-dispatcher-proof/1\n"

static func bad(error:String)->Dictionary:
	return {"ok":false,"error":error}

static func digest(label:String,data:Variant)->String:
	return (DOMAIN+label+"\n"+JSON.stringify(data,"",true,true)+"\n").sha256_text()

static func atom(value:Variant,alphabet:String,min_len:int,max_len:int)->bool:
	if typeof(value)!=TYPE_STRING or value.length()<min_len or value.length()>max_len:return false
	for ch:String in value:
		if not alphabet.contains(ch):return false
	return true

static func hex64(value:Variant)->bool:
	return atom(value,"0123456789abcdef",64,64)

static func exact_keys(value:Variant,fields:Array)->bool:
	if not value is Dictionary or value.size()!=fields.size() or not value.has_all(fields):return false
	for key in value:
		if typeof(key)!=TYPE_STRING:return false
	return true

static func layout()->Array:
	var rows:Array=[]
	for mode:String in ORDER:rows.append(CORES[mode].duplicate(true))
	return rows

static func check_layout(input:Variant)->Dictionary:
	if not input is Array or input.size()!=ORDER.size():return bad("registry_shape")
	var mode_ids:={}
	var ranks:={}
	var opcodes:={}
	for row in input:
		if not exact_keys(row,ROW_KEYS) or typeof(row.mode)!=TYPE_STRING or typeof(row.rank)!=TYPE_INT or typeof(row.opcode)!=TYPE_INT:
			return bad("descriptor_shape")
		if not CORES.has(row.mode):return bad("unknown_mode")
		if ranks.has(row.rank):return bad("duplicate_rank")
		if opcodes.has(row.opcode):return bad("duplicate_opcode")
		if mode_ids.has(row.mode):return bad("duplicate_mode")
		mode_ids[row.mode]=true
		ranks[row.rank]=true
		opcodes[row.opcode]=true
	if not Typed._typed_equal(input,layout()):return bad("noncanonical_registry")
	return {"ok":true,"layout_sha":digest("ordered_layout",[FORMAT,RULE_SHA,input])}

static func choose(mode:Variant,rank:Variant)->Dictionary:
	if typeof(mode)!=TYPE_STRING or not CORES.has(mode):return bad("unknown_mode")
	if typeof(rank)!=TYPE_INT or rank!=CORES[mode].rank:return bad("rank_mismatch")
	# Meta/hash pins are provenance of older separate experiments, not a
	# claim those executors can open or run this new scoped context.
	return {"ok":true,"descriptor":CORES[mode].duplicate(true)}
