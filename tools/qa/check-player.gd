extends SceneTree
class Fixed extends "res://scripts/main.gd":
    func _match_options():
        var conf=super._match_options()
        conf.seed=0 if OS.get_environment("WD_TEST_CIVIL")=="1" else 4
        return conf

func _initialize():
    var port=OS.get_environment("WD_TEST_PLAYER")
    if port!=OS.get_environment("WD_PORT") or int(port)<1024 or port in ["3917","3918"]:
        quit(3)
        return
    call_deferred("run")

func run():
    var game=Fixed.new()
    root.add_child(game)
    var ui=game.hud
    var p=game.player
    var shots=OS.get_environment("WD_SHOTS")=="1"
    var civil=OS.get_environment("WD_TEST_CIVIL")=="1"
    var seen_deal=false
    var voice=OS.get_environment("WD_VOICE_PORT")=="3918"
    while ui.checking: await process_frame
    if shots:
        game.recorder.output_directory=ProjectSettings.globalize_path("res://../qa/player-recordings")
        ui.arm=true
        await game._snap("cat_lobby")
    ui.join_button.pressed.emit()
    assert(ui.human and game._match_options().roleMap.civil=="split")
    ui.wide_only=true
    game.mixer.enabled=false
    await game._start()
    assert(ui.human_live)
    var tasks=[]
    var checked=false
    var retried=false
    var spoken=false
    var limit=Time.get_ticks_msec()+49000
    while ui.is_playing and not game.ending and Time.get_ticks_msec()<limit:
        await process_frame
        if game.ev.get("type","")=="deal" and not seen_deal:
            seen_deal=true
            assert(game.guide.heading==("橙汁" if civil else "你是白板"))
            if shots:
                await create_timer(.8).timeout
                await game._snap("cat_deal")
        game.time_left=0
        game.clocked=100
        if game.retry_button.visible and not retried:
            assert(game.retry_info.task=="vote" and game.retry_info.seat==6)
            assert(game.roster.visible and game.roster.counts==[4.0,1.0,1.0])
            assert(not game.logbook.any(func(e): return e.type=="vote"))
            if shots: await game._snap("cat_retry")
            game.retry_button.pressed.emit()
            retried=true
        if game.ev.get("type","")=="say" and game.ev.get("seat",0)==1 and voice and not spoken:
            assert(game.mixer.dialog.playing)
            spoken=true
            print("VOICE ",game.mixer.dialog.stream.get_length())
            game.mixer.enabled=false
        if p.pending.is_empty() or p.sending: continue
        var q=p.pending
        assert(p.visible and p.identity.text==("我的词牌" if civil else "白板") and p.card.text==("橙汁" if civil else "无词牌") and game.work.is_empty())
        if q.task=="say" and not checked:
            p.entry.text="橙汁" if civil else "白板"
            p.submit()
            while p.sending: await process_frame
            assert(p.entry.editable and p.notice.text.contains("原词"))
            checked=true
            if voice: game.mixer.enabled=true
        if q.has("candidates"): p.choices[0].pressed.emit()
        if q.task=="vote" and game.revote: assert(q.candidates==[2.0])
        if q.task!="vote": p.entry.text={"say":"我喜欢在傍晚慢慢享用。","guess":"橙汁","ask":"你会和朋友分享吗？"}.get(q.task,"我觉得偶尔可以。")
        tasks.append(q.task)
        if shots and q.task=="ask":
            await game._snap("cat_wait")
            assert(game.recorder.is_recording())
            await create_timer(1.5).timeout
        p.send.pressed.emit()
    print("TASKS ",tasks)
    var ok=game.ending and seen_deal and checked and (spoken or not voice) and tasks.count("reply")==5 and tasks.count("vote")==2 and tasks.has("ask") and tasks.has("defend") and tasks.has("guess")!=civil and game.ev.winner=="白板" and game.tags[0]=="human"
    ok=ok and retried and not game.roster.visible
    game._leave()
    while game.recorder.is_busy(): await process_frame
    ok=ok and p.pending.is_empty() and not p.visible and game.player_key==""
    game._shutdown(0 if ok else 1)
