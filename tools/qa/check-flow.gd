extends SceneTree
# Start after importing client/. These fixtures are never sent to the server.
var game
var failures=0

func _initialize():
    OS.set_environment("WD_PORT","1")
    OS.set_environment("WD_VOICE_PORT","1")
    OS.set_environment("WD_PRESET","mixed")
    call_deferred("run_cases")

func check(condition,description):
    if condition: print("PASS ",description)
    else:
        push_error(description)
        failures+=1

func run_cases():
    game=load("res://scripts/main.gd").new()
    root.add_child(game)
    await process_frame
    while game.hud.checking: await process_frame
    game.paused=true
    game.mixer.enabled=false
    game.hud.is_playing=true
    game.hud.auto_clean=true
    game.server_done=true
    game.hud.layout()
    var vote={"round":1,"type":"vote","votes":[{"seat":1,"target":2},{"seat":2,"target":4}]}
    # Synthetic cues only. No deck, transcript, or seat assignments are needed.
    var raw=[
        {"type":"deal","round":1},
        {"type":"ask","round":1,"seat":6,"target":2,"text":"问题一"},
        {"type":"reply","round":1,"seat":2,"target":6,"text":"回答一"},
        vote,{"type":"round","round":2},
        {"type":"ask","round":2,"seat":3,"target":5,"text":"问题二"},
        {"type":"reply","round":2,"seat":5,"target":3,"text":"回答二"}
    ]
    game.replay=true
    for entry in raw: game._feed([entry])
    check(game.logbook==raw and game.work.size()==raw.size()+3,"逐条轮询不改变公开历史")
    var extra=game.work.filter(func(x):return x.type in ["challenge","rules"])
    check(extra.size()==3 and extra[0].type=="rules" and extra[1].fromSeat==6 and extra[1].toSeat==2,"旧档保留开场和两轮质疑")
    game._present({"type":"round","round":2})
    check(game.guide.route_steps()==[0,1,2,3] and game.guide.detail.contains("质疑"),"历史回放按原轮次显示质疑")
    game.replay=false
    game.logbook.clear()
    game.work.clear()
    game._present({"type":"round","round":1})
    check(game.guide.route_steps()==[0,1,2,3],"第一轮的进度条含质疑")
    for who in [2,4]:
        game._feed([{"round":1,"type":"say","seat":who,"text":"让我补一句。","defense":true}])
    game._feed([vote])
    check(game.work.size()==4 and game.work[0].type=="tie","跨两批答辩只出现一次平票说明")
    for entry in game.work: game._present(entry)
    check(game.guide.heading=="平票复投" and game.guide.step==2,"复投说明")
    game.clocked=3.79
    game._show_votes()
    check(game.shown==0 and game.ballots.current==0,"观众竞猜期间没有提前亮票")
    game.clocked=3.81
    game._show_votes()
    check(game.shown==1 and game.guide.badge=="平票复投","投票阶段继续标明复投")
    game.retired={4:"白板"}
    game._present({"type":"round","round":2})
    check(game.guide.hint.begins_with("白板已出局") and not game.revote,"白板先出局后改找卧底")
    check(game.guide.route_steps()==[0,2,3] and game.guide.detail.contains("直接投票"),"第二轮起只显示描述、投票、揭晓")
    game.work.clear()
    for who in [1,2,3,5,6]:
        game._present({"round":2,"type":"say","seat":who,"text":"一条新线索。"})
    game.paused=false
    game.server_done=false
    game.time_left=0
    game._process(1.2)
    check(game.hud.tip.text=="正在收集选票…","后续轮描述完等待投票")
    game.paused=true
    game.server_done=true
    game._present({"round":2,"type":"tie"})
    check(game.guide.step==2 and game.guide.route_steps()==[0,2,3],"平票答辩归在投票阶段")
    game._present({"round":2,"type":"say","seat":1,"text":"补充线索。","defense":true})
    check(game.guide.step==2 and game.guide.badge=="平票答辩" and game.described==5,"答辩不计入轮流描述")
    game.retired={1:"平民",3:"平民"}
    game._present({"type":"round","round":3})
    check(game.guide.heading.contains("最终轮") and game.guide.hint.contains("都还在场") and game.guide.detail.contains("两名平民"),"第三轮最终轮提示")
    game.replay=true
    game.logbook.append({"type":"round","round":4})
    game._present({"type":"round","round":3})
    check(not game.guide.heading.contains("最终轮"),"旧档第四轮可继续播放")
    game.retired[2]="卧底"
    game._present({"type":"round","round":4})
    check(game.guide.heading.contains("第四轮") and game.guide.hint.begins_with("卧底已出局"),"第四轮改找白板")
    game._present({"type":"say","round":4,"seat":6,"text":"发言计数"})
    check(game.guide.counter=="1/3","发言进度排除已出局的选手")
    game._leave()
    check(not game.guide.visible and game.hud.header.visible,"回到大厅还原界面")
    game._shutdown(1 if failures else 0)

