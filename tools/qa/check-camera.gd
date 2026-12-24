extends SceneTree
# Launch with Godot --path client --script <absolute path to this script>
# Local synthetic fixture. No API, credentials or private cards.
var game
var failures=0
var shots=false
func _initialize():
    OS.set_environment("WD_PORT","1")
    OS.set_environment("WD_VOICE_PORT","1")
    OS.set_environment("WD_PRESET","mixed")
    shots=OS.get_environment("WD_SHOTS")=="1"
    call_deferred("run_cases")

func check(condition,description):
    if not condition:
        push_error(description)
        failures+=1
    else: print("PASS ",description)

func frame(key):
    if not shots: return
    await process_frame
    await game._snap("motion_"+key)

func run_cases():
    game=load("res://scripts/main.gd").new()
    root.add_child(game)
    await process_frame
    while game.hud.checking: await process_frame
    var ui=game.hud
    var camera=game.stage.camera
    game.mixer.enabled=false
    game.paused=true
    game.server_done=true
    if ui.has_method("show_cast"):
        game._action("setting")
        check(ui.mode==3 and ui.by_role,"双模型按身份分组")
        ui.assignment_buttons[1].pressed.emit()
        ui.question_buttons[1].pressed.emit()
        check(ui.questions==2 and ui.by_role and ui.role_map=={"civil":"deepseek","spy":"openai","blank":"openai"},"身份分组与双人提问")
        await frame("two_questions")
        ui.question_buttons[2].pressed.emit()
        check(str(ui.questions)=="all","全员提问")
        if not ui.series: game._action("loop")
        await frame("settings")
        game._action("close")
    ui.is_playing=true
    ui.auto_clean=true
    ui.mark.text="身份局"
    ui.layout()
    # Keep the frame identifiers used by the camera checks, with synthetic cues.
    var votes=[]
    for seat in range(1,7):
        votes.append({"seat":seat,"target":4 if seat in [2,5] else 2})
    var items={
        2:{"type":"say","round":1,"seat":1,"text":"第一位"},
        3:{"type":"say","round":1,"seat":2,"text":"第二位"},
        7:{"type":"say","round":1,"seat":6,"text":"跨桌移动"},
        8:{"type":"ask","round":1,"seat":6,"target":2,"text":"提问"},
        9:{"type":"reply","round":1,"seat":2,"target":6,"text":"回应"},
        10:{"type":"vote","round":1,"votes":votes},
        11:{"type":"out","round":1,"seat":2,"role":"卧底"},
        12:{"type":"round","round":2},
        13:{"type":"say","round":2,"seat":6,"text":"第六位"},
        14:{"type":"say","round":2,"seat":3,"text":"第三位"}
    }
    game._present({"type":"round","round":1})
    var max_step=0.
    var max_turn=0.
    for k in [2,3,7,{"type":"challenge","round":1,"fromSeat":6,"toSeat":2,"index":1,"total":2},8,9,10,11,12,13,14]:
        var item=k if k is Dictionary else items[k]
        var key="challenge" if k is Dictionary else str(k)
        var pos=camera.position
        var ray=camera.global_basis.get_rotation_quaternion()
        var moving=game.dolly.begin(item)
        if moving:
            check(pos.distance_to(camera.position)<.002,"镜头起点连续 "+key)
            ui.caption.hide()
            ui.summary.hide()
            if game.guide.mode=="transition": game.guide.reset()
            game._show_seats()
            var n=0
            while game.dolly.active and n<160:
                n+=1
                game.dolly.advance(1./60.)
                max_step=maxf(max_step,camera.position.distance_to(pos))
                max_turn=maxf(max_turn,rad_to_deg(ray.angle_to(camera.global_basis.get_rotation_quaternion())))
                pos=camera.position
                ray=camera.global_basis.get_rotation_quaternion()
                if n%14==0 and key in ["2","3","7","8","9","14"]: await frame(key+"_"+str(n))
            check(n>=30 and n<150 and camera.position.is_finite(),"移动时长与坐标 "+key)
        game._present(item,moving)
        if key=="10":
            game.guide.appeared=.6
            game.guide.queue_redraw()
            await frame("before_vote")
            game.clocked=19.
            for vote in item.votes:
                game._show_votes()
                game.ballots.age=.4
                if game.shown in [1,3,6]: await frame("count"+str(game.shown))
            game._show_votes()
            game.ballots.age=.4
            await frame("tally")
            check(game.ballots.received[1]==[1,3,4,6] and game.ballots.received[3]==[2,5],"选票归属与最高票")
        if key=="8" or key=="9": check(game.pair.show_pair and game.pair.second==2 and game.stage.shot==6,"问答保持原机位")
        if key in ["3","7","challenge","8","9","10","14"]: await frame(key+"_land")
    print("MOTION max step ",max_step," max turn ",max_turn)
    check(max_step<.31 and max_turn<4.,"60 帧轨迹连续")
    if ui.has_method("show_cast"):
        game.by_role_live=true
        game.tags=["隐藏","隐藏","隐藏","隐藏","隐藏","隐藏"]
        game._present(items[14])
        check(not ui.actor.text.contains("隐藏") and not ui.actor.text.contains("OpenAI"),"身份局发言隐藏型号")
        var end={"type":"end","round":2,"winner":"白板","reason":"结算布局",
            "words":["词甲","词乙","词甲","白板","词甲","词甲"],
            "roles":["平民","卧底","平民","白板","平民","平民"],
            "models":["deepseek-flash","gpt-6.3-astra","deepseek-flash","gpt-6.3-astra","deepseek-flash","deepseek-flash"],
            "efforts":["high","medium","high","medium","high","high"]}
        game._present(end)
        check(game.tags==end.models,"终局公布型号")
        if shots: await create_timer(1.1).timeout
        await frame("cast")
        game._leave()
    game._shutdown(1 if failures else 0)

