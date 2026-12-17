extends "staged_v2_route.gd"
const Stream := preload("res://training/expedition_v2_route/route_stream.gd")

func at_boss(origin:String)->Dictionary:
	var r:=Stream.new()
	var slots:=["","guard","","stone_debt"] if origin=="counter" else ["","mine","","return_thread"]
	var a:Dictionary=r.initial_launch(R.FORMAT,"stream_"+origin,"quarry-v2-golden",0,origin,slots,"explicit_fixture_no_gear")
	var inside:Dictionary=r.enter(a.route_head,a.next[0].id)
	var ticket:Dictionary=inside.scope
	var raw:PackedByteArray=make_base(ticket).tape
	var ack:Dictionary=r.begin_stream(ticket)
	for ix in range(0,raw.size(),7):
		ack=r.append_frame(ticket,ack.head,raw.slice(ix,ix+7))
		if not ack.ok:
			return ack
	var win:=r.close_stream(ticket,ack.head)
	if not win.ok:
		return win
	var b:=r.enter(r.view().route_head,"beacon")
	expect(r.close_stream(ticket,ack.head).get("error")=="wrong_frontier" and r.view()==b,"landmark rejects stale confirmed frontier")
	var proceed:=r.leave_beacon(b.route_head)
	var boss:=r.enter(proceed.route_head,"breach")
	if not boss.ok:
		return boss
	return {"ok":true,"route":r,"ticket":boss.scope}

func exercise(origin:String)->void:
	var formed:=at_boss(origin)
	expect(formed.ok,"actual ordinary room streaming to boss")
	if not formed.ok: return
	var t:Dictionary=formed.ticket
	var s:RefCounted=formed.route
	var label:="debt" if origin=="counter" else "thread"
	var path:String=get_script().resource_path.get_base_dir().path_join("fixtures/staged_route/"+label+".hex")
	var raw:=FileAccess.get_file_as_string(path).strip_edges().hex_decode()
	var seed:Dictionary=s.begin_stream(t)
	if not seed.ok: expect(false,"boss stream start "+str(seed)); return
	expect(seed.tick==0 and seed.kind=="memory_ack" and not seed.durable,"ack explicitly not durable")
	var bogus:=t.duplicate(true)
	bogus["outcome"]="victory"
	expect(s.append_frame(bogus,seed.head,raw.slice(0,7)).get("error")=="wrong_attempt","no client pseudo authority")
	expect(s.settle(t,raw).get("error")=="stream_requires_close","no bypass by sending claimed full tape")
	var prefix:=PackedByteArray()
	var ack:=seed
	var resuming:RefCounted=null
	var resume_tick:=0
	var resume_ack:Dictionary={}
	for i in range(0,raw.size(),7):
		var frame:=raw.slice(i,i+7)
		var prev:=ack
		ack=s.append_frame(t,prev.head,frame)
		if not ack.ok: expect(false,"frame "+str(i)+": "+str(ack)); return
		prefix.append_array(frame)
		if i==0:
			var retry:Dictionary=s.append_frame(t,prev.head,frame)
			expect(retry.ok and retry.duplicate and retry.head==ack.head and retry.tick==ack.tick,"lost reply exact retry keeps same frontier")
			var unrelated:=frame.duplicate()
			unrelated[4]=40 if frame[4]!=40 else 49
			expect(s.append_frame(t,prev.head,unrelated).get("error")=="frontier_conflict","same previous, different frame conflicts")
			expect(s.close_stream(t,ack.head).get("error")=="nonterminal","prefix cannot close")
			var leaked:Dictionary=ack.boss
			leaked.hp=-1
			expect(s.begin_stream(t).boss.hp!=-1,"ack snapshot cannot mutate authority")
		if resuming==null and ack.pressed==V.LAST_OPTIONAL and frame[6]==(V.HOLD if origin=="counter" else V.PRESS):
			var reformed:=at_boss(origin)
			expect(reformed.ok and reformed.ticket==t,"independent route regenerates exact ticket")
			if not reformed.ok: return
			resuming=reformed.route
			var tampered:=prefix.duplicate()
			tampered[4]=prefix[4]+(1 if prefix[4]%3<2 else -1)
			expect(resuming.simulate_restart(t,ack.head,tampered).get("error")=="ack_mismatch","rehashable legal prefix can't match held acknowledgement")
			resume_ack=resuming.simulate_restart(t,ack.head,prefix)
			expect(resume_ack==ack and resume_ack.pressed==V.LAST_OPTIONAL,"restore exact HOLD and snapshot, without duplicates")
			resume_tick=ack.tick
		elif resuming!=null:
			resume_ack=resuming.append_frame(t,resume_ack.head,frame)
			expect(resume_ack==ack,"stream continuation exact")
	expect(resuming!=null,"a held skill was exercised")
	expect(s.append_frame(t,ack.head,raw.slice(0,7)).get("error")=="post_terminal_frame","no writes beyond terminal")
	var final:Dictionary=s.close_stream(t,ack.head)
	var duplicate:Dictionary=s.close_stream(t,ack.head)
	expect(final.ok and final.receipt.outcome=="victory" and final.receipt.tick==(607 if origin=="counter" else 599),"independent full replay settles true boss victory")
	expect(duplicate.ok and duplicate.duplicate and duplicate.receipt==final.receipt,"settlement idempotent")
	if resuming!=null:
		var other:Dictionary=resuming.close_stream(t,resume_ack.head)
		expect(other.ok and other.receipt==final.receipt,"fresh simulation reaches identical receipt")
	print("V2 STREAM ",origin," restored=",resume_tick," complete=",ack.tick)

func draw_stream()->void:
	var r:=Stream.new()
	var a:=r.initial_launch(R.FORMAT,"draw_stream","quarry-v2-golden",0,"counter",["","guard","","stone_debt"],"explicit_fixture_no_gear")
	var b:=r.enter(a.route_head,a.next[0].id)
	var raw:=idle(true,3600)
	var ack:=r.begin_stream(b.scope)
	for i in range(0,raw.size(),7):
		ack=r.append_frame(b.scope,ack.head,raw.slice(i,i+7))
		if not ack.ok:
			expect(false,"draw stream frame "+str(ack))
			return
	var settled:=r.close_stream(b.scope,ack.head)
	expect(settled.get("receipt",{}).get("outcome")=="draw","draw after accepted stream")
	var retry:=r.retry_draw(r.view().route_head)
	expect(retry.ok and r.close_stream(b.scope,ack.head).get("error")=="wrong_frontier","draw retry rejects stale close")
	expect(r.append_frame(b.scope,ack.head,raw.slice(0,7)).get("error")=="wrong_attempt","draw retry rejects stale append")
	var fresh:=r.begin_stream(retry.scope)
	expect(fresh.ok and fresh.tick==0 and fresh.head!=ack.head,"fresh scope has distinct start")
	expect(r.close_stream(retry.scope,ack.head).get("error")=="wrong_frontier","old frontier cannot close new ticket")

func _initialize()->void:
	exercise("counter")
	exercise("trapper")
	draw_stream()
	print("V2 ROUTE STREAM checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 1)
