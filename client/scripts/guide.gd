extends Control
## The player perspective includes seat one's card during the opening.
const GOLD=Color("f2cd91")
const IVORY=Color("fff5de")
const DIM=Color("c6bfaf")
const FOIL=Color("d9ad6e")
const HAIR=Color("d5ae6b78")
const MINT=Color("9fddc1")
const ROSE=Color("ffac91")
const LABELS=["描述","质疑","投票","揭晓"]
const FULL_ROUTE=[0,1,2,3]
const DIRECT_ROUTE=[0,2,3]
var has_questions=true
var ui
var tall=false
var mode=""
var number=1
var step=0
var heading=""
var hint=""
var detail=""
var badge=""
var counter=""
var appeared=0.
var face
var serif
var styles={}
var last_clean=false
var obscured=false
var stop_motion=false
var results=[]
var match_no=0

func setup(hud):
    ui=hud
    tall=hud.portrait
    face=hud.plain
    serif=hud.serif
    size=Vector2(1080,1920) if tall else Vector2(1920,1080)
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    ui.add_child(self)
    hide()

func round_name(r):
    return "第"+"一二三四"[clampi(int(r),1,4)-1]+"轮"

func reset():
    mode=""
    obscured=false
    stop_motion=false
    hide()
    ui.header.show()
    ui.mode_badge.position=Vector2(46,178) if tall else Vector2(44,117)

func _arrange():
    if mode=="": return
    var plate=mode in ["title","roles","transition","scores"]
    visible=not obscured
    ui.header.visible=obscured or (plate and mode!="title")
    ui.mode_badge.position=Vector2(46,178) if tall else Vector2(44,117)
    if mode=="title" and not obscured:
        ui.mode_badge.position=Vector2(46,96) if tall else Vector2(44,36)
    elif not plate and not obscured and tall and ui.auto_clean:
        ui.mode_badge.position=Vector2(884,82)
    last_clean=ui.auto_clean
    queue_redraw()

func conceal(yes):
    obscured=yes
    _arrange()

func card(kind,r=1,index=0,main="",sub="",note=""):
    number=r
    step=index
    heading=main
    hint=sub
    detail=note
    counter=""
    badge=""
    appeared=0.
    mode=kind
    _arrange()

func track(r,index,what="",progress=""):
    number=r
    step=index
    mode="track"
    badge=what
    counter=progress
    appeared=1.
    _arrange()

func _process(dt):
    if mode=="": return
    if last_clean!=ui.auto_clean or (not obscured and mode=="track" and ui.header.visible):
        _arrange()
    if stop_motion or obscured or appeared>.58: return
    appeared+=dt
    queue_redraw()

func _text(s,x,y,w,pt,c=IVORY,classic=false):
    var f=serif if classic else face
    while pt>15 and f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>w-3: pt-=1
    var baseline=y+(f.get_ascent(pt)-f.get_descent(pt))*.5
    draw_string(f,Vector2(roundf(x-w*.5),roundf(baseline)),s,HORIZONTAL_ALIGNMENT_CENTER,w,pt,c)

func _panel(rect,bg,border,rad):
    var k=bg+border+str(rad)
    if not styles.has(k): styles[k]=ui.plate(bg,border,rad)
    draw_style_box(styles[k],rect)
func _line(x1,y1,x2,y2,c=HAIR,width=1.5):
    draw_line(Vector2(x1,y1),Vector2(x2,y2),c,width,true)
func _gem(x,y,r,c):
    draw_colored_polygon(PackedVector2Array([Vector2(x,y-r),Vector2(x+r,y),Vector2(x,y+r),Vector2(x-r,y)]),c)
func _ornament(x,y,gap,length):
    for s in [-1,1]:
        _line(x+s*gap,y,x+s*(gap+length),y,HAIR,1.4)
        _gem(x+s*(gap+6),y,4,FOIL)
        _gem(x+s*(gap+19),y,2.4,FOIL)

func _framed(w,h):
    _panel(Rect2(-w*.5,-h*.5,w,h),"000000c9","ddb57070",23)
    _panel(Rect2(-w*.5+7,-h*.5+7,w-14,h-14),"00000000","f5c98322",17)
    for s in [-1,1]:
        _gem(0,s*(h*.5-7),5.2,FOIL)
        _line(-47,s*(h*.5-7),47,s*(h*.5-7),FOIL,1.3)

func _title():
    var w=931 if tall else 1210
    var h=363 if tall else 307
    _framed(w,h)
    _ornament(0,-h*.30,133,w*.26)
    var title_text="游 戏 开 始" if not match_no else "三局制  ·  第 %d 局"%match_no
    _text(detail if ui.human_live else title_text,0,-h*.30,255,36 if tall else 30,GOLD)
    var pt=114 if tall else 111
    var line=heading if ui.human_live else "谁 是 卧 底"
    _text(line,0,6,w-64,pt,Color("633c19"),true)
    _text(line,0,2,w-64,pt,IVORY,true)
    _text(hint,0,h*.31,w-60,35 if tall else 32,GOLD)

func _fan(center:Vector2,slot,scale_factor:float):
    var total=4 if slot==0 else 1
    var tilt=clampf(appeared*3.,0.,1.)
    var color=["215345","8b3c30","e5d5b3"][slot]
    for j in total:
        var a=j-(total-1)*.5
        var offset=Vector2(a*29*tilt,abs(a)*4)*scale_factor
        draw_set_transform(center+offset,a*.15*tilt,Vector2.ONE*scale_factor)
        _panel(Rect2(-26,-34,52,72),color+"ff","f4d294ff",5)
        _panel(Rect2(-21,-29,42,62),"00000000","805c39aa" if slot==2 else "f8d695a5",3)
        if slot<2:
            _gem(0,1,13,GOLD)
            if slot==0:
                _gem(0,1,8,Color("124333"))
                _gem(0,1,3,IVORY)
            else:
                draw_circle(Vector2(0,1),6,Color("793022"),true,-1,true)
        else: _line(-9,1,9,1,Color("885c3e"),2.1)
        draw_set_transform(Vector2.ZERO)

func _roles(center:Vector2):
    var w=952 if tall else 1310
    var h=485 if tall else 392
    _framed(w,h)
    _ornament(0,-h*.37,176,w*.23)
    _text("六人怎么分牌？",0,-h*.37,335,43 if tall else 38,GOLD,true)
    var cell=(w-60.)/3.
    var cy=-h*.145
    for i in 3:
        var x=cell*(i-1)
        if i<2: _line(x+cell*.5,cy-40,x+cell*.5,h*.19,Color("d6b57950"))
        _text(["4 名平民","1 名卧底","1 名白板"][i],x,h*.055,cell-8,40 if tall else 35,[MINT,ROSE,IVORY][i])
        _text(["拿到同一个词","拿到相似的词","没拿到词"][i],x,h*.188,cell-10,32 if tall else 29,IVORY)
    _line(-w*.42,h*.282,w*.42,h*.282,HAIR)
    _text("拿到词的人并不知道自己是平民还是卧底。",0,h*.38,w-66,32 if tall else 29,GOLD)
    for i in 3:
        _fan(center+Vector2(cell*(i-1),cy),i,1.16 if tall else 1.)
    draw_set_transform(Vector2.ZERO)

func route_steps():
    return FULL_ROUTE if has_questions else DIRECT_ROUTE

func _route(y,width,pt):
    var steps=route_steps()
    var dx=float(width)/steps.size()
    for i in steps.size():
        var phase=steps[i]
        var pos=(i-(steps.size()-1)*.5)*dx
        if phase==step:
            _panel(Rect2(pos-dx*.4,y-pt*.87,dx*.80,pt*1.74),"f1cf96ff","ffe1afff",int(pt*.82))
        var c=Color("281c13") if phase==step else (GOLD if phase<step else DIM)
        _text(LABELS[phase],pos,y-1,dx*.75,pt,c)
        if i<steps.size()-1:
            var x=pos+dx*.5
            var a=pt*.19
            _line(x-a*.65,y-a,x+a*.45,y,FOIL,2.)
            _line(x+a*.45,y,x-a*.65,y+a,FOIL,2.)

func _transition():
    var w=942 if tall else 1240
    var h=366 if tall else 318
    _framed(w,h)
    _route(-h*.31,w*.72,33 if tall else 28)
    _text(heading,0,-h*.045,w-62,57 if tall else 54,GOLD,true)
    _text(hint,0,h*(.172 if detail!="" else .228),w-58,39 if tall else 35,IVORY)
    if detail!="":
        _text(detail,0,h*.342,w-62,33 if tall else 28,DIM)

func _track():
    var short_bar=tall and not ui.auto_clean
    var wide=492 if short_bar else (811 if tall else 734)
    var h=72 if tall else 69
    var x=46 if tall else 44
    var y=(66 if ui.auto_clean else 96) if tall else 36
    draw_set_transform(Vector2(x,y))
    _panel(Rect2(0,0,wide,h),"06090ee8","e8c38588",16)
    var n=163 if tall else 146
    _text(round_name(number),n*.5,h*.5,n-12,34 if tall else 30,GOLD,true)
    _line(n,15,n,h-15)
    if short_bar or badge!="":
        var s=badge if badge!="" else LABELS[step]
        _text(s+("  "+counter if not counter.is_empty() else ""),n+(wide-n)*.5,h*.5,wide-n-15,31 if tall else 28,IVORY)
    else:
        var steps=route_steps()
        var dx=(wide-n-14.)/steps.size()
        for i in steps.size():
            var p=n+7+dx*(i+.5)
            var lit=steps[i]==step
            var str_=LABELS[steps[i]]
            if lit and counter!="": str_+=" "+counter
            if lit: _panel(Rect2(p-dx*.46,9,dx*.92,h-18),"f4d29aff","ffdb9bff",11)
            _text(str_,p,h*.5-1,dx*.86,29 if tall else 26,Color("2a1e15") if lit else DIM)
            if i<steps.size()-1: _gem(p+dx*.5,h*.5,2.6,FOIL)
    draw_set_transform(Vector2.ZERO)

func _scores():
    var w=944 if tall else 1290
    var h=409 if tall else 355
    _framed(w,h)
    var final=results.size()==3
    _ornament(0,-h*.336,181,w*.23)
    _text("三 局 总 结" if final else "第 %d 局  ·  比分"%results.size(),0,-h*.336,354,43,GOLD,true)
    var names=["平民","卧底","白板"]
    var values=[0,0,0]
    for row in results:
        for i in 3:
            if names[i]==row.winner or (i>0 and row.winner=="潜伏者"): values[i]+=1
    var leaders=[]
    var stride=w*.296
    for i in 3:
        var x=(i-1)*stride
        if values[i]==values.max(): leaders.append(names[i])
        if i: _line(x-stride*.5,-h*.196,x-stride*.5,h*.145)
        _text(names[i],x,-h*.128,stride-20,35,[MINT,ROSE,IVORY][i])
        _text("%d 胜"%values[i],x,h*.068,stride-20,53,IVORY,true)
    var note="下一局重新发词，身份重新抽取。"
    if final: note="、".join(leaders)+("  ·  并列第一" if leaders.size()>1 else "  ·  总胜场第一")
    _line(-w*.414,h*.222,w*.414,h*.222)
    _text(note,0,h*.343,w-60,34,GOLD)

func _draw():
    if not is_instance_valid(ui): return
    if mode=="track":
        _track()
        return
    var y=(1299 if tall else 797) if mode=="title" else ((1308 if tall else 809) if mode=="roles" else (1434 if tall else 844))
    if mode=="scores": y=1325 if tall else 810
    if ui.human_live: y=1240 if tall else 615
    var u=1.-pow(1.-clampf(appeared/.35,0.,1.),3.)
    var center=Vector2(size.x*.5,y+19*(1.-u))
    draw_set_transform(center)
    match mode:
        "title": _title()
        "roles": _roles(center)
        "scores": _scores()
        "transition": _transition()
    draw_set_transform(Vector2.ZERO)

