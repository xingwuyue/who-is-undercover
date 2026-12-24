extends CanvasLayer
signal command(action:String)
const Sign=preload("res://scripts/sign.gd")
const GOLD=Color("f3d19a")
const IVORY=Color("faf3e6")
const MUTED=Color("c7c5be")
const MINT=Color("9bdfc2")
const CORAL=Color("f48a78")
const NAMES=["招财猫","悟空","八戒","狐狸","小丑","夜枭"]
var plain=SystemFont.new()
var serif=SystemFont.new()
var header
var mode_badge
var title
var round_lab
var toolbar
var icons={}
var menu
var start_text
var join_button
var human=false
var human_live=false
var settings
var mode_row
var model_note
var rules
var badges=[]
var vote_tags=[]
var summary
var caption
var quote
var actor
var ticker
var prompt
var notice
var hide_timer=0.0
var time=0.0
var mode=3
var checking=true
var launching=false
var service_note=""
var arm=false
var locked=false
var wide_only=false
var voices=true
var auto_clean=false
var is_playing=false
var floating
var cover
var tip
var mark
var to_end
var bars=[]
var portrait=false
var speech_ready=false
var local_voice=false
var reversed_seats=false
var intensity=0.0
var cast=[]
var flags=[]
var desk
var info
var loop=false
var series:bool=false
var format_note
var providers=[]
const ROLE_KEYS=["civil","spy","blank"]
const ROLES=["平民","卧底","白板"]
const ROLE_COLORS=[MINT,CORAL,IVORY]
const QUESTION_COUNTS=[1,2,"all"]
var by_role=true
var role_map={"civil":"deepseek","spy":"openai","blank":"openai"}
var questions="all"
var question_buttons=[]
var question_note
var assignment_buttons=[]
var role_buttons=[]
var role_names=[]
var odd_even=[]
var distribution
var distribution_note
var footer
var keys_note
var cast_panel
var cast_names=[]
var cast_titles=[]
const CHOICES=["","DeepSeek","OpenAI","双模型"]
const MODEKEYS=["","deepseek","openai","mixed"]

func plate(color="080a0fcd",border="d5bd8a61",rad=16):
    var st=StyleBoxFlat.new()
    st.bg_color=Color(color)
    st.border_color=Color(border)
    st.set_border_width_all(1)
    st.set_corner_radius_all(rad)
    st.anti_aliasing=true
    return st

func mount(p,n,x,y,w,h):
    p.add_child(n)
    n.position=Vector2(x,y)
    n.size=Vector2(w,h)
    return n
func pane(p,x,y,w,h,skin=null):
    var n=Panel.new()
    n.add_theme_stylebox_override("panel",skin if skin else plate())
    return mount(p,n,x,y,w,h)
func txt(p,value,x,y,w,h,pt,col=IVORY,style=false,alignment=HORIZONTAL_ALIGNMENT_CENTER):
    var n=Label.new()
    n.mouse_filter=Control.MOUSE_FILTER_IGNORE
    n.text=value
    n.add_theme_font_override("font",serif if style else plain)
    n.add_theme_font_size_override("font_size",pt)
    n.add_theme_color_override("font_color",col)
    n.horizontal_alignment=alignment
    n.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    return mount(p,n,x,y,w,h)
func number_chip(p,num,x,y,d,lit):
    var disc=pane(p,x,y,d,d,plate("edcf9b" if lit else "08070580","f0d3a6a0",int(d/2)))
    disc.mouse_filter=Control.MOUSE_FILTER_IGNORE
    return txt(disc,"%02d"%num,0,-1,d,d,int(d*.49),Color("26190f") if lit else GOLD)

func btn(p,value,x,y,w,h,sig,lit=false):
    var n=Button.new()
    n.focus_mode=Control.FOCUS_NONE
    n.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    n.text=value
    n.add_theme_font_override("font",plain)
    n.add_theme_font_size_override("font_size",24)
    n.add_theme_color_override("font_color",Color("261d19") if lit else IVORY)
    n.add_theme_color_override("font_hover_color",Color("191610") if lit else GOLD)
    for state in ["normal","hover","pressed"]:
        var c="e9cb99" if state=="normal" else "fff1c9"
        n.add_theme_stylebox_override(state,plate(c if lit else ("0a0c11d9" if state=="normal" else "232222f0"),"e4c18599" if lit else "ffffff3b",13))
    if sig!="": n.pressed.connect(func(): command.emit(sig))
    return mount(p,n,x,y,w,h)
func icon(p,sym,tiptext,x,y,action):
    var n=Sign.new().init(sym,tiptext)
    n.pressed.connect(func(): command.emit(action))
    mount(p,n,x,y,64,64)
    icons[action]=n
    return n
func mark_icon(key,sym,lit=false):
    var b=icons[key]
    b.symbol=sym
    b.lit=lit
    b.queue_redraw()

func _ready():
    plain.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
    serif.font_names=PackedStringArray(["SimSun","STSong","Noto Serif CJK SC"])
    serif.font_weight=680
    var shade=Gradient.new()
    shade.colors=PackedColorArray([Color("04070ba0"),Color("04070b00"),Color("04070b00"),Color("04060bb0")])
    shade.offsets=PackedFloat32Array([0,.20,.68,1])
    var sh=GradientTexture2D.new()
    sh.gradient=shade
    sh.fill_from=Vector2(0,0)
    sh.fill_to=Vector2(0,1)
    var fade=TextureRect.new()
    fade.texture=sh
    fade.mouse_filter=Control.MOUSE_FILTER_IGNORE
    mount(self,fade,0,0,1920,1080)
    header=pane(self,44,36,330,70,plate("05080cc0","d3b58164",15))
    var logo=TextureRect.new()
    logo.texture=load("res://assets/stage/icon.svg")
    logo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    logo.mouse_filter=Control.MOUSE_FILTER_IGNORE
    mount(header,logo,10,10,50,50)
    title=txt(header,"谁是卧底",70,0,134,70,32,GOLD,true)
    round_lab=txt(header,"假面之夜",212,0,109,70,21,MUTED)
    mode_badge=pane(self,44,117,144,42,plate("030608d4","c6ab7650",11))
    mark=txt(mode_badge,"实战",0,0,144,42,20,GOLD)
    toolbar=pane(self,0,36,468,70)
    var tools=[["book","规则","book"],["replay","重播最近一局","replay"],["folder","打开录像目录","folder"],["director","独立导播台  F7","director"],["view","切换全景与自动运镜  V","view"],["speaker","声音  M","audio"],["unlock","看牌锁  L","lock"],["record","下一局自动录像  F9","record"],["setting","对局设置","setting"],["pause","暂停或继续  空格","pause"],["exit","结束本局  Esc","exit"]]
    for t in tools: icon(toolbar,t[0],t[1],0,3,t[2])
    for i in 6:
        var b=pane(self,0,0,132,43,plate("070b10c5","edcb874e",21))
        b.mouse_filter=Control.MOUSE_FILTER_IGNORE
        number_chip(b,i+1,4,3,37,true)
        txt(b,NAMES[i],48,0,76,43,21)
        badges.append(b)
        var v=pane(self,0,0,128,51,plate("06090fea","ffdfa6ab",12))
        v.mouse_filter=Control.MOUSE_FILTER_IGNORE
        var label=txt(v,"",0,0,128,51,24,GOLD)
        vote_tags.append(label)
        v.hide()
    menu=mount(self,Control.new(),0,0,1920,1080)
    menu.mouse_filter=Control.MOUSE_FILTER_IGNORE
    join_button=btn(menu,"",632,907,330,80,"join")
    start_text=btn(menu,"开    局",980,907,308,80,"start",true)
    info=txt(menu,"正在连接对局服务…",480,994,960,49,21,MUTED)
    caption=pane(self,297,847,1326,166,plate("000000ab","e7c68a33",26))
    actor=txt(caption,"",46,13,1234,50,27,GOLD)
    quote=txt(caption,"",28,61,1270,85,47,IVORY)
    for i in 5:
        var bar=ColorRect.new()
        bar.color=GOLD
        bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
        mount(caption,bar,30+i*7,32,4,16)
        bars.append(bar)
    caption.hide()
    summary=pane(self,415,731,1090,189,plate("000000bc","f2d49e42",24))
    ticker=txt(summary,"",20,15,1050,82,51,GOLD,true)
    prompt=txt(summary,"",18,99,1054,62,31,IVORY)
    summary.hide()
    tip=txt(self,"",310,950,1300,70,25,IVORY)
    tip.add_theme_constant_override("outline_size",6)
    tip.add_theme_color_override("font_outline_color",Color("000000b0"))
    tip.hide()
    _popups()
    notice=pane(self,540,135,840,65,plate("020407ed","d2b8876a",15))
    floating=txt(notice,"",10,0,820,65,24,IVORY)
    notice.hide()
    if portrait:
        fade.size=Vector2(1080,1920)
        shade.offsets=PackedFloat32Array([0,.29,.58,1])
        header.position=Vector2(46,96)
        mode_badge.position=Vector2(46,178)
        toolbar.position.y=96
        menu.size=fade.size
        join_button.position=Vector2(110,1430)
        join_button.size=Vector2(440,110)
        join_button.add_theme_font_size_override("font_size",32)
        start_text.position=Vector2(570,1430)
        start_text.size=Vector2(400,110)
        start_text.add_theme_font_size_override("font_size",35)
        info.position=Vector2(60,1560)
        info.add_theme_font_size_override("font_size",26)
        caption.position=Vector2(64,1290)
        caption.size=Vector2(920,270)
        actor.position=Vector2(72,23)
        actor.size=Vector2(776,53)
        actor.add_theme_font_size_override("font_size",32)
        quote.position=Vector2(35,82)
        quote.size=Vector2(850,157)
        quote.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
        summary.position=Vector2(64,1335)
        summary.size=Vector2(928,206)
        ticker.size.x=888
        ticker.add_theme_font_size_override("font_size",59)
        prompt.size.x=892
        prompt.position.y=107
        prompt.add_theme_font_size_override("font_size",34)
        tip.position=Vector2(40,1550)
        tip.size.x=985
        tip.add_theme_font_size_override("font_size",30)
        cover.size=fade.size
        rules.position=Vector2(60,562)
        rules.scale=Vector2.ONE*1.12
        notice.position=Vector2(120,274)
    layout()

func _popups():
    cover=ColorRect.new()
    cover.color=Color("02050985")
    mount(self,cover,0,0,1920,1080)
    cover.gui_input.connect(func(e):
        if e is InputEventMouseButton and e.pressed: command.emit("close"))

    settings=pane(self,0,0,884,580,plate("070b10f7","e4c4889d",24))
    txt(settings,"对 局 设 置",48,18,390,62,36,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
    format_note=txt(settings,"",302,20,462,60,21,MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
    icon(settings,"close","关闭",795,17,"close")
    _rule(settings,90)
    _field("选手",113)
    mode_row=btn(settings,"",194,113,642,60,"mode")
    _field("出题",191)
    txt(settings,"DeepSeek  ·  每局新词",194,191,269,60,22,MINT)
    txt(settings,"场次",488,191,100,60,24,MUTED)
    desk=btn(settings,"",602,191,234,60,"loop")
    desk.tooltip_text="切换场次    单局 → 三局制 → 连播"
    _field("首轮质疑",269)
    question_buttons=_segments(settings,269,["1 人","2 人","全员"],_choose_questions)
    question_note=txt(settings,"",194,337,644,43,22,MUTED,false,HORIZONTAL_ALIGNMENT_LEFT)
    distribution=mount(settings,Control.new(),0,390,884,262)
    _rule(distribution,4)
    txt(distribution,"模型分配",48,25,140,60,24,MUTED,false,HORIZONTAL_ALIGNMENT_LEFT)
    assignment_buttons=_segments(distribution,25,["奇偶席","按身份"],_choose_assignment)
    for i in 3:
        var x=48+i*267
        var option=btn(distribution,"",x,103,254,100,"")
        option.pressed.connect(_swap_model.bind(i))
        txt(option,ROLES[i],0,7,254,36,21,ROLE_COLORS[i])
        var name_label=txt(option,"",0,42,254,48,24,IVORY)
        role_buttons.append(option)
        role_names.append(name_label)
    for i in 2:
        var x=48+i*401
        var group=pane(distribution,x,103,387,100,plate("0e131aeb","dbc6a03c",13))
        txt(group,"1  ·  3  ·  5  号" if i==0 else "2  ·  4  ·  6  号",0,7,387,36,21,GOLD)
        odd_even.append(txt(group,"",0,42,387,48,24,IVORY))
    distribution_note=txt(distribution,"",38,211,808,42,21,MUTED)
    footer=mount(settings,Control.new(),0,390,884,149)
    _rule(footer,4)
    keys_note=txt(footer,"",48,23,402,43,20,MUTED,false,HORIZONTAL_ALIGNMENT_LEFT)
    txt(footer,"在项目目录双击「设置模型.cmd」",421,23,415,43,20,GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
    model_note=txt(footer,"",48,70,788,46,21,MUTED,false,HORIZONTAL_ALIGNMENT_LEFT)
    rules=pane(self,531,185,858,710,plate("070b10f5","d9bf876d",24))
    txt(rules,"六 席 · 白 板 局",50,28,470,64,36,GOLD,true,HORIZONTAL_ALIGNMENT_LEFT)
    icon(rules,"close","关闭",773,25,"close2")
    var rows=[
        "4 名平民同词，1 名卧底拿相似词，1 名白板没词。",
        "只有白板知道自己的身份。拿到词的人不能说原词。",
        "首轮每人可问任一其他人一次，同一人可被多人点名。",
        "首轮也可改成 1 人或 2 人提问。第二轮起，描述完直接投票。",
        "每人一票，最高票出局。平票答辩复投，再平抽签。",
        "白板出局可猜一次，猜中平民词直接获胜。",
        "最多三轮。平民要投出卧底和白板，第三轮后仍在场的潜伏者赢。",
        "三局制会打满三局，连播会持续开局，按 Esc 可停止。"
    ]
    for i in rows.size():
        txt(rules,"%02d"%(i+1),42,105+i*64,54,56,22,GOLD)
        txt(rules,rows[i],113,105+i*64,704,56,22,IVORY,false,HORIZONTAL_ALIGNMENT_LEFT)
    txt(rules,"1–6 看牌   ·   V 全景   ·   L 锁牌   ·   F7 导播   ·   F8 净屏   ·   F9 录像",30,623,798,51,20,MUTED)
    close_all()

func _field(title_text,y):
    txt(settings,title_text,48,y,140,60,24,MUTED,false,HORIZONTAL_ALIGNMENT_LEFT)

func _rule(container,y):
    var line=ColorRect.new()
    line.color=Color("dfbf8450")
    line.mouse_filter=Control.MOUSE_FILTER_IGNORE
    mount(container,line,48,y,788,1)

func _segments(container,y,choices,select):
    var buttons=[]
    var stride=654./choices.size()
    for i in choices.size():
        var b=btn(container,choices[i],194+stride*i,y,stride-12,60,"")
        b.toggle_mode=true
        b.add_theme_stylebox_override("pressed",plate("e8c996","ffdea3",12))
        b.add_theme_stylebox_override("hover_pressed",plate("f3daa9","ffedc2",12))
        b.add_theme_stylebox_override("disabled",plate("070a10e3","ac9e882f",12))
        b.add_theme_color_override("font_pressed_color",Color("241b13"))
        b.add_theme_color_override("font_hover_pressed_color",Color("241b13"))
        b.add_theme_color_override("font_disabled_color",Color("716d65"))
        b.pressed.connect(select.bind(i))
        buttons.append(b)
    return buttons

func cycle_format():
    if loop:
        loop=false
    elif series:
        series=false
        loop=true
    else:
        series=true

func _choose_questions(i):
    questions=QUESTION_COUNTS[i]
    layout()

func _choose_assignment(i):
    if mode==3: by_role=i==1
    layout()

func _swap_model(i):
    if mode!=3 or not by_role: return
    var key=ROLE_KEYS[i]
    var choices=["deepseek","openai","split"] if i==0 else ["deepseek","openai"]
    role_map[key]=choices[(choices.find(role_map[key])+1)%choices.size()]
    layout()

func _layout_settings():
    var mixed=mode==3
    var height=798 if mixed else 536
    var zoom=1.10 if portrait else 1.
    settings.scale=Vector2.ONE*zoom
    settings.size.y=height
    settings.position=(Vector2(540,960) if portrait else Vector2(960,540))-settings.size*zoom*.5
    distribution.visible=mixed
    footer.position.y=652 if mixed else 390
    var question_index=QUESTION_COUNTS.find(questions)
    for i in question_buttons.size():
        question_buttons[i].set_pressed_no_signal(i==question_index)
    question_note.text=[
        "随机抽一人点名提问。",
        "随机抽两人依次点名提问。",
        "每人轮流点名提问一次。"
    ][question_index]+"第二轮起，描述完直接投票。"
    if mixed:
        for i in 2:
            assignment_buttons[i].set_pressed_no_signal(i==int(by_role))
            odd_even[i].get_parent().visible=not by_role
            odd_even[i].text="DeepSeek" if bool(i)!=reversed_seats else "OpenAI"
        for i in 3:
            role_buttons[i].visible=by_role
            var provider=role_map[ROLE_KEYS[i]]
            role_names[i].text="‹  "+{"deepseek":"DeepSeek","openai":"OpenAI","split":"各 2 席"}[provider]+"  ›"
        distribution_note.text="点击身份卡切换模型。入座随机，结算再公开各席模型。" if by_role else "身份随机分配。关闭设置后按 F7，可对调奇偶席。"
        if by_role and role_map.civil=="split":
            distribution_note.text="平民由 OpenAI 和 DeepSeek 各占两席。真人入局会接替随机身份的 1 号。"
    var available=[]
    for id in ["openai","deepseek"]:
        if providers.has(id): available.append("OpenAI" if id=="openai" else "DeepSeek")
    keys_note.text=service_note if service_note!="" else ("已配置    "+"  ·  ".join(available) if available else "请在「设置模型」中配置 DeepSeek")
    keys_note.add_theme_color_override("font_color",MINT if available else MUTED)
    var voice_status="云端配音按量计费" if speech_ready else "仅已缓存的台词有配音"
    if local_voice: voice_status="六席配音已就绪"
    model_note.text="在线调用模型可能产生费用。  "+voice_status

# Only the public result supplies the role list and the per-seat model IDs.
func show_cast(roles,models,efforts=[]):
    hide_cast()
    if roles.size()!=6 or models.size()!=6: return
    var displayed=[]
    var titles=[]
    for role in ROLES:
        var seat=roles.find(role)
        if seat<0: return
        var nums=[]
        var same=true
        for n in 6:
            if roles[n]!=role: continue
            if models[n]!=models[seat]: same=false
            nums.append(str(n+1))
        if not same:
            # Group the actual seats, including split civilians and the human seat.
            displayed.clear()
            titles.clear()
            var groups={}
            for idx in 6:
                var key=_cast_model(models,efforts,idx)
                if not groups.has(key): groups[key]=[]
                groups[key].append(str(idx+1))
            for key in groups:
                titles.append("、".join(groups[key])+" 号")
                displayed.append(key)
            if titles.size()<3:
                titles.append("本局分配")
                displayed.append("按席揭晓")
            break
        titles.append(role+"   "+"、".join(nums)+" 号")
        displayed.append(_cast_model(models,efforts,seat))
    if not cast_panel:
        var w=960 if portrait else 1008
        var h=146 if portrait else 114
        cast_panel=pane(self,60 if portrait else 399,294 if portrait else 32,w,h,plate("05080ee8","ddbb78a0",18))
        cast_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
        var slot=w/3.
        for i in 3:
            if i>0:
                var divider=ColorRect.new()
                divider.color=Color("dfbf8450")
                divider.mouse_filter=Control.MOUSE_FILTER_IGNORE
                mount(cast_panel,divider,i*slot,21,1,h-42)
            cast_titles.append(txt(cast_panel,"",i*slot,6,slot,h*.40,27 if portrait else 24,ROLE_COLORS[i]))
            var item=txt(cast_panel,"",i*slot+12,h*.44,slot-24,h*.48,28,IVORY)
            item.clip_text=true
            item.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
            cast_names.append(item)
    for i in 3:
        cast_titles[i].text=titles[i]
        var label=cast_names[i]
        var px=32 if portrait else 29
        while px>19 and plain.get_string_size(displayed[i],HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>label.size.x-3:
            px-=1
        label.add_theme_font_size_override("font_size",px)
        label.text=displayed[i]
    cast_panel.show()

func _cast_model(models,efforts,idx):
    var model=str(models[idx])
    if model=="human": return "真人 · 招财猫"
    if model=="gpt-6.3-astra": model="GPT-6.3 Astra"
    elif model=="deepseek-flash": model="DeepSeek Flash"
    var effort={"medium":"中","high":"高","low":"低","xhigh":"极高","max":"最高"}.get(efforts[idx],"") if efforts.size()==6 else ""
    return model+("  ·  推理"+effort if effort!="" else "")

func hide_cast():
    if cast_panel:
        cast_panel.hide()
        for label in cast_names: label.text=""

func close_all():
    cover.hide()
    menu.visible=not is_playing
    settings.hide()
    rules.hide()
func mode_ready():
    if checking or service_note!="" or not providers.has("deepseek"): return false
    if mode==1: return true
    if mode==3 and by_role and not role_map.values().has("openai") and role_map.civil!="split": return true
    return providers.has("openai")

func layout():
    var keys=["director","view","audio","lock","record","pause","exit"] if is_playing else ["book","replay","folder","director","audio","lock","record","setting"]
    if human_live: keys.erase("lock")
    icons.director.tooltip_text="回到发言框  F7" if human_live else "独立导播台  F7"
    if portrait:
        caption.position.y=1210 if human_live else 1290
        summary.position.y=1250 if human_live else 1335
        tip.position.y=1400 if human_live else 1550
    else:
        caption.position.y=655 if human_live else 847
        summary.position.y=630 if human_live else 731
        tip.position.y=752 if human_live else 950
    for k in icons:
        if k in ["close","close2"]: continue
        icons[k].visible=k in keys
        icons[k].position.x=6+keys.find(k)*64
    toolbar.size.x=12+64*keys.size()
    toolbar.position.x=(1034 if portrait else 1876)-toolbar.size.x
    toolbar.visible=not auto_clean
    mode_badge.visible=is_playing
    menu.visible=not is_playing and not cover.visible
    mark_icon("audio","speaker" if voices else "mute")
    mark_icon("lock","lock" if locked else "unlock",locked)
    mark_icon("record","record",arm)
    mark_icon("view","view",wide_only)
    mode_row.text="‹      "+CHOICES[mode]+"      ›"
    var format_name="连播" if loop else ("三局制" if series else "单局")
    desk.text="‹    "+format_name+"    ›"
    format_note.text="点场次可切换单局、三局制或连播"
    if series: format_note.text="三局制   ·   打完三局后自动停止"
    elif loop: format_note.text="连续开局   ·   按 Esc 可停止"
    _layout_settings()
    var ask_label="首轮全员质疑" if str(questions)=="all" else "首轮 "+str(questions)+" 人质疑"
    var line=[CHOICES[mode],"DeepSeek 实时出词",ask_label,format_name]
    if mode==3: line.append("按身份" if by_role else "1 号 "+("DeepSeek" if reversed_seats else "OpenAI"))
    if not speech_ready: line.append("配音未连接")
    if arm: line.append("录制")
    start_text.disabled=launching or not mode_ready()
    join_button.disabled=launching or checking
    join_button.text="‹   1 号招财猫 · 已入座   ›" if human else "‹   观战 · 点击入局   ›"
    join_button.add_theme_color_override("font_color",MINT if human else IVORY)
    join_button.tooltip_text="你接替 1 号，随机抽牌，打字后由招财猫配音。点击切回全 AI 观战。" if human else "点击扮演 1 号招财猫，身份随机。"
    info.text="   ·   ".join(line)
    start_text.text="开始录制" if arm else ("开始三局" if series else "开    局")
    if checking:
        info.text="正在连接对局服务…"
    elif launching:
        info.text="正在准备对局…"
    elif service_note!="":
        info.text=service_note
    elif not mode_ready():
        var missing="DeepSeek" if not providers.has("deepseek") else "OpenAI"
        info.text=missing+" 未就绪   ·   请检查模型设置并重启服务"

func _split_phrase(line:String,px:int):
    if plain.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x<=815: return line
    var best=INF
    var choice=0
    for i in range(2,line.length()-1):
        if "，。！？、…：；”’）".contains(line[i]): continue
        var a=plain.get_string_size(line.left(i),HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
        var b=plain.get_string_size(line.substr(i),HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
        if maxf(a,b)>823: continue
        var score=absf(a-b)
        if "，、。！？…".contains(line[i-1]): score-=305.
        if score<best:
            best=score
            choice=i
    return line.left(choice)+"\n"+line.substr(choice) if choice else ""

func show_line(who:String,text:String):
    summary.hide()
    actor.text=who
    var px=56 if portrait else 47
    if portrait:
        var display=_split_phrase(text,px)
        while display.is_empty() and px>27:
            px-=1
            display=_split_phrase(text,px)
        quote.text=text if display.is_empty() else display
    else:
        while plain.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>1235 and px>26: px-=1
        quote.text=text
    var pt=32 if portrait else 27
    while plain.get_string_size(who,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>(775 if portrait else 1140) and pt>17: pt-=1
    actor.add_theme_font_size_override("font_size",pt)
    actor.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
    quote.add_theme_font_size_override("font_size",px)
    caption.show()

func show_beat(name_:String,s:String):
    caption.hide()
    ticker.text=name_
    prompt.text=s
    if portrait:
        var px=34
        while plain.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>870 and px>23: px-=1
        prompt.add_theme_font_size_override("font_size",px)
    summary.show()
func toast(s:String,duration=2.2):
    floating.text=s
    hide_timer=duration
    notice.show()
func _process(dt):
    time+=dt
    if hide_timer>0:
        hide_timer-=dt
        if hide_timer<=0: notice.hide()
    if caption.visible:
        for i in bars.size():
            bars[i].size.y=5+intensity*(7+abs(sin(time*10+i*4))*17)
            bars[i].position.y=(50 if portrait else 38)-bars[i].size.y*.5

