extends SceneTree
# A lobby-only probe. The fake host accepts /health, never creates a session.
const BOTH=["deepseek","openai"]
const MAP={"civil":"deepseek","spy":"openai","blank":"openai"}
var failures=0

class Lobby extends "res://scripts/main.gd":
    var status={"app":"mask6","freshJudge":"deepseek","providers":["deepseek","openai"]}
    var attempted=[]
    func fetch(path:String,_body=null,_timeout=5.0):
        if path!="/health":
            attempted.append(path)
            return {"error":"unexpected"}
        await get_tree().process_frame
        return status.duplicate(true)

func _initialize():
    OS.set_environment("WD_VOICE_PORT","1")
    OS.set_environment("WD_PORT","1")
    OS.set_environment("WD_QA","")
    call_deferred("run")

func check(ok,detail):
    if not ok:
        failures+=1
        push_error(detail)

func run():
    for preset in ["mixed","deepseek",""]:
        var series=preset==""
        OS.set_environment("WD_PRESET",preset)
        OS.set_environment("WD_SERIES","1" if series else "0")
        OS.set_environment("WD_PORTRAIT","1" if preset=="deepseek" else "0")
        var game=Lobby.new()
        if preset=="deepseek": game.status.providers=["deepseek"]
        root.add_child(game)
        var ui=game.hud
        check(ui.checking and ui.start_text.disabled and not ui.info.text.contains("本地"),"初始状态")
        game._action("start")
        check(not game.waiting_start and game.attempted.is_empty(),"检测完成前不能开局")
        for i in 8:
            await process_frame
            if not ui.checking: break
        var conf=game._match_options()
        print("LOBBY ",ui.info.text," | ",ui.start_text.text)
        check(not ui.checking and not ui.start_text.disabled and ui.mode_ready(),"等待状态退出")
        check(ui.info.text.contains("DeepSeek 实时出词") and ui.info.text.contains("首轮全员质疑"),"实时出词与首轮质疑")
        for choice in 3:
            ui.question_buttons[choice].pressed.emit()
            check(game._match_options().questions==[1,2,"all"][choice],"首轮提问数量")
            check(ui.question_note.text.contains("第二轮起") and ui.question_note.text.contains("直接投票"),"后续轮次说明")
            check(ui.question_note.get_minimum_size().x<=644,"提问说明宽度")
        check(ui.info.text.contains("三局制" if series else "单局") and ui.series==series,"场次")
        check(ui.info.get_minimum_size().x<=960,"标题宽度在安全范围内")
        check(conf.judge=="ai" and conf.questions=="all" and not conf.has("seed"),"开局配置")
        if preset=="deepseek":
            check(conf.mode=="deepseek" and ui.mode==1,"DeepSeek 单模型")
        else:
            check(conf.mode=="mixed" and conf.roleMap==MAP and ui.by_role,"按身份预设")
            for i in 3:
                game._action("mode")
                check(ui.mode in [1,2,3] and game._match_options().judge=="ai","所有模式实时出题")
            game.status.providers=["deepseek"]
            await game._health()
            check(not ui.mode_ready() and ui.start_text.disabled and ui.mode==3,"缺少 OpenAI 时禁止悄悄降级")
            game.status.providers=["openai"]
            await game._health()
            check(ui.start_text.disabled and ui.info.text.contains("DeepSeek"),"必须有 DeepSeek 出题")
            game.status={"app":"mask6","providers":BOTH}
            await game._health()
            check(ui.start_text.disabled and ui.info.text.contains("旧版"),"旧服务不可用")
            game.status={}
            await game._health()
            check(ui.start_text.disabled and ui.info.text.contains("未连接"),"无服务时不走离线局")
        check(game.attempted.is_empty() and not ui.is_playing and not ui.arm and not game.recorder.is_busy(),"无自动开局或录像")
        game.desk.dismiss()
        game.mixer.shutdown()
        game.queue_free()
        await process_frame
    await create_timer(.25).timeout
    print("LOBBY failures=",failures)
    quit(0 if failures==0 else 1)

