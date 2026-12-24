extends "res://scripts/guide.gd"
## Public tally. Receive one committed vote at a time, never the pending list.
var stage
var received=[]
var departed={}
var voter=0
var chosen=0
var current=0
var total=0
var age=0.
var final_line=""
var final_note=""
var leaders=[]
var run_off=false
var active=false

func clear():
    active=false
    visible=false

func begin(theatre,retired,count,again):
    stage=theatre
    departed=retired.duplicate()
    voter=0
    chosen=0
    current=0
    total=count
    age=0.
    leaders=[]
    run_off=again
    final_line=""
    received=[[],[],[],[],[],[]]
    active=true
    visible=true
    queue_redraw()

func reveal(source,target):
    voter=source
    chosen=target
    current+=1
    received[target-1].append(source)
    age=0.
    queue_redraw()

func finish(draw=0):
    var high=0
    for list in received: high=maxi(high,list.size())
    for i in 6:
        if high==received[i].size(): leaders.append(i+1)
    var who=leaders[0]
    if leaders.size()==1:
        final_line="%02d  %s     ·     %d 票最高"%[who,ui.NAMES[who-1],high]
        var ids=[]
        for n in received[who-1]: ids.append("%02d"%n)
        final_note="投给"+ui.NAMES[who-1]+"的选手      "+"   ".join(ids)
    else:
        var ids=[]
        for n in leaders: ids.append("%02d"%n)
        final_line="   ".join(ids)+"    ·    各得 %d 票"%high
        final_note="最高票并列，进入答辩" if not draw else "再次平票，抽签选中 %02d 号 %s"%[draw,ui.NAMES[draw-1]]
    age=0.
    queue_redraw()

func refresh(dt,can_show):
    if not active: return
    visible=can_show
    age+=dt
    if visible: queue_redraw()

func _seat(i):
    var id=i+1
    var unit=received[i]
    var done=final_line!=""
    var high=leaders.has(id)
    var target=(chosen==id and not done) or high
    var casting=voter==id and not done
    var gone=departed.has(id)
    var width=151 if tall else 226
    var p=stage.camera.unproject_position(stage.seats[i]+Vector3(0.,[1.14,1.12,1.075,1.18,1.16,1.21][i],0.))
    var x=clampf(p.x,width*.5+24,size.x-width*.5-24)
    var y=p.y-15.
    if tall:
        x=125+i*166
        y-=25
    var top=70 if tall else 57
    var count=unit.size()
    var h=top+((84 if tall and count>3 else 46) if count else 0)
    y=maxf(y,h+(200 if tall else (168 if i==0 else 114)))
    var bg="080b11e6" if not gone else "0a0b11c6"
    var border="d4b581bc"
    if target:
        bg="491d18f7"
        border="ffb68cff"
    elif casting:
        bg="113a32fa"
        border="abe6c5ff"
    elif gone: border="998a7966"
    var paint=Color(border)
    var num=ROSE if target else (MINT if casting else GOLD)
    if gone: num=DIM
    var t=clampf(age/.35,0.,1.)
    if target: y-=sin(t*PI)*6.
    draw_set_transform(Vector2(roundf(x),roundf(y)))
    _panel(Rect2(-width*.5,-h,width,h),bg,border,14)
    draw_colored_polygon(PackedVector2Array([Vector2(-8.,1.),Vector2(0.,10.),Vector2(8.,1.)]),paint)
    var ty=-h+top*.5
    if not tall:
        _panel(Rect2(-width*.5+10,-h+9,50,39),"e0c08aff" if not casting else "a5e3bfff",border,9)
        _text("%02d"%id,-width*.5+35,ty,48,28,Color("281f18"))
        _text(ui.NAMES[i],-7,ty,91,27,DIM if gone else IVORY)
        _text("出局" if gone else ("%d票"%count if current else "—"),width*.5-36,ty,66,26,num)
    else:
        _text("%02d"%id,-36,ty-14,61,29,num)
        _text("出局" if gone else ("%d票"%count if current else "—"),30,ty-14,69,26,num)
        _text(ui.NAMES[i],0,ty+15,width-4,24,DIM if gone else IVORY)
    if count:
        _line(-width*.43,-h+top-2,width*.43,-h+top-2,Color("d3bb8955"))
        for j in count:
            var row=1 if tall and j>=3 else 0
            var cols=mini(3,count) if tall and row==0 else count-row*3
            var dx=(j-row*3-(cols-1)*.5)*41.
            var cy=-h+top+21+row*38
            var fresh=chosen==id and j==count-1 and not done
            var r=18.
            if fresh:
                r+=sin(t*PI)*3
                cy-=17*(1.-t)*(1.-t)
            draw_circle(Vector2(dx,cy),r,Color("f8d399") if fresh or high else Color("483730"),true,-1,true)
            draw_arc(Vector2(dx,cy),r,0,TAU,36,GOLD,1.,true)
            _text("%02d"%unit[j],dx,cy,34,22,Color("321f16") if fresh or high else IVORY)
    draw_set_transform(Vector2.ZERO)

func _draw():
    if not active: return
    for i in 6: _seat(i)
    if not current: return
    var w=914 if tall else 994
    var y=1415 if tall else 862
    if ui.human_live: y=1340 if tall else 715
    draw_set_transform(Vector2(size.x*.5,y))
    _framed(w,185)
    if not final_line.is_empty():
        _text(final_line,0,-24,w-45,49,GOLD,true)
        _text(final_note,0,42,w-42,32,IVORY)
    else:
        var x=w*.255
        _text("%02d  %s"%[voter,ui.NAMES[voter-1]],-x,-18,w*.4,47,MINT,true)
        _text("投 给",0,-18,w*.19,32,GOLD)
        _text("%02d  %s"%[chosen,ui.NAMES[chosen-1]],x,-18,w*.4,47,ROSE,true)
        _text(("复投" if run_off else "唱票")+"   %d / %d     ·     圆牌上的号码代表投票人"%[current,total],0,47,w-60,27,DIM)
    draw_set_transform(Vector2.ZERO)

