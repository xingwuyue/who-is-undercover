extends Control
var identity
var status_seats=[]
var choice_marks=[]
var out=[]
signal answer(body)
const TITLES={"say":"描述你的词","ask":"选择一人质疑","reply":"回应质疑","vote":"投出一票","defend":"平票答辩","guess":"白板猜词"}
const ACTIONS={"say":"发言","ask":"提问","reply":"回应","vote":"确认投票","defend":"答辩","guess":"猜词"}
var ui
var card
var heading
var hint
var entry
var send
var history
var notice
var choices=[]
var pending={}
var selected=0
var sending=false
var last_turn=""

func setup(hud):
    ui=hud
    visible=false
    var tall=ui.portrait
    z_index=10
    var w=1080 if tall else 1920
    var h=424 if tall else 240
    position=Vector2(0,1496 if tall else 840)
    size=Vector2(w,h)
    var fade=GradientTexture2D.new()
    fade.gradient=Gradient.new()
    fade.gradient.offsets=PackedFloat32Array([0,.14,.34,.65,1])
    fade.gradient.colors=PackedColorArray([Color("00000000"),Color("00000028"),Color("000000a1"),Color("000000cb"),Color("000000ea")])
    fade.fill_to=Vector2(0,1)
    fade.height=512
    var veil=ui.mount(self,TextureRect.new(),0,-104,w,h+104)
    veil.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    veil.texture=fade
    veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var p=ui.mount(self,Control.new(),0,0,w,h)
    var top=ui.mount(p,Control.new(),24,16,292,160 if tall else 206)
    ui.number_chip(top,1,54,5,40,true)
    ui.txt(top,"招财猫",102,4,104,42,24,ui.GOLD)
    identity=ui.txt(top,"",0,45 if tall else 56,292,40,20,ui.MUTED)
    card=ui.txt(top,"",0,84 if tall else 98,292,69,47,ui.IVORY,true)
    for x in ([319] if tall else [319,982]):
        var rule=ui.mount(p,ColorRect.new(),x,35,1,119 if tall else 167)
        rule.color=Color("edcf9644")
    history=ui.mount(p,RichTextLabel.new(),352,29,690 if tall else 603,140 if tall else 175)
    history.add_theme_font_override("normal_font",ui.plain)
    history.add_theme_font_size_override("normal_font_size",22)
    history.add_theme_color_override("default_color",ui.IVORY)
    history.scroll_following=true
    history.selection_enabled=true
    var width=1032 if tall else 884
    var actions=ui.mount(p,Control.new(),24 if tall else 1012,184 if tall else 0,width,240)
    for i in 6:
        var cell=ui.mount(actions,Control.new(),i*width/6.0,80,width/6.0,107)
        ui.number_chip(cell,i+1,(cell.size.x-48)/2,0,48,i==0)
        ui.txt(cell,ui.NAMES[i],0,52,cell.size.x,40,21,ui.IVORY)
        status_seats.append(cell)
    heading=ui.txt(actions,"",0,9,300,45,26,ui.GOLD,false,HORIZONTAL_ALIGNMENT_LEFT)
    hint=ui.txt(actions,"",290,10,width-290,44,20,ui.MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
    var span=(width+12)/5.0
    for i in 5:
        var b=ui.btn(actions,"",span*i,65,span-12,52,"")
        choice_marks.append(ui.number_chip(b,i+2,12,7,38,false))
        b.add_theme_font_size_override("font_size",22)
        b.pressed.connect(choose.bind(i))
        choices.append(b)
    entry=ui.mount(actions,LineEdit.new(),0,129,width-174,58)
    entry.add_theme_font_override("font",ui.plain)
    entry.add_theme_font_size_override("font_size",24)
    var field=ui.plate("00000073","cbb48577",14)
    field.content_margin_left=14
    field.content_margin_right=14
    entry.add_theme_stylebox_override("normal",field)
    entry.add_theme_stylebox_override("focus",ui.plate("00000000","9bdfc2",10))
    entry.text_submitted.connect(func(_s): submit())
    send=ui.btn(actions,"",width-158,129,158,58,"",true)
    send.pressed.connect(submit)
    notice=ui.txt(actions,"",0,192,width,40,19,ui.MINT,false,HORIZONTAL_ALIGNMENT_LEFT)
    reset()

func reset():
    hide()
    identity.text="我的词牌"
    card.text="等待发牌"
    out.clear()
    last_turn=""
    history.clear()
    rest()

func deal(word):
    var blank=word=="白板"
    identity.text="白板" if blank else "我的词牌"
    card.text="无词牌" if blank else word
    card.add_theme_font_size_override("font_size",43 if word.length()==6 else 49)

func rest(status="在场席位"):
    pending={}
    selected=0
    sending=false
    heading.text=status
    hint.text=""
    entry.clear()
    entry.hide()
    send.hide()
    for b in choices: b.hide()
    if entry.has_focus(): entry.release_focus()
    for i in 6:
        status_seats[i].show()
        status_seats[i].modulate.a=.28 if out.has(i+1) else 1.
    notice.text=""

func reveal():
    show()
    if entry.visible: entry.grab_focus()

func request_turn(data,revote):
    if data.turn==last_turn: return
    last_turn=data.turn
    pending=data
    for cell in status_seats: cell.hide()
    var task=data.task
    var title_text=TITLES[task]
    hint.text="别说原词"
    match task:
        "ask": hint.text="选人后输入问题"
        "reply": hint.text="回应 %d 号 · %s"%[data.askedBy,ui.NAMES[int(data.askedBy)-1]]
        "vote":
            if revote: title_text="平票复投"
            hint.text="仅限平票席" if revote else "选一人"
        "defend": hint.text="补充一条线索"
        "guess": hint.text="仅一次机会"
    heading.text="%02d    /    %s"%[data.round,title_text]
    send.text=ACTIONS[task]
    send.disabled=false
    send.show()
    entry.visible=task!="vote"
    entry.editable=true
    entry.placeholder_text="输入 2 至 6 个汉字" if task=="guess" else "输入发言 · 最多 28 字"
    var seats=data.get("candidates",[])
    for i in seats.size():
        var n=int(seats[i])
        choices[i].text="      "+ui.NAMES[n-1]
        choice_marks[i].text="%02d"%n
        choices[i].add_theme_stylebox_override("normal",ui.plate("0000005c","ffffff4d",25))
        choices[i].add_theme_color_override("font_color",ui.IVORY)
        choices[i].show()
    notice.text="" if task=="vote" else ("↵  发送" if ui.voices and ui.speech_ready else "配音未连接")
    reveal()

func choose(i):
    if sending or pending.is_empty(): return
    selected=int(pending.candidates[i])
    for j in choices.size():
        choices[j].add_theme_color_override("font_color",ui.MINT if i==j else ui.IVORY)
        choices[j].add_theme_stylebox_override("normal",ui.plate("235046a9","9bdfc2",25) if i==j else ui.plate("0000005c","ffffff4d",25))
    notice.text=""
    if entry.visible: entry.grab_focus()

func submit():
    if sending or pending.is_empty(): return
    if pending.has("candidates") and not selected:
        notice.text="请先选择一名玩家"
        return
    if entry.visible and entry.text.strip_edges().is_empty():
        notice.text="请先输入内容"
        return
    sending=true
    send.disabled=true
    entry.editable=false
    notice.text="正在提交…"
    answer.emit({"turn":pending.turn,"target":selected,"text":entry.text.strip_edges()})

func result(error):
    if error=="":
        rest()
    else:
        sending=false
        send.disabled=false
        entry.editable=true
        notice.text=error
        if entry.visible: entry.grab_focus()

func log_event(e):
    var line=""
    match e.type:
        "round": line="— 第 %d 轮 —"%e.round
        "say","reply","ask","guess":
            history.push_color(ui.GOLD if e.seat==1 else ui.MINT)
            history.add_text("%02d   "%e.seat)
            history.pop()
            line=e.text
        "vote":
            var votes=[]
            for v in e.votes: votes.append("%d→%d"%[v.seat,v.target])
            line="投票    "+"   ".join(votes)
        "out":
            out.append(int(e.seat))
            status_seats[int(e.seat)-1].modulate.a=.28
            history.push_color(ui.CORAL)
            history.add_text("%02d   %s · 出局"%[e.seat,e.role]+"\n")
            history.pop()
            if e.seat==1 and e.role!="白板": rest("你已出局，继续观战")
    if line!="": history.add_text(line+"\n")


