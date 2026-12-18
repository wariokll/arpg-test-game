extends "./camp_spillway_ordinary.gd"
const ROW:="heart_gear"
const ECHO:="71db1ab05f9499f71f9769cddd24436cce3070fe8739d019d212dfd22a23f524"
const NEUTRAL:="86ccbf0b04c4599b035650b3391f69f674154c088895cfc290ccb9ad43ba0c16"
const Launch:=preload("res://ui/expedition_host/launcher.gd")
const Store:=preload("res://core/meta/checkpoint_store.gd")

func focused()->String:
	var owner:=root.gui_get_focus_owner()
	return str(owner.get_meta("hub_id","")) if is_instance_valid(owner) else ""

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or OS.get_name()!="Linux" or args[0] not in ["echo","echo-cold","neutral","death","legacy","gate-lift","empty-lift","gate-death","landing-launch","landing-cold"]:quit(2);return
	var mode:=args[0]
	var fence:=args[1].simplify_path()
	var data:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	if not fence.is_absolute_path() or fence!=OS.get_environment("ARPG_ECHO_TEST_ROOT") \
			or not fence.get_file().begins_with("arpg-echo-result.") or not beneath(user,fence) \
			or not data.begins_with(fence+"/") or not user.begins_with(data+"/"):quit(2);return
	var legacy:=mode=="legacy"
	var journal:=user.path_join(Launch.CAMPAIGN_HOME).path_join(Launch.CAMPAIGN_ID) if legacy else user.path_join("expedition_v2")
	var before:=scan(user,[768])
	if not require(before.ok and FileAccess.file_exists(journal.path_join("genesis")),"fresh isolated copy already contains the journal"):return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	var host:=MAIN.instantiate()
	root.add_child(host)
	await settle()
	var options:Array=[]
	for b in host._rows:
		if b is Button and b.text==("Продолжить экспедицию" if legacy else "Обычный профиль"):options.append(b)
	if not require(options.size()==1 and not is_instance_valid(host.desk) and scan(user,[768])==before,"real chooser only reads"):return
	options[0].grab_focus()
	key(KEY_ENTER)
	await settle()
	var desk:Control=host.desk
	if not require(is_instance_valid(desk) and host.server_ward_study==legacy and host.session._root==journal,"real launcher opens intended profile"):return
	if mode in ["landing-launch","landing-cold"]:
		await check_landing(mode,fence,user,journal,host,desk,before)
		return
	var s:Dictionary=host.session.view()
	var lift:=mode in ["gate-lift","empty-lift"]
	var dead:=mode in ["death","gate-death"]
	var lanes:={"gate-lift":"С Ворот в хранилище: Путевой посох.","gate-death":"Потеряно незакреплённых трофеев: 1.\nИзнос: Жетон путника · 90b745 — Дальность 2 → 1.","echo":"В хранилище: с Ворот — Жетон путника; из Разлома — Печать эха.","echo-cold":"В хранилище: с Ворот — Жетон путника; из Разлома — Печать эха."}
	if not require(s.get("phase")=="finished" and s.get("node")==("lift" if lift else "breach") and s.get("outcome")==("evacuated" if lift else "dead" if dead else "boss_victory") \
		and s.get("ticket")=={} and scan(user,[768])==before and focused()=="camp","cold result unchanged and camp remains default"):return
	var stake:=desk.find_child("GateSettlementReceipt",true,false) as Label
	if mode in lanes:
		if not require(stake!=null and stake.text==lanes[mode] and desk._scroll.get_global_rect().encloses(stake.get_global_rect()),"exact confirmed settlement at 800x600"):return
		var foreign:=s.duplicate(true)
		foreign.receipts[-1].run_id="foreign"
		var stale:=s.duplicate(true)
		stale.receipts[-1].profile_rev-=1
		var wrong:=s.duplicate(true)
		wrong.receipts[-1].outcome.secured_now.append("fake")
		desk.set_meta("ordinary_echo_result",false)
		var legacy_guard:bool=desk._gate_settlement_text(s).is_empty()
		desk.set_meta("ordinary_echo_result",true)
		if not require(legacy_guard and desk._gate_settlement_text(foreign).is_empty() and desk._gate_settlement_text(stale).is_empty() and desk._gate_settlement_text(wrong).is_empty(),"mixed revisions and non-ordinary scope refused"):return
	elif mode in ["legacy","empty-lift"]:
		if not require(stake==null,"no new settlement cue in empty Lift or archived campaign"):return
	if mode in ["echo","echo-cold","neutral"]:
		var id:=NEUTRAL if mode=="neutral" else ECHO
		if not require(s.seed==59 and s.owned.has(id) and s.receipts.size()==2 and s.receipts[0].outcome.pending==id \
				and s.receipts[1].outcome.secured_now.count(id)==1,"exact genuinely secured comparison item"):return
	if mode in ["echo","echo-cold"]:
		var tile:Button=desk._buttons.get(ROW)
		var words:=desk.find_child("OrdinaryEchoTradeoff",true,false) as Label
		if not require(desk._ordinary_echo_id(s)==ECHO and tile!=null and words!=null and words.text.contains("с экипированной") \
				and words.text.contains("после парирования") and words.text.contains("не задевает цели сбоку") \
				and words.text.contains("Обычный удар не меняется"),"qualified benefit and downside shown"):return
		if mode=="echo":
			var invalid:=s.duplicate(true)
			invalid.receipts[1].outcome.secured_now.append(ECHO)
			var wrong:=s.duplicate(true)
			wrong.owned[ECHO].drop_id="w1_landmark_a"
			if not require(desk._ordinary_echo_id(invalid).is_empty() and desk._ordinary_echo_id(wrong).is_empty(),"malformed receipt or source rejected"):return
			var draft:Dictionary=desk._prepared_gear.duplicate(true)
			var insured:String=desk._insured
			var origin:String=desk._selected
			tile.grab_focus()
			await settle()
			if not require(focused()==ROW and desk._scroll.get_global_rect().encloses(tile.get_global_rect()),"named row visible at modest resolution"):return
			key(KEY_ENTER)
			await settle()
			if not require(desk._stage=="gear" and focused()=="gear_back" and desk._buttons.gear_back.text=="Назад к итогу","Enter opens gear without starting a run"):return
			key(KEY_ESCAPE)
			await settle()
			if not require(desk._stage=="finished" and focused()==ROW,"Escape returns to the exact result row"):return
			pad(JOY_BUTTON_A,true,6)
			pad(JOY_BUTTON_A,false,0)
			if not require(desk._stage=="finished","foreign release cannot activate"):return
			pad(JOY_BUTTON_A,false,6)
			await settle()
			if not require(desk._stage=="gear" and focused()=="gear_back","matching controller activation opens gear"):return
			pair(JOY_BUTTON_B,6)
			await settle()
			if not require(desk._stage=="finished" and focused()==ROW and not desk._planning \
					and desk._prepared_gear==draft and desk._insured==insured and desk._selected==origin,"Back restores exact row, no automatic kit change"):return
	else:
		if not require(not desk._buttons.has(ROW) and desk.find_child("OrdinaryEchoTradeoff",true,false)==null,"no ordinary Echo cue for this result"):return
		if legacy and not require(not desk._campaign_heart_trophy(s,"finished").is_empty(),"legacy trophy remains visible"):return
	if not require(host.session.view()==s and scan(user,[768])==before and not is_instance_valid(host.active_duel),"complete journal and session unchanged"):return
	print("ORDINARY ECHO RESULT ",mode," checks=",checks," failures=0")
	quit(0)


func activate_key(desk:Control,id:String)->bool:
	var b:Button=desk._buttons.get(id)
	if not require(is_instance_valid(b) and not b.disabled,"usable GUI row "+id):return false
	desk._scroll.ensure_control_visible(b)
	b.grab_focus()
	await settle()
	if not require(focused()==id,"input focus on "+id):return false
	key(KEY_ENTER)
	await settle()
	return true

func check_landing(mode:String,fence:String,user:String,journal:String,host:Node,desk:Control,before:Dictionary)->void:
	var proof_file:=fence.path_join("ordinary-landing-handoff.bin")
	var start:Dictionary=host.session.view()
	var previous:=Store.load(journal.path_join("ledger"))
	if not require(previous.ok and scan(user,[768])==before,"admission is read-only"):return
	if mode=="landing-launch":
		if not require(not FileAccess.file_exists(proof_file) and start.get("phase")=="finished" \
				and desk._ordinary_echo_id(start)==ECHO and desk._prepared_gear.is_empty() \
				and start.owned.has(ECHO),"genuine Echo reward, no automatic draft"):return
		if not await activate_key(desk,ROW):return
		if not await activate_key(desk,"slot_relic_1"):return
		if not require(desk._prepared_gear.is_empty() and scan(user,[768])==before,"browsing changes neither equipment nor files"):return
		if not await activate_key(desk,"equip_"+ECHO):return
		if not require(desk._prepared_gear=={"relic_1":ECHO} and scan(user,[768])==before \
				and host.session.view()==start,"exact manual draft is not yet a persistent launch"):return
		if not await activate_key(desk,"gear_back"):return
		if not await activate_key(desk,"camp"):return
		if not require(desk._buttons.has("launch"),"ordinary light option remains separate"):return
		if not await activate_key(desk,"launch_geared"):return
	var s:Dictionary=host.session.view()
	var pair:=Store.load(journal.path_join("ledger"))
	if not require(desk._stage=="choose" and s.get("node")=="landing" and s.get("ticket")=={} \
			and pair.ok and s.get("run_id")==pair.run.payload.id and not is_instance_valid(host.active_duel), \
			"actual committed launch at Landing, no battle mounted"):return
	var item:Dictionary=s.loadout.equipped.get("relic_1",{})
	if not require(s.loadout.equipped.size()==1 and item.get("instance_id")==ECHO \
			and item==s.owned.get(ECHO) and pair.run.payload.loadout==s.loadout \
			and desk._prepared_gear.is_empty(),"exact loaded UID comes from authority, not UI draft"):return
	var m:Dictionary=s.receipts[0] if s.receipts.size()==1 else {}
	if not require(m.get("kind")=="launch" and m.get("run_id")==s.run_id and m.get("profile_id")=="local_player" \
			and m.get("profile_rev")==pair.profile.revision and m.get("run_rev")==pair.run.revision \
			and pair.run.payload.journal.get(m.get("op_id",""),{}).get("receipt")==m,"typed receipt matches both committed Meta revisions"):return
	if not require(host.session._route_seq==13 and FileAccess.file_exists(journal.path_join("000013.tip")) \
			and not FileAccess.file_exists(journal.path_join("000014.event")),"only one new route entry"):return
	var e:Variant=bytes_to_var(FileAccess.get_file_as_bytes(journal.path_join("000013.event")))
	if not require(e is Dictionary and e.data.seq==13 and e.data.command.kind=="launch" \
			and e.data.command.run_id==s.run_id and e.data.command.selection=={"relic_1":ECHO} \
			and e.data.command.archetype=="counter","canonical saved selection is exact"):return
	var title:=desk.find_child("LandingCommittedKit",true,false) as Label
	var row:=desk.find_child("LandingEquipped_relic_1",true,false) as Label
	if not require(title!=null and row!=null and row.text=="Реликвия I · Печать эха · "+ECHO.left(8) \
			and row.tooltip_text==ECHO and desk._scroll.get_global_rect().encloses(row.get_global_rect()), \
			"visible named committed UID at 800x600"):return
	var stale:=s.duplicate(true)
	stale.receipts[0].run_id="wrong"
	var wrong:=s.duplicate(true)
	wrong.loadout.equipped.relic_1.instance_id="e".repeat(64)
	var other:=ECHO.left(8)+"0".repeat(56)
	if not require(desk._committed_landing_kit(stale).is_empty() and desk._committed_landing_kit(wrong).is_empty() \
			and desk._landing_item_uid(ECHO,{(ECHO):true,(other):true})==ECHO,"stale launch, wrong UID fail; collided labels use full ID"):return
	var payload:={"head":pair.head,"launch":e.digest,"receipt":m,"row":row.text,"files":scan(user,[768])}
	if mode=="landing-launch":
		var old:Dictionary=before.entries["expedition_v2/"]
		var new:Dictionary=payload.files.entries["expedition_v2/"]
		if not require(pair.profile.revision==previous.profile.revision+1 and pair.run.revision==previous.run.revision+1 \
				and old["ledger/"].size()+3==new["ledger/"].size() and new.size()==old.size()+2 \
				and start.owned==s.owned and s.pending.is_empty(),"one launch transaction, no second trophy or unrelated write"):return
		var proof:=FileAccess.open(proof_file,FileAccess.WRITE)
		if not require(proof!=null,"write harness-only cross-process witness"):return
		proof.store_buffer(var_to_bytes(payload))
		proof.close()
	else:
		var b:=FileAccess.get_file_as_bytes(proof_file)
		var proof:Variant=bytes_to_var(b)
		if not require(proof is Dictionary and var_to_bytes(proof)==b and proof==payload \
				and payload.files==before and pair.head==previous.head,"second OS process restores exact rows, Meta heads and profile bytes"):return
	print("ORDINARY ECHO RESULT ",mode," checks=",checks," failures=0")
	quit(0)
