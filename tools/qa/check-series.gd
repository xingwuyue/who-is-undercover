extends SceneTree
# Run only through check-lineup.mjs, which hosts synthetic providers on a private test port.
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
    while game.hud.checking: await process_frame
    game.set_process(false)
    game.mixer.enabled=false
    game._action("setting")
    game._action("loop")
    game._action("close")
    var ok=game.hud.series and not game.hud.loop and str(game.hud.questions)=="all"
    if not ok or game.hud.arm or not game.hud.mode_ready() or not game.hud.by_role:
        game._shutdown(1)
        return
    await game._start()
    var used=[]
    var scores=[]
    var seen={}
    var lines=0
    var polls=0
    var frames=0
    while (game.hud.is_playing or game.waiting_start) and frames<18000:
        frames+=1
        if game.waiting_start or not game.server_done:
            await create_timer(.03).timeout
            continue
        game._process(.06 if game.dolly.active else .42)
        if not game.waiting_start and game.showing_score and not scores.has(game.game_no):
            scores.append(game.game_no)
            print("SCORE ",game.game_no," ",game.results.back().winner)
            var end=game.logbook.back()
            var questions=game.logbook.filter(func(x):return x.type=="ask")
            var answers=game.logbook.filter(func(x):return x.type=="reply")
            ok=ok and questions.size()==6 and answers.size()==6
            ok=ok and (questions+answers).all(func(x):return x.round==1)
            for role in ["平民","卧底"]:
                var word=end.words[end.roles.find(role)]
                ok=ok and not used.has(word)
                used.append(word)
        if game.ballot and game.ballots.final_line!="":
            var key=str(game.game_no)+"_"+str(game.work.size())
            if not seen.has(key):
                seen[key]=1
                polls+=1
                ok=ok and game.ballots.current==game.ev.votes.size()
        if game.clocked==0 and game.ev.get("type") in ["say","ask","reply","guess"] and not game.dolly.active:
            lines+=1
    var winners=game.results.map(func(x):return x.winner)
    print("RESULT ",winners," scores ",scores," lines ",lines," ballots ",polls," frames ",frames)
    # Two two-round games and one three-round game, no ties. Each has one blank guess.
    ok=ok and winners==["白板","平民","卧底"] and scores==[1,2,3] and not game.hud.is_playing
    # Per game: 12 first-round Q&A lines, 1 guess, and 11 or 15 descriptions.
    ok=ok and used.size()==6 and lines==24+24+28 and polls==7 and not game.recorder.is_recording()
    game._shutdown(0 if ok else 1)


