extends Node
const Theatre=preload("res://scripts/theater.gd")
const Display=preload("res://scripts/overlay.gd")
const Mixer=preload("res://scripts/mixer.gd")
const Recorder=preload("res://scripts/recorder.gd")
const NAMES=Display.NAMES
const Reaction=preload("res://scripts/reaction.gd")
var pair=Reaction.new()
const Motion=preload("res://scripts/motion.gd")
var dolly=Motion.new()
var series_live=false
var game_no=1
var results=[]
var showing_score=false
var by_role_live=false
var questions_live=1
var saved_offsets=Vector2.ZERO
const REST_AFTER_LINE=.99
const Guide=preload("res://scripts/guide.gd")
const VOTE_HOLD=3.8
const VOTE_STEP=1.26
const Ballots=preload("res://scripts/ballots.gd")
var ballots=Ballots.new()
var guide=Guide.new()
var previous_kind=""
var described=0
var revote=false
var saved_tip=""
const Gestures=preload("res://scripts/gestures.gd")
var gestures=Gestures.new()
const Director=preload("res://scripts/director.gd")
var desk
var player=preload("res://scripts/player.gd").new()
var player_key=""
var turn_request={}
var retry_info={}
var retry_button
var roster=preload("res://scripts/roster.gd").new()
var manual_shot=0
var reversed_seats=false
var reversed_live=false
var captured_voices=0
var captured_misses=0
var cut_log=[]
var record_from_beginning=false
var record_complete=false
var capture_end=0.
var rec_pause=0.
var start_voice_count=0
var start_voice_missed=0
var stage=Theatre.new()
var hud=Display.new()
var mixer=Mixer.new()
var recorder=Recorder.new()
var host="http://127.0.0.1:3917"
var connected=false
var work=[]
var logbook=[]
var session=""
var version=0
var server_done=false
var source=""
var tags=[]
var waiting_start=false
var paused=false
var time_left=0.0
var wait_voice=0.0
var elapsed=0.0
var clocked=0.0
var buffer_time=0.0
var ev={}
var ballot=false
var shown=0
var retired={}
var ending=false
var inspection=0
var exit_queued=false
var clean=false
var record_run=false
var replay=false
var loop_cd=0.0
var sub=[]
var started_at=0
var user_lock=false
var portrait=OS.get_environment("WD_PORTRAIT")=="1"
var finishing=false

func _ready():
    Engine.max_fps=60
    get_tree().auto_accept_quit=false
    get_window().gui_embed_subwindows=false
    if OS.has_environment("WD_PORT"): host="http://127.0.0.1:"+OS.get_environment("WD_PORT")
    if portrait:
        get_window().content_scale_size=Vector2i(1080,1920)
        get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
        recorder.frame_size=Vector2i(1080,1920)
    hud.series=OS.get_environment("WD_SERIES")=="1"
    hud.portrait=portrait
    stage.portrait=portrait
    mixer.availability.connect(func(ok):
        hud.speech_ready=ok
        hud.local_voice=mixer.local_voice
        hud.layout())
    add_child(stage)
    add_child(gestures)
    gestures.setup(stage)
    add_child(hud)
    add_child(pair)
    pair.setup(stage,hud)
    dolly.setup(stage,pair)
    guide.setup(hud)
    ballots.setup(hud)
    add_child(mixer)
    add_child(recorder)
    desk=Director.new()
    desk.setup(self)
    add_child(desk)
    player.setup(hud)
    hud.add_child(player)
    player.answer.connect(_answer)
    roster.setup(hud)
    hud.add_child(roster)
    retry_button=hud.btn(hud,"",235 if portrait else 655,282 if portrait else 155,610,62,"",true)
    retry_button.z_index=15
    retry_button.pressed.connect(_retry)
    retry_button.hide()
    recorder.status_changed.connect(_record_status)
    hud.command.connect(_action)
    # Only choose a preset on entry. Later health checks respect manual changes.
    hud.checking=true
    hud.layout()
    await _health()
    hud.checking=false
    _select_live(OS.get_environment("WD_PRESET"))
    if "--play-and-record" in OS.get_cmdline_user_args():
        hud.human=true
        hud.arm=true
        hud.layout()
        if not mixer.online: await mixer._check_voice()
        if not hud.is_playing and not waiting_start: _start()

func _select_live(preset=""):
    # Never downgrade an expected mixed match if an older service is still running.
    hud.mode=3 if preset=="split" else Display.MODEKEYS.find(preset)
    if hud.mode<1:
        hud.mode=1 if hud.providers.has("deepseek") and not hud.providers.has("openai") else 3
    hud.by_role=hud.mode==3
    if hud.by_role: hud.role_map={"civil":"deepseek","spy":"openai","blank":"openai"}
    if preset=="split": hud.role_map={"civil":"split","spy":"openai","blank":"deepseek"}
    hud.questions="all"
    hud.layout()
    return hud.mode_ready()

func fetch(path:String,body=null,timeout=5.0):
    var req=HTTPRequest.new()
    add_child(req)
    req.timeout=timeout
    var result={"error":"裁判服务未连接"}
    var headers=["Content-Type: application/json"]
    if player_key!="" and (path.begins_with("/poll?") or path=="/action"): headers.append("X-Player: "+player_key)
    var rc=req.request(host+path,headers,HTTPClient.METHOD_GET if body==null else HTTPClient.METHOD_POST,"" if body==null else JSON.stringify(body))
    if rc==OK:
        var response=await req.request_completed
        if response[1]>0:
            var value=JSON.parse_string(response[3].get_string_from_utf8())
            if value is Dictionary: result=value
    req.queue_free()
    return result
func _health():
    var status=await fetch("/health",null,2)
    var recognized=status.get("app","")=="mask6"
    connected=recognized and status.get("freshJudge","")=="deepseek"
    hud.service_note="" if connected else ("请关闭旧版对局服务，再重新启动" if recognized else "未连接对局服务，请用「启动游戏.cmd」打开")
    hud.providers=status.get("providers",[]) if connected else []
    hud.layout()

func _action(k:String):
    if exit_queued or hud.checking: return
    if inspection:
        _close_card()
        return
    if k=="director":
        if hud.human_live:
            player.reveal()
            return
        desk.toggle()
        return
    if k=="close" or k=="close2":
        hud.close_all()
        return
    if hud.cover.visible and not k in ["mode","loop"]: return
    if k=="audio":
        hud.voices=not hud.voices
        mixer.enabled=hud.voices
        if not mixer.enabled: mixer.dialog.stop()
        hud.layout()
        return
    if k=="lock":
        if hud.human_live: return
        if hud.auto_clean: return
        if recorder.is_busy():
            hud.toast("录像中已锁牌")
            return
        user_lock=not user_lock
        hud.locked=user_lock or clean
        hud.toast("已锁牌" if hud.locked else "可点牌查看")
        hud.layout()
        return
    if k=="record":
        if recorder.is_recording():
            recorder.finish()
            return
        if recorder.is_busy(): return
        if hud.is_playing:
            if ending: return
            hud.arm=true
            _capture()
        else:
            hud.arm=not hud.arm
            hud.toast("下局自动录像，开局后锁牌" if hud.arm else "自动录像已关闭")
            hud.layout()
        return
    if k=="clean":
        if recorder.is_busy(): return
        clean=not clean
        if clean: hud.notice.hide()
        hud.auto_clean=clean or recorder.is_recording()
        hud.locked=user_lock or hud.auto_clean
        hud.layout()
        return
    if k=="pause":
        if hud.is_playing:
            if ending and not series_live:
                _leave()
                return
            paused=not paused
            guide.stop_motion=paused
            if recorder.is_recording() and hud.caption.visible:
                if paused and time_left>0: rec_pause=Time.get_ticks_msec()
                elif not paused: _extend_line()
            mixer.dialog.stream_paused=paused
            stage.motion=not paused
            hud.mark_icon("pause","play" if paused else "pause")
            if paused and not hud.auto_clean: hud.toast("已暂停")
        return
    if k=="view":
        if ending: return
        hud.wide_only=not hud.wide_only if manual_shot==0 else false
        manual_shot=0
        _set_camera()
        _show_seats()
        hud.layout()
        return
    if k=="exit":
        _leave()
        return
    if hud.is_playing or waiting_start: return
    if k=="reverse":
        if hud.mode!=3 or hud.by_role: return
        reversed_seats=not reversed_seats
        hud.reversed_seats=reversed_seats
        hud.layout()
        return
    mixer.sound("click")
    match k:
        "join":
            hud.human=not hud.human
            hud.layout()
            hud.toast("已入座。词牌与输入内容都会录进视频。" if hud.human else "六位 AI 入座，你可以全程观战。")
        "start": _start(false)
        "replay": _start(true)
        "book":
            hud.cover.show()
            hud.rules.show()
        "folder":
            DirAccess.make_dir_recursive_absolute(recorder.output_directory)
            recorder.open_folder()
        "setting":
            hud.cover.show()
            hud.settings.show()
            _health()
        "mode":
            hud.mode=hud.mode%3+1
        "loop": hud.cycle_format()
    hud.layout()

func _match_options():
    var conf={"mode":Display.MODEKEYS[hud.mode],"judge":"ai","questions":hud.questions,"recover":true}
    if hud.human: conf.human=true
    if conf.mode=="mixed":
        if hud.by_role: conf.roleMap=hud.role_map.duplicate()
        else: conf.reversed=reversed_seats
    return conf

func _start(again=false,archive={},next_game=false):
    if hud.checking or waiting_start or (hud.is_playing and not next_game) or exit_queued: return
    stage.hovered=0
    Input.set_default_cursor_shape(Input.CURSOR_ARROW)
    if recorder.is_busy() and not (next_game and recorder.is_recording()):
        hud.toast("正在封装上局录像")
        return
    if not next_game:
        series_live=hud.series and not again
        game_no=1
        results=[]
    else:
        game_no+=1
        showing_score=false
        desk._cover()
        mixer.stop()
    waiting_start=true
    version+=1
    var token=version
    replay=again
    manual_shot=0
    hud.close_all()
    hud.launching=true
    hud.layout()
    if not connected or not hud.mode_ready(): await _health()
    if token!=version: return
    if not connected or (not again and not hud.mode_ready()):
        waiting_start=false
        hud.launching=false
        if next_game: _leave()
        hud.toast(hud.service_note if not connected else "模型未就绪，请检查模型设置并重启对局服务。",5)
        hud.layout()
        return
    var meta={}
    if again:
        meta=archive if not archive.is_empty() else await fetch("/last")
    else:
        meta=await fetch("/start",_match_options())
    if token!=version:
        if not again and meta.has("id"): fetch("/stop",{"id":meta.id})
        return
    hud.launching=false
    waiting_start=false
    if not meta.has("id"):
        if next_game: _leave()
        hud.toast(meta.get("error","无法开局"))
        hud.layout()
        return
    session=meta.id
    roster.update_counts([4,1,1],[])
    roster.show()
    player_key=meta.get("playerKey","") if not again else ""
    hud.human_live=player_key!=""
    player.reset()
    turn_request={}
    if hud.human_live:
        desk.dismiss()
        player.show()
    reversed_live=meta.get("reversed",false)
    by_role_live=meta.get("byRole",false)
    questions_live=meta.get("questions",1)
    source="双模型" if meta.mode=="mixed" else "模型局"
    if by_role_live: source="身份局"
    if hud.human_live: source="真人 · 招财猫"
    if again: source="回放 · "+source
    tags=meta.models.duplicate()
    ev={}
    work.clear()
    logbook.clear()
    previous_kind=""
    described=0
    revote=false
    guide.reset()
    guide.match_no=game_no if series_live else 0
    showing_score=false
    hud.hide_cast()
    retired.clear()
    for i in 6: stage.muted[i]=false
    server_done=false
    ending=false
    ballot=false
    time_left=0
    wait_voice=0
    paused=false
    loop_cd=0
    if not next_game:
        elapsed=0
        mixer.reset()
    stage.motion=true
    stage.cut_to(0)
    hud.is_playing=true
    hud.round_lab.text="回放" if again else "出题"
    hud.mark.text=source+(" %d/3"%game_no if series_live else "")
    hud.mark_icon("pause","pause")
    hud.notice.hide()
    hud.summary.hide()
    buffer_time=0.
    hud.layout()
    if hud.arm and not next_game: _capture()
    _poll(token)

func _feed(batch):
    logbook.append_array(batch)
    # The poll cursor / replay archive use raw events. Only the local
    # presentation queue gets breaks, even when a tie spans two polls.
    for item in batch:
        var kind="defense" if item.get("defense",false) else item.type
        if kind=="ask":
            work.append({"type":"challenge","round":item.round,"fromSeat":int(item.seat),"toSeat":int(item.target),"index":int(item.get("index",1)),"total":int(item.get("total",1))})
        elif kind=="defense" and previous_kind!="defense":
            work.append({"type":"tie","round":item.round})
        work.append(item)
        if item.type=="deal" and game_no==1: work.append({"type":"rules","round":1})
        previous_kind=kind
        if item.type in ["say","ask","reply","guess"]: mixer.prepare(item)
func _poll(token):
    while token==version and hud.is_playing and not server_done:
        var got=await fetch("/poll?id="+session+"&from="+str(logbook.size()))
        if token!=version: return
        var err=got.get("error","")
        if not err.is_empty():
            _leave()
            hud.toast(err,5.5)
            print("SHOW HALT ",err)
            return
        _feed(got.get("events",[]))
        if got.has("counts") and got.counts!=roster.counts: roster.update_counts(got.counts,retired.values())
        retry_info=got.get("retry",{})
        if retry_info.is_empty(): retry_button.hide()
        if got.has("private"):
            var personal=got["private"]
            if personal.word!="" and player.card.text=="等待发牌":
                player.deal(personal.word)
            var request=personal.pending
            if request is Dictionary and request.turn!=player.last_turn:
                turn_request=request
        server_done=got.get("done",false)
        if server_done: break
        await get_tree().create_timer(.33).timeout

func _retry():
    if retry_info.is_empty() or retry_button.disabled: return
    var token=version
    retry_button.disabled=true
    var result=await fetch("/retry",{"id":session,"retry":retry_info.id})
    retry_button.disabled=false
    if token==version and result.has("ok"):
        retry_button.hide()
        retry_info={}
        buffer_time=0.

func _answer(body):
    var token=version
    body.id=session
    var response=await fetch("/action",body)
    if token!=version or player.last_turn!=body.turn: return
    if response.has("ok") or response.get("error","") in ["本次操作已结束","这次操作已结束"]:
        player.result("")
        hud.tip.hide()
        buffer_time=0.
    else:
        player.result(response.get("error","提交失败，请重试"))

func _capture():
    _close_card()
    hud.auto_clean=true
    hud.locked=true
    hud.layout()
    hud.notice.hide()
    sub.clear()
    cut_log.clear()
    capture_end=0.
    rec_pause=0.
    record_complete=false
    record_from_beginning=ev.is_empty() and game_no==1
    start_voice_count=mixer.lines
    start_voice_missed=mixer.missed
    record_run=recorder.start()
    if not record_run:
        hud.auto_clean=clean
        hud.locked=clean or user_lock
        hud.arm=false
        hud.layout()
        return
    started_at=Time.get_ticks_msec()
    print("REC START ",session)
    if not ev.is_empty():
        _record_cut(ev)
        if hud.caption.visible and time_left>0:
            sub.append([0.,maxf(.1,time_left-.2),NAMES[int(ev.seat)-1]+"  "+mixer.spoken(ev)])

func _record_cut(item):
    if not recorder.is_recording() or item.is_empty(): return
    var cue={"at":(Time.get_ticks_msec()-started_at)*.001,"event":item.type,"round":int(item.get("round",1))}
    cue.game=game_no
    if item.has("seat"): cue.seat=int(item.seat)
    if item.has("target"): cue.target=int(item.target)
    if item.has("defense"): cue.defense=true
    cut_log.append(cue)
func _extend_line():
    if rec_pause>0. and sub.size():
        sub.back()[1]+=(Time.get_ticks_msec()-rec_pause)*.001
    rec_pause=0.
func _record_status(s:String,_can:bool):
    print("REC ",s)
    if s.contains("录制中"): return
    if s.begins_with("正在保存"):
        capture_end=(Time.get_ticks_msec()-started_at)*.001
        _extend_line()
        record_complete=record_from_beginning and ending and clocked>=2. and (not series_live or (game_no==3 and showing_score))
        captured_voices=mixer.lines-start_voice_count
        captured_misses=mixer.missed-start_voice_missed
    if not recorder.is_recording():
        hud.auto_clean=clean
        hud.locked=user_lock or clean
        hud.layout()
    if s.begins_with("录像已保存"):
        _save_subtitles(recorder.last_video)
        record_run=false
        print("VIDEO ",recorder.last_video)
    if not hud.auto_clean: hud.toast(s,2.3)
    if exit_queued and not recorder.is_busy(): _shutdown()

func _stamp(seconds):
    var ms=roundi(seconds*1000)
    return "%02d:%02d:%02d,%03d"%[ms/3600000,(ms/60000)%60,(ms/1000)%60,ms%1000]
func _save_subtitles(path):
    if path.is_empty(): return
    var f=FileAccess.open(path.get_basename()+".srt",FileAccess.WRITE)
    if f:
        for i in sub.size():
            var line=sub[i]
            line[1]=minf(line[1],capture_end)
            f.store_string("%d\n%s --> %s\n%s\n\n"%[i+1,_stamp(line[0]),_stamp(line[1]),line[2]])
        f.close()
    var paper=FileAccess.open(path.get_basename()+".json",FileAccess.WRITE)
    if paper:
        paper.store_string(JSON.stringify({"session":session,"type":source,"models":tags,"voices":captured_voices,"voiceMisses":captured_misses,"replay":replay,"complete":record_complete,"subtitles":sub,"timeline":cut_log,"reversed":reversed_live,"byRole":by_role_live,"questions":questions_live,"results":results,"series":series_live,"format":"9:16" if portrait else "16:9"},"  "))
        paper.close()

func _set_camera():
    dolly.cancel()
    pair.stop()
    stage.hovered=0
    Input.set_default_cursor_shape(Input.CURSOR_ARROW)
    if manual_shot and hud.is_playing:
        stage.cut_to(manual_shot,0,false)
        stage.active_seat=int(ev.get("seat",0))
        stage.listener=int(ev.get("target",0))
        stage.talking=ev.get("type","") in ["say","ask","reply","guess"]
    elif hud.wide_only or not hud.is_playing:
        stage.cut_to(0)
        if hud.is_playing and ev.get("type","") in ["say","ask","reply","guess","out"]:
            stage.active_seat=int(ev.seat)
            stage.listener=int(ev.get("target",0))
            stage.talking=ev.type!="out"
    elif ev.get("type","") in ["say","ask","reply","guess","out"]:
        stage.cut_to(int(ev.seat),int(ev.get("target",0)),ev.type!="out")
        if ev.type in ["ask","reply"]: pair.start(int(ev.seat),int(ev.target))
    else: stage.cut_to(0)
    if guide.mode=="track": guide._arrange()

func _present(item,arrived=false):
    ev=item
    if hud.human_live:
        if item.type!="vote": player.log_event(item)
        if item.type=="end": player.rest("本局结束")
        if item.type=="guess" and item.seat==1 and not item.correct: player.rest("未猜中，你已出局，继续观战")
    _record_cut(item)
    gestures.cue(item)
    ballots.clear()
    manual_shot=0
    wrong_guess=false
    if arrived:
        stage.talking=ev.type in ["say","ask","reply","guess"]
        if guide.mode=="track": guide._arrange()
    else:
        _set_camera()
    ballot=false
    hud.tip.hide()
    hud.caption.hide()
    hud.summary.hide()
    clocked=0
    buffer_time=0
    wait_voice=0
    var who=int(item.get("seat",0))
    var r=int(item.get("round",1))
    var speaker=NAMES[who-1] if who else ""
    var label=guide.round_name(r)
    match item.type:
        "deal":
            stage.deal()
            mixer.sound("team")
            guide.card("title",1,0,"","听描述，投票找出卧底和白板")
            if series_live and game_no>1: guide.hint="新词已发，身份重新抽取"
            time_left=2.8
            if hud.human_live:
                var blank=player.identity.text=="白板"
                guide.card("title",1,0,"你是白板" if blank else player.card.text,
                    "你没有词，听线索猜平民词" if blank else "记住你的词，发言时不要直接说出来",
                    "1 号招财猫  ·  "+player.identity.text)
                time_left=5.5
            label="发牌"
        "rules":
            label="分牌规则"
            mixer.sound("flip",-14)
            guide.card("roles")
            time_left=7.8
        "round":
            mixer.sound("phase",-15)
            described=0
            revote=false
            # Completed archives arrive in one poll. Preserve the original route for older recordings.
            guide.has_questions=r==1 or (replay and logbook.any(func(e):return e.type=="ask" and int(e.round)==r))
            if r==1:
                guide.card("transition",r,0,label+"  ·  轮流描述","每人说一句线索，不能直接说出自己的词。","白板要听别人怎么说，装作自己也有词。")
                time_left=5.5
            else:
                var goal="卧底和白板都还在场。"
                if retired.values().has("卧底"): goal="卧底已出局，接下来找出没有词的白板。"
                elif retired.values().has("白板"): goal="白板已出局，接下来找出拿到不同词的卧底。"
                var note="每人再说一条新线索，说完直接投票。"
                if guide.has_questions: note="每人再说一条新线索，然后点名质疑。"
                var final_round=r==3 and not (replay and logbook.any(func(e):return int(e.round)>3))
                if final_round:
                    note="只剩两名平民，投票后仍在场的潜伏者获胜。" if retired.values().count("平民")==2 else "最后一次投票，仍在场的潜伏者获胜。"
                guide.card("transition",r,0,label+("  ·  最终轮" if final_round else "  ·  还剩 %d 人"%(6-retired.size())),goal,note)
                time_left=5.0
        "challenge":
            guide.has_questions=true
            var a=int(item.fromSeat)
            var b=int(item.toSeat)
            var nth=int(item.get("index",1))
            var total=int(item.get("total",1))
            var note="本轮随机抽一人提问，对方回答后全员投票。"
            if total>1:
                label+="  ·  质疑 %d/%d"%[nth,total]
                note="每人都能问一次。点名一人，对方回答后换下一位。" if total==6-retired.size() else "本轮抽 %d 人依次提问，每人点名一位选手。"%total
                if nth==total: note="这是最后一次提问，回答后全员投票。"
            else: label+="  ·  点名质疑"
            guide.card("transition",r,1,label,"%d 号%s向 %d 号%s提问。"%[a,NAMES[a-1],b,NAMES[b-1]],note)
            label=guide.round_name(r)
            mixer.sound("phase",-17)
            time_left=4.65 if nth==1 else 3.4
        "tie":
            revote=true
            mixer.sound("phase",-16)
            guide.card("transition",r,2,"平票  ·  补充说明","平票的选手各说一句，其他人再听一轮。","随后全员复投，再次平票就抽签。")
            time_left=5.0
        "say","ask","reply","guess":
            var f="描述"
            if item.type=="ask":
                mixer.sound("sting",-12)
                f="质疑 "+str(int(item.target))+" 号"
            if item.type=="reply": f="回应 "+str(int(item.target))+" 号"
            if item.get("defense",false):
                f="平票答辩"
                guide.track(r,2,f)
            elif item.type=="guess":
                f="白板猜词"
                guide.track(r,3,f)
            elif item.type=="say":
                described+=1
                guide.track(r,0,"","%d/%d"%[described,6-retired.size()])
            else:
                var total=int(item.get("total",1))
                guide.track(r,1,"","%d/%d"%[int(item.get("index",1)),total] if total>1 else "")
            label="描述" if item.type=="say" else ("质疑" if item.type=="ask" else "回应")
            if item.get("defense",false): label="平票答辩"
            var display="%d 号  %s    /    %s"%[who,speaker,f]
            var line=mixer.spoken(item)
            hud.show_line(display,line)
            var d=mixer.play_voice(item)
            time_left=d+REST_AFTER_LINE
            if recorder.is_recording():
                var start=(Time.get_ticks_msec()-started_at)*.001
                sub.append([start,start+d+.22,"%s  %s"%[speaker,line]])
            if item.type=="guess":
                label="猜词"
                time_left+=.46
                if not item.correct: wrong_guess=true
        "vote":
            shown=0
            ballot=true
            ballots.begin(stage,retired,item.votes.size(),revote)
            mixer.sound("ballot",-7)
            if revote:
                guide.card("transition",r,2,"平票复投","这次只能投给刚才平票的选手。","如果最高票仍然并列，抽签决定谁出局。")
            else:
                guide.card("transition",r,2,"你会投给谁？","每人一票，票数最高的人出局。","先猜一猜，再看这 %d 票怎么投。"%item.votes.size())
            time_left=VOTE_HOLD+3.1+item.votes.size()*VOTE_STEP
        "out":
            label="揭晓"
            retired[who]=item.role
            roster.update_counts(roster.counts,retired.values())
            stage.muted[who-1]=true
            mixer.sound("failure",-13)
            guide.track(r,3)
            hud.show_beat("%d 号 %s出局  ·  %s"%[who,speaker,item.role],"白板可以猜一次平民的词，猜中就赢！" if item.role=="白板" else "场上还剩 %d 人"%(6-retired.size()))
            time_left=4.8 if item.role=="白板" else 3.25
        "end":
            roster.hide()
            guide.reset()
            if by_role_live and item.get("models",[]).size()==6:
                tags=item.models.duplicate()
            if tags.size()==6 and tags[0]!="隐藏":
                hud.show_cast(item.roles,tags,item.get("efforts",[]))
            ending=true
            label="终局"
            var a=""
            var b=""
            for i in 6:
                if item.roles[i]=="平民": a=item.words[i]
                if item.roles[i]=="卧底": b=item.words[i]
            for i in 6:
                if item.roles[i]==item.winner or (item.winner=="潜伏者" and item.roles[i]!="平民"):
                    stage.muted[i]=false
            stage.finale(item.words,item.roles,NAMES,hud.plain)
            mixer.sound("reveal",-6)
            hud.show_beat(item.winner+"获胜","平民　"+a+"　　 /　　 卧底　"+b)
            if hud.human_live:
                player.heading.text="本局结束"
                player.hint.text=item.reason
                hud.tip.hide()
            else:
                hud.tip.text=item.reason
                hud.tip.show()
            time_left=8.4
            results.append({"session":session,"winner":item.winner,"round":r,"models":tags.duplicate(),"efforts":item.get("efforts",[])})
            if recorder.is_recording() and not series_live: recorder.finish_after_result(time_left-.45)
    hud.round_lab.text=label


var hidden_parts=[]
var wrong_guess=false

func _show_seats():
    var wide=not ballots.active and not dolly.active and stage.shot==0 and inspection==0 and not ending and guide.mode not in ["title","roles","scores"]
    for i in 6:
        var badge=hud.badges[i]
        var tag=hud.vote_tags[i]
        var panel=tag.get_parent()
        badge.visible=wide
        panel.hide()
        if not wide: continue
        var p=stage.camera.unproject_position(stage.cards[i].global_position).round()
        badge.position=p+Vector2(-66,45)
        if portrait:
            badge.position=Vector2(74+i*160,1118)
        var id=i+1
        badge.modulate.a=.48 if retired.has(id) and not ending else 1.
        panel.position=p+Vector2(-64,-108)
        if portrait: panel.position=badge.position+Vector2(2,53)
        panel.show()
        var color=Display.GOLD
        if retired.has(id):
            tag.text=retired[id]
            color=Display.MUTED
        else: panel.hide()
        tag.add_theme_color_override("font_color",color)

func _show_votes():
    if clocked<VOTE_HOLD+shown*VOTE_STEP: return
    if shown>=ev.votes.size():
        if ballots.final_line.is_empty():
            if hud.human_live: player.log_event(ev)
            ballots.finish(int(ev.get("draw",0)))
            mixer.sound("phase",-14)
        return
    if shown==0:
        hud.round_lab.text="复投" if revote else "投票"
        guide.track(int(ev.round),2,"平票复投" if revote else "")
    var vote=ev.votes[shown]
    ballots.reveal(int(vote.seat),int(vote.target))
    shown+=1
    mixer.sound("click",-13)

func _process(dt):
    if exit_queued: return
    hud.intensity=mixer.amplitude
    stage.intensity=mixer.amplitude
    ballots.refresh(0. if paused or inspection else dt,not inspection and stage.shot==0)
    _show_seats()
    if loop_cd>0:
        loop_cd-=dt
        if loop_cd<=0 and not hud.cover.visible and not hud.is_playing: _start()
    if waiting_start or not hud.is_playing or paused or inspection>0: return
    clocked+=dt
    elapsed+=dt
    if dolly.active:
        if dolly.advance(dt):
            _present(work.pop_front(),true)
            _show_seats()
        return
    time_left-=dt
    if ballot: _show_votes()
    if time_left>0 or mixer.dialog.playing or (ballot and shown<ev.votes.size()): return
    if wrong_guess:
        wrong_guess=false
        stage.talking=false
        hud.show_beat("未猜中","白板出局")
        time_left=2.4
        return
    if ending:
        if series_live and not showing_score:
            showing_score=true
            clocked=0.
            time_left=7.2 if game_no==3 else 5.3
            _record_cut({"type":"score","round":int(ev.round)})
            stage.clear_reveal()
            hud.summary.hide()
            hud.tip.hide()
            hud.hide_cast()
            hud.round_lab.text="总比分" if game_no==3 else "比分"
            guide.results=results.duplicate()
            guide.card("scores")
            mixer.sound("phase",-12)
            if recorder.is_recording() and game_no==3: recorder.finish_after_result(time_left-.4)
            return
        if series_live and game_no<3:
            _start(false,{},true)
            return
        if recorder.is_busy(): return
        var repeat=hud.loop and not replay and not series_live
        _leave()
        if repeat: loop_cd=1.25
        return
    if not work.is_empty():
        if mixer.waiting(work[0]) and wait_voice<(66 if mixer.local_voice else 5):
            wait_voice+=dt
            if wait_voice>.65: stage.talking=false
            return
        if not hud.wide_only and dolly.begin(work[0]):
            hud.caption.hide()
            hud.summary.hide()
            hud.tip.hide()
            if guide.mode=="transition": guide.reset()
            gestures.cue({})
            ballots.clear()
            ballot=false
            manual_shot=0
            _show_seats()
            return
        _present(work.pop_front())
        _show_seats()
    elif not server_done:
        buffer_time+=dt
        stage.talking=false
        if not turn_request.is_empty() and player.pending.is_empty():
            player.request_turn(turn_request,revote)
            turn_request={}
        if not player.pending.is_empty():
            hud.caption.hide()
            hud.summary.hide()
            hud.tip.hide()
            return
        if not retry_info.is_empty():
            hud.tip.hide()
            var label=player.TITLES.get(retry_info.task,"操作")
            retry_button.text="%d 号 · %s · %s     点击重试"%[retry_info.seat,label,retry_info.reason]
            if not retry_button.visible:
                print("WAIT_RETRY ",retry_info.round," ",retry_info.seat," ",retry_info.task," ",retry_info.reason)
                retry_button.show()
            return
        if buffer_time>1.0 and not hud.tip.visible:
            hud.tip.text="等待选手发言…"
            match ev.get("type",""):
                "": hud.tip.text="AI 正在为本局出新词…"
                "reply": hud.tip.text="等待下一位提问…" if ev.get("index",1)<ev.get("total",1) else "正在收集选票…"
                "out": hud.tip.text="等待白板猜词…" if ev.role=="白板" else "准备下一轮…"
                "ask": hud.tip.text="等待回应…"
                "say":
                    if revote: hud.tip.text="等待复投…"
                    elif described==6-retired.size():
                        hud.tip.text="等待选手提问…" if guide.has_questions else "正在收集选票…"
            if guide.mode=="transition":
                if guide.detail==hud.tip.text: return
                guide.detail=hud.tip.text
                guide.queue_redraw()
            else:
                hud.tip.show()
            hud.caption.hide()
    elif hud.is_playing:
        _leave()
        hud.toast("未收到完整局记录")

func _leave():
    version+=1
    roster.hide()
    retry_info={}
    retry_button.hide()
    player.reset()
    player_key=""
    turn_request={}
    hud.human_live=false
    manual_shot=0
    if is_instance_valid(desk): desk._cover()
    loop_cd=0
    if inspection: _close_card()
    if hud.is_playing and not server_done and not replay: fetch("/stop",{"id":session})
    if recorder.is_recording(): recorder.finish()
    mixer.stop()
    hud.is_playing=false
    hud.launching=false
    waiting_start=false
    dolly.cancel()
    pair.stop()
    guide.reset()
    hud.hide_cast()
    stage.cancel_deal()
    stage.clear_reveal()
    gestures.cue({})
    ballots.clear()
    hud.close_all()
    hud.summary.hide()
    hud.caption.hide()
    hud.tip.hide()
    hud.round_lab.text="假面之夜"
    hud.layout()
    paused=false
    stage.motion=true
    stage.hovered=0
    stage.cut_to(0)
    ballot=false
    ev={}
    retired.clear()
    ending=false
    for i in 6:
        stage.muted[i]=false
        stage.cards[i].show()
        stage.cards[i].position=stage.cards[i].get_meta("home")

func _open_card(id:int):
    if ending: return
    if hud.human_live:
        if id==1: player.reveal()
        else: hud.toast("只能查看自己的词牌")
        return
    if hud.locked or clean or recorder.is_busy() or hud.auto_clean:
        if not hud.auto_clean: hud.toast("已锁牌")
        return
    if not hud.is_playing:
        hud.toast("开局后可查看词牌")
        return
    if inspection or id<1 or id>6: return
    inspection=id
    saved_tip=hud.tip.text
    guide.conceal(true)
    mixer.dialog.stream_paused=true
    stage.motion=false
    pair.layer.hide()
    saved_offsets=Vector2(stage.camera.h_offset,stage.camera.v_offset)
    stage.camera.h_offset=0.
    stage.camera.v_offset=0.
    stage.hovered=0
    hidden_parts=[]
    for c in [hud.caption,hud.summary,hud.tip,hud.toolbar,hud.notice]:
        if c.visible and c!=hud.notice: hidden_parts.append(c)
        c.hide()
    var token=version
    var answer=await fetch("/card?id="+session+"&seat="+str(id))
    var word=answer.get("word")
    if token!=version or inspection!=id: return
    if word==null:
        _close_card()
        hud.toast("词牌尚未就绪")
        return
    stage.inspect_card(id,"白板" if word=="" else word,hud.serif)
    mixer.sound("flip",-15)
    hud.tip.text="点击放回"
    hud.tip.show()

func _close_card():
    if not inspection: return
    inspection=0
    stage.put_back()
    stage.camera.h_offset=saved_offsets.x
    stage.camera.v_offset=saved_offsets.y
    if pair.show_pair: pair.layer.show()
    stage.motion=not paused
    mixer.dialog.stream_paused=paused
    hud.tip.hide()
    hud.tip.text=saved_tip
    guide.conceal(false)
    for c in hidden_parts: c.show()
    hidden_parts.clear()

func _input(e):
    if exit_queued: return
    if e is InputEventKey and hud.human_live and player.entry.has_focus():
        if e.pressed and e.keycode==KEY_ESCAPE:
            player.entry.release_focus()
            get_viewport().set_input_as_handled()
        return
    if inspection and e is InputEventMouseButton and e.pressed:
        _close_card()
        get_viewport().set_input_as_handled()
        return
    if not e is InputEventKey or not e.pressed or e.echo: return
    if inspection:
        _close_card()
        get_viewport().set_input_as_handled()
        return
    if hud.cover.visible:
        if e.keycode==KEY_ESCAPE: hud.close_all()
        return
    match e.keycode:
        KEY_ESCAPE:
            if hud.is_playing or waiting_start or loop_cd>0: _leave()
            elif clean: _action("clean")
        KEY_F7: _action("director")
        KEY_F8: _action("clean")
        KEY_F9: _action("record")
        KEY_F11:
            var w=get_window()
            w.mode=Window.MODE_FULLSCREEN if w.mode==Window.MODE_WINDOWED else Window.MODE_WINDOWED
        KEY_M: _action("audio")
        KEY_V: _action("view")
        KEY_L: _action("lock")
        KEY_SPACE,KEY_ENTER: _action("pause" if hud.is_playing else "start")
        KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6: _open_card(e.keycode-KEY_1+1)
        _: return
    get_viewport().set_input_as_handled()

func _unhandled_input(e):
    if inspection or hud.cover.visible or exit_queued: return
    if e is InputEventMouseMotion and stage.shot==0:
        stage.hovered=stage.pick(e.position) if not hud.locked and not ending else 0
        Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if stage.hovered else Input.CURSOR_ARROW)
    elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
        var id=stage.pick(e.position)
        if id>0: _open_card(id)

func _notification(what):
    if what==NOTIFICATION_WM_CLOSE_REQUEST and not exit_queued:
        exit_queued=true
        loop_cd=0
        if recorder.is_recording(): recorder.finish()
        if not recorder.is_busy(): _shutdown()

func _shutdown(code=0):
    if finishing: return
    finishing=true
    exit_queued=true
    version+=1
    desk.dismiss()
    mixer.shutdown()
    await get_tree().create_timer(.22).timeout
    get_tree().quit(code)

func _snap(n):
    await RenderingServer.frame_post_draw
    var dir=ProjectSettings.globalize_path("res://../qa/screens")
    DirAccess.make_dir_recursive_absolute(dir)
    var prefix="vertical_" if portrait else ""
    get_viewport().get_texture().get_image().save_jpg(dir+"/"+prefix+n+".jpg",.97)

