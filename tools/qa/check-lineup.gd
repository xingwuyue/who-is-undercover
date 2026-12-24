extends SceneTree
# Run via check-lineup.mjs with its isolated test server.
func _initialize():
    var port=OS.get_environment("WD_TEST_LINEUP")
    if int(port)<1024 or int(port)>65535 or port in ["3917","3918"] or str(int(port))!=port or port!=OS.get_environment("WD_PORT"):
        quit(3)
        return
    OS.set_environment("WD_VOICE_PORT","1")
    OS.set_environment("WD_SERIES","")
    OS.set_environment("WD_PRESET","mixed")
    call_deferred("exercise")

func exercise():
    var game=load("res://scripts/main.gd").new()
    root.add_child(game)
    await process_frame
    var ui=game.hud
    while ui.checking: await process_frame
    game.mixer.enabled=false
    var ok=game.connected and ui.mode==3 and ui.by_role and ui.mode_ready() and not ui.arm
    ok=ok and ui.info.text.contains("DeepSeek") and ui.info.text.contains("出词")
    for providers in [[],["openai"],["deepseek"],["openai","deepseek"]]:
        ui.providers=providers
        var selected=game._select_live("mixed")
        ok=ok and selected==(providers.size()==2) and ui.mode==3 and ui.by_role
        ok=ok and ui.start_text.disabled==(not selected)
        selected=game._select_live()
        ok=ok and selected==providers.has("deepseek") and not ui.arm
        if selected: ok=ok and ui.mode==(3 if providers.size()==2 else 1)
    print("LIVE required judge, mixed preset and no auto-record ",ok)
    if not ok:
        game._shutdown(1)
        return
    var used=[]
    for choice in [1,2]:
        game._action("setting")
        for mode in [1,2,3]:
            game._action("mode")
            ok=ok and ui.mode==mode and game._match_options().judge=="ai"
        ui.assignment_buttons[1].pressed.emit()
        ui.question_buttons[choice].pressed.emit()
        game._action("close")
        var conf=game._match_options()
        ok=ok and conf.mode=="mixed" and conf.judge=="ai" and conf.roleMap=={"civil":"deepseek","spy":"openai","blank":"openai"}
        if not ok or ui.arm:
            ok=false
            break
        await game._start()
        game.paused=true
        for n in 75:
            if game.server_done or not ui.is_playing: break
            await create_timer(.05).timeout
        var total=2 if choice==1 else 6
        var questions=game.work.filter(func(x):return x.type=="challenge")
        var answers=game.work.filter(func(x):return x.type=="reply")
        ok=ok and game.server_done and ui.is_playing and game.by_role_live and game.tags.count("隐藏")==6
        ok=ok and questions.size()==total and answers.size()==total
        ok=ok and game.work.all(func(x):return x.type not in ["challenge","ask","reply"] or x.round==1)
        if not ok: break
        for entry in game.work:
            if entry.type!="end":
                ok=ok and not entry.has("models") and not entry.has("efforts")
                ok=ok and (not ui.cast_panel or not ui.cast_panel.visible)
            if entry.type=="end":
                for role in ["平民","卧底"]:
                    var word=entry.words[entry.roles.find(role)]
                    ok=ok and not used.has(word)
                    used.append(word)
                ok=ok and entry.efforts.count("high")==4 and entry.efforts.count("medium")==2
                ok=ok and entry.models.count("gpt-6.3-astra")==2 and entry.models.count("deepseek-flash")==4
                for i in 6:
                    ok=ok and (entry.models[i]=="deepseek-flash")==(entry.roles[i]=="平民")
            game._present(entry)
            if entry.type=="round":
                ok=ok and game.guide.has_questions==(entry.round==1)
            if entry.type=="challenge":
                ok=ok and game.guide.heading.contains("%d/%d"%[entry.index,entry.total])
            elif entry.type in ["say","ask","reply","guess"]:
                ok=ok and not ui.actor.text.contains("astra") and not ui.actor.text.contains("deepseek") and not ui.actor.text.contains("隐藏")
        ok=ok and game.ending and game.tags.count("gpt-6.3-astra")==2
        ok=ok and ui.cast_panel.visible and ui.cast_names[0].text.contains("推理高")
        ok=ok and ui.cast_names[1].text.contains("推理中") and ui.cast_names[2].text.contains("推理中")
        print("CAST ",game.questions_live," challenges ",questions.size()," groups, correct routing & reveal ",ok)
        game._leave()
    ok=ok and used.size()==4 and not game.recorder.is_recording()
    if not ok: push_error("分配实战模拟失败")
    game._shutdown(0 if ok else 1)

