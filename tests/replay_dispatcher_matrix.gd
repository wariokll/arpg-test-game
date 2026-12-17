extends SceneTree
## An independent process produces the reference bytes. Old V1 is compared
## bytewise; old V2 manifests must fail before dispatch instead of being upgraded.
const D:=preload("res://training/action_registry/replay_dispatcher.gd")
const R:=preload("res://training/action_registry/registry.gd")
const EXPECTED_OLD_TREE:="d5b48e7d3efc11256cde26a1c4a710e14bfd0573"
var failures:=0
var checks:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func _sha(data:PackedByteArray)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish().hex_encode()

# The replay router is not a streaming protocol. This verifier reconstructs
# one known ordered Array from evidence chunks without normalizing frame data.
func _flatten(chunks:Array)->Dictionary:
	var rows:=[]
	for chunk:Variant in chunks:
		if not chunk is Dictionary or chunk.size()!=2 or not chunk.get("start") is int or chunk.start!=rows.size() or not chunk.get("frames") is Array or chunk.frames.is_empty():
			return {"ok":false}
		rows.append_array(chunk.frames)
	return {"ok":true,"frames":rows}

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4 or args[2] not in ["archived", "current"] or args[3].length()!=40:
		quit(2)
		return
	var f:=FileAccess.open(args[0],FileAccess.READ)
	if f==null or f.get_length()>2*1024*1024 or f.get_length()<1:
		quit(1)
		return
	var bytes:=f.get_buffer(f.get_length())
	if _sha(bytes)!=args[1]:
		printerr("FAIL: external vectors envelope digest")
		quit(1)
		return
	var bundle:Variant=bytes_to_var(bytes)
	if not bundle is Dictionary or bundle.get("base_tree")!=args[3] or not bundle.get("vectors") is Array or bundle.vectors.size()!=32:
		quit(1)
		return
	var archived:=args[2]=="archived"
	check(archived == (bundle.get("manifest")!=R.rules_sha()), "archived V2 differs and current V2 uses this exact manifest")
	if archived:
		check(bundle.base_tree==EXPECTED_OLD_TREE, "fixed independent legacy project tree")
	var seen:={}
	var ok_count:=0
	var bad_count:=0
	for row: Dictionary in bundle.vectors:
		check(not seen.has(row.id),"unique separately named workload "+row.id)
		seen[row.id]=true
		var split:=_flatten(row.chunks)
		if not split.ok:
			check(false,"broken external chunk order "+row.id)
			continue
		var frames: Array=split.frames
		check(frames.size()==row.frame_count and _sha(var_to_bytes(frames))==row.input_sha,
			"exact independent concatenation, including bytes vs map shapes "+row.id)
		var output:=D.replay(row.protocol,row.context,frames)
		if archived and row.protocol==D.V2:
			check(row.context.get("trusted_context",{}).get("ruleset_sha")==bundle.manifest,
				"case was built for the archived manifest "+row.id)
			check(not output.ok and output.error=="protocol_lock" and output.state.is_empty() and output.trace.is_empty(),
				"archived V2 is rejected before any frame and never downgraded "+row.id)
		else:
			check(_sha(var_to_bytes(output))==row.output_sha,
				"entire outcome/accepted prefix/state/events independently byte-hashed "+row.id)
			var terminal: Dictionary=output.state.get("duel",output.state)
			check(output.ok==row.ok and output.error==row.error and output.trace.size()==row.accepted and terminal.get("outcome","")==row.terminal,
				"typed outcome, error and prefix count "+row.id)
		if output.ok: ok_count+=1
		else: bad_count+=1
	# Boundary metadata alone cannot reorder or synthesize a chunk.
	check(not _flatten([{"start":7,"frames":[0]}]).ok and not _flatten([{"start":0,"frames":[0]},{"start":0,"frames":[1]}]).ok,
		"test transport rejects gap/duplicate boundary before invoking replay")
	check((ok_count==12 and bad_count==20) if archived else (ok_count==18 and bad_count==14),"substantive mix of accepted and rejected cases")
	if failures==0:
		print("REPLAY COMPAT MATRIX PASS cohort=",args[2]," cases=32 accepted=",ok_count," rejected=",bad_count," checks=",checks," envelope=",args[1])
	quit(0 if failures==0 else 1)
