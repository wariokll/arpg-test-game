extends RefCounted
## Exact admission shared by the disposable viewport and its opt-in recorder.
const Study:=preload("study.gd")
const Camp:=preload("camp_return.gd")
const R:=Study.R
const C:=Study.C
const A:=Study.A
const FORMAT:="quarry-private-retension-room/1"
const COHORT_RULES:="270f0285e2bec2051d0d346a22268aae2e2a88a42fc2a2fe1dd8892cae000d0f"
const COHORT_INITIAL:="612f98377c967dd679d932be86789478c287818f63180e386934546bfc34fb5e"
const COHORT:={
	"source_profile":"knowledge_lab_trapper","source_run":"study_trapper_206102",
	"source_genesis":"0dab6c81c91ecfbf0228d31b88ae4adbec3cac10279869b7a9baa1c355479406",
	"source_tip":"b202cd97d1b15c16f1e33803c9c1ab4786788c7720c0aa04338333b6a7407023",
	"source_challenge":"bc614b496e624230218cb2f6711a00e82a0cbc8558e58abfe31d974167df6b69",
	"proof_sha":"adec68db37f1034ca19c831faa730e3b5458eb53fcc766ea9773e7a04ea38733",
	"tape_sha":"150c56aa6935a6234cd791abdc06dffc78072ff77b32f68687c7dd8d1ee52019",
}

static func issue(co:Study.Co,review:Variant)->Dictionary:
	var now:=Camp.inspect(co)
	if not now.get("ok",false) or now.role!="trapper" or not R.Typed._typed_equal(now,review):
		return R.bad("retension_open_camp")
	var initial:=C.initial_state("trapper","quarry_boss",0,[])
	if Study.rules_sha()!=COHORT_RULES or A.digest(initial)!=COHORT_INITIAL:
		return R.bad("retension_open_arena")
	var source:={"format":FORMAT,"profile":now.profile,"camp_run":now.run,
		"camp_tip":now.tip,"camp_heads":now.heads.duplicate(),"role":now.role,"rules_sha":COHORT_RULES,
		"initial_sha":COHORT_INITIAL,"cohort":COHORT.duplicate(),"ephemeral":true,"settlement":false}
	return {"ok":true,"source":source,"initial":initial}
