extends Window
# This native window never parents any node to the live programme viewport.
var game
var ui
var status
var counter
var signal_note
var transport=[]
var slips=[]
var seats=[]
var lanes=[]
var lens=[]
var titles=[]
var history_rows=[]
var games=[]
var selected={}
var page=0
var page_label
var replay_btn
var refresh_btn
var order_btn
var message
var back
var ahead
var hide_all
var last_update=0
var serial=0
var last_session=""
var was_playing=false
var generation=0
const PAPER=Color("fbdfad")
const IVORY=Color("faf5ea")
const LOW=Color("a6adaf")
const LIVE=Color("94d7c1")
const ROSE=Color("ef947e")
const MODES={"mixed":"双模型","deepseek":"DeepSeek","openai":"OpenAI"}

func setup(app):
    game=app
    ui=app.hud
    visible=false
    force_native=true
    disable_3d=true
    title="假面之夜  ·  私人导播台"
    min_size=Vector2i(675,531)
    size=Vector2i(890,700)
    content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    content_scale_size=Vector2i(890,700)
    content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    initial_position=Window.WINDOW_INITIAL_POSITION_ABSOLUTE
    var screen=DisplayServer.screen_get_usable_rect(app.get_window().current_screen)
    var ratio=minf(1.,(screen.size.y-80.)/700.)
    size=Vector2i(Vector2(size)*maxf(.76,ratio))
    position=screen.position+Vector2i(screen.size.x-size.x-32,54)

func word(p,t,x,y,w,h,pt,c=IVORY,left=false):
    var label=ui.txt(p,t,x,y,w,h,pt,c,false,HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER)
    label.clip_text=true
    label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
    return label
func button(p,t,x,y,w,h,fn,pt=16):
    var b=Button.new()
    b.text=t
    b.focus_mode=Control.FOCUS_NONE
    b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    b.add_theme_font_override("font",ui.plain)
    b.add_theme_font_size_override("font_size",pt)
    b.add_theme_color_override("font_color",IVORY)
    b.add_theme_color_override("font_hover_color",PAPER)
    b.add_theme_color_override("font_disabled_color",Color("6b7276"))
    b.add_theme_stylebox_override("normal",ui.plate("202326","dac4994f",9))
    b.add_theme_stylebox_override("hover",ui.plate("343334","f1d09bb4",9))
    b.add_theme_stylebox_override("pressed",ui.plate("423a30","f1d09be0",9))
    b.add_theme_stylebox_override("disabled",ui.plate("14171a","87949423",9))
    b.pressed.connect(fn)
    return ui.mount(p,b,x,y,w,h)
func glow(b,on):
    b.add_theme_color_override("font_color",PAPER if on else IVORY)
    b.add_theme_stylebox_override("normal",ui.plate("342c24" if on else "202326","e9c27cce" if on else "dac4994f",9))

func _ready():
    close_requested.connect(dismiss)
    window_input.connect(_shortcut)
    var desk=ui.pane(self,0,0,890,700,ui.plate("101317","101317",0))
    var logo=TextureRect.new()
    logo.texture=load("res://assets/stage/icon.svg")
    logo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    ui.mount(desk,logo,25,17,41,41)
    word(desk,"导播台",79,16,129,42,24,PAPER,true)
    signal_note=word(desk,"只采集游戏窗口",199,18,268,38,15,LOW,true)
    status=word(desk,"待 机",472,16,244,42,17,LIVE)
    counter=word(desk,"00:00",725,15,134,45,23,IVORY)
    var top=ui.pane(desk,24,72,842,240,ui.plate("161a1f","dbc39339",16))
    word(top,"私密词牌",19,9,127,36,18,PAPER,true)
    word(top,"点牌查看，不改变节目画面",136,9,375,36,14,LOW,true)
    hide_all=button(top,"收起全部",719,9,104,34,_cover,15)
    for i in 6:
        var x=18+136*i
        var card=ui.pane(top,x,53,126,127,ui.plate("0f1216","d2bd8940",9))
        seats.append(card)
        titles.append(word(card,"%02d  %s"%[i+1,game.NAMES[i]],1,6,124,29,16,IVORY))
        slips.append(button(card,"◇",9,39,108,48,_peek.bind(i),22))
        lanes.append(word(card,"—",4,92,118,27,14,LOW))
        lens.append(button(top,"特写",x,189,126,36,_camera.bind(i+1),15))
    for i in 6:
        var action=["start","view","clean","record","exit","folder"][i]
        transport.append(button(desk,"",24+142*i,328,132,45,_command.bind(action),16))
    var archive=ui.pane(desk,24,391,842,245,ui.plate("161a1f","dbc39339",16))
    word(archive,"近期对局",17,9,125,33,18,PAPER,true)
    back=button(archive,"‹",138,10,36,30,_step.bind(-1),21)
    page_label=word(archive,"1 / 1",181,9,53,34,14,LOW)
    ahead=button(archive,"›",241,10,36,30,_step.bind(1),21)
    refresh_btn=button(archive,"刷新",291,10,72,30,reload_history,14)
    for i in 4:
        var row=button(archive,"",17,51+i*46,533,38,_choose.bind(i),15)
        row.alignment=HORIZONTAL_ALIGNMENT_LEFT
        row.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
        history_rows.append(row)
    order_btn=button(archive,"",571,51,252,38,_toggle_order,15)
    replay_btn=button(archive,"回放选中局",571,97,252,38,_replay,16)
    word(archive,"新局由 DeepSeek 实时出词",570,146,255,37,14,LOW)
    message=word(desk,"",28,648,828,33,15,LOW,true)
    _page()
    set_process(false)

func _shortcut(event):
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_ESCAPE,KEY_F7: dismiss()
            KEY_F8: _command("clean")
            KEY_F9: _command("record")
            KEY_SPACE: _command("start")
            KEY_V: _command("view")
            KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6: _peek(event.keycode-KEY_1)

func toggle():
    if visible:
        dismiss()
        return
    if is_embedded() or not DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS):
        game.hud.toast("当前环境不支持独立导播窗口")
        return
    _cover()
    show()
    if is_embedded():
        hide()
        return
    set_process(true)
    _synchronize()
    reload_history()

func dismiss():
    _cover()
    set_process(false)
    hide()

func _cover():
    serial+=1
    for slip in slips:
        slip.text="◇"
        slip.add_theme_font_size_override("font_size",22)
        glow(slip,false)

func _peek(i):
    if not visible or is_embedded() or not game.hud.is_playing: return
    var slip=slips[i]
    if slip.text!="◇":
        slip.text="◇"
        glow(slip,false)
        return
    var token=game.version
    var ticket=serial
    slip.text="…"
    var answer=await game.fetch("/card?id="+game.session+"&seat="+str(i+1))
    var value=answer.get("word")
    if not visible or not game.hud.is_playing or ticket!=serial or token!=game.version or slip.text!="…": return
    if value==null:
        slip.text="◇"
        message.text="发牌后可查看。"
        return
    slip.text="白板" if value=="" else str(value)
    slip.add_theme_font_size_override("font_size",mini(22,int(94./maxi(slip.text.length(),1))))
    glow(slip,true)

func _command(k):
    if game.inspection: game._close_card()
    if k=="start" and game.hud.is_playing: k="pause"
    if k=="folder":
        DirAccess.make_dir_recursive_absolute(game.recorder.output_directory)
        game.recorder.open_folder()
        return
    if k=="start": game.hud.close_all()
    game._action(k)
    _synchronize()
func _camera(which):
    if not game.hud.is_playing: return
    if game.inspection: game._close_card()
    if game.manual_shot==which:
        game.manual_shot=0
        ui.wide_only=false
    else:
        game.manual_shot=which
    game._set_camera()
    game._show_seats()
    _synchronize()

func _synchronize():
    var playing=ui.is_playing
    var busy=game.recorder.is_busy()
    var recording=game.recorder.is_recording()
    if game.session!=last_session or playing!=was_playing:
        _cover()
        last_session=game.session
        was_playing=playing
        if not playing: reload_history()
    var seconds=int(game.elapsed) if playing else 0
    counter.text="%02d:%02d"%[seconds/60,seconds%60]
    signal_note.text=("录制中    ·    " if recording else "")+("净屏锁牌" if ui.auto_clean else "仅采集游戏窗口")
    signal_note.add_theme_color_override("font_color",ROSE if recording else LOW)
    status.text=(game.source+"   /   "+("暂停" if game.paused else ui.round_lab.text)) if playing else ("正在封装" if busy else "待机")
    for i in 6:
        var active=playing and game.stage.active_seat==i+1
        var which=game.stage.shot==i+1
        titles[i].add_theme_color_override("font_color",LIVE if active else IVORY)
        lens[i].disabled=not playing or game.ending
        lens[i].text="返自动" if playing and which and game.manual_shot!=0 else ("在镜" if playing and which else "特写")
        if lens[i].get_meta("lit",false)!=(playing and which):
            lens[i].set_meta("lit",playing and which)
            glow(lens[i],playing and which)
        slips[i].disabled=not playing
        var detail=str(game.tags[i]) if playing else "—"
        if playing and game.retired.has(i+1): detail="出局 · "+str(game.retired[i+1])
        lanes[i].text=detail
        lanes[i].tooltip_text=detail
    hide_all.disabled=not playing
    var names=["开局" if not playing else ("返回" if game.ending and not game.series_live else ("继续" if game.paused else "暂停")), "自动切镜" if ui.wide_only or game.manual_shot else "全景", "退出净屏" if ui.auto_clean else "净屏", ("结束录像" if recording else ("开始录像" if playing else ("取消预录" if ui.arm else "下局录像"))),"结束本局","录像目录"]
    for i in 6: transport[i].text=names[i]
    transport[0].disabled=game.waiting_start or ((busy or not ui.mode_ready()) and not playing)
    transport[1].disabled=not playing
    transport[2].disabled=busy
    transport[3].disabled=(busy and not recording) or game.ending
    transport[4].disabled=not playing and game.loop_cd<=0.
    var blocked=playing or busy or game.waiting_start
    replay_btn.disabled=blocked or selected.is_empty()
    order_btn.disabled=blocked or ui.mode!=3 or ui.by_role
    order_btn.tooltip_text="在大厅设置中选择双模型后可调换奇偶席"
    order_btn.text="按身份分配" if ui.mode==3 and ui.by_role else "双模型 · 1号 "+("DeepSeek" if game.reversed_seats else "OpenAI")
    if ui.notice.visible: message.text=ui.floating.text

func _process(_dt):
    if Time.get_ticks_msec()-last_update<100: return
    last_update=Time.get_ticks_msec()
    _synchronize()


func _step(d):
    page=clampi(page+d,0,maxi(0,(games.size()-1)/4))
    _choose(0)

func _choose(n):
    var i=page*4+n
    selected=games[i] if i<games.size() else {}
    _page()
    _synchronize()

func _page():
    var pages=maxi(1,ceili(games.size()/4.0))
    page_label.text="%d / %d"%[page+1,pages]
    back.disabled=page==0
    ahead.disabled=page>=pages-1
    for n in 4:
        var idx=page*4+n
        var btn=history_rows[n]
        btn.visible=idx<games.size()
        if not btn.visible: continue
        var data=games[idx]
        var date=Time.get_unix_time_from_datetime_string(str(data.createdAt).left(19))+int(Time.get_time_zone_from_system().bias)*60
        var stamp=Time.get_datetime_string_from_unix_time(date,true).substr(5,11)
        var desc="身份局" if data.get("byRole",false) else MODES.get(data.mode,"对局")
        btn.text="   %s      %s      %d 轮      ·     %s"%[stamp,desc,int(data.rounds),str(data.id).left(8)]
        btn.tooltip_text="各席模型在结算时公开" if data.get("byRole",false) else "  /  ".join(PackedStringArray(data.models))
        glow(btn,selected.get("id","")==data.id)

func reload_history():
    generation+=1
    var token=generation
    var result=await game.fetch("/history",null,3.)
    if token!=generation or not is_inside_tree(): return
    games=result.get("games",[])
    page=0
    selected={} if games.is_empty() else games[0]
    message.text=result.get("error","还没有已完成的对局。" if games.is_empty() else "最近 %d 局    ·    F7 收起    /    数字键仅在本窗口查看词牌"%games.size())
    _page()
    _synchronize()
func _replay():
    if selected.is_empty() or replay_btn.disabled: return
    game._start(true,selected)
func _toggle_order():
    if order_btn.disabled or ui.mode!=3: return
    game.hud.close_all()
    game._action("reverse")
    message.text="下局双模型已调整。奇数座和偶数座使用不同模型。"
    _synchronize()
