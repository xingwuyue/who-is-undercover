extends Control
# Fixed totals. Only public eliminations dim the pips.
var counts=[4,1,1]
var removed=[]
var ui

func setup(hud):
    ui=hud
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    size=Vector2(525,69)
    position=Vector2(274,183) if ui.portrait else Vector2(826,36)
    z_index=3
    hide()

func update_counts(total,out):
    counts=total
    removed=out
    queue_redraw()

func _draw():
    draw_style_box(ui.plate("0000009c","ecd3a03b",34),Rect2(Vector2.ZERO,size))
    for i in 3:
        var x=175*i
        var col=ui.ROLE_COLORS[i]
        var total=int(counts[i])
        var left=total-removed.count(ui.ROLES[i])
        if i: draw_line(Vector2(x,18),Vector2(x,51),Color("ffffff30"),1)
        if left==0: col.a=.48
        draw_set_transform(Vector2(x+36,34))
        match i:
            0:
                draw_polyline(PackedVector2Array([Vector2(0,-15),Vector2(13,-10),Vector2(11,5),Vector2(0,15),Vector2(-11,5),Vector2(-13,-10),Vector2(0,-15)]),col,2.4,true)
                draw_polyline(PackedVector2Array([Vector2(-6,0),Vector2(-1,5),Vector2(7,-5)]),col,2.5,true)
            1:
                draw_colored_polygon(PackedVector2Array([Vector2(-17,-9),Vector2(0,-5),Vector2(17,-9),Vector2(14,6),Vector2(8,11),Vector2(0,5),Vector2(-8,11),Vector2(-14,6)]),col)
                for side in [-1,1]:
                    draw_line(Vector2(side*5,2),Vector2(side*12,-1),Color("131014"),4,true)
            2:
                draw_rect(Rect2(-10,-14,20,28),col,false,2.3,true)
                draw_line(Vector2(-5,-8),Vector2(5,-8),col,2,true)
        draw_set_transform(Vector2.ZERO)
        draw_string(ui.plain,Vector2(x+61,42),ui.ROLES[i],HORIZONTAL_ALIGNMENT_LEFT,-1,24,col)
        draw_string(ui.plain,Vector2(x+126,43),str(total),HORIZONTAL_ALIGNMENT_LEFT,-1,29,col)
        for j in total:
            draw_circle(Vector2(x+64+10*j,54),2.6,col if j<left else Color("ffffff42"),true,-1,true)
