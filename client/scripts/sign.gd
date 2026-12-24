extends Button
# Monoline controls. All hit regions remain 64x64 even on the small marks.
var symbol:String=""
var lit:bool=false
var danger:bool=false
func init(s:String,tip:String):
    symbol=s
    tooltip_text=tip
    focus_mode=Control.FOCUS_NONE
    mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    flat=true
    for n in ["normal","hover","pressed","focus","disabled"]: add_theme_stylebox_override(n,StyleBoxEmpty.new())
    mouse_entered.connect(queue_redraw)
    mouse_exited.connect(queue_redraw)
    return self
func line(p:Array,c,w=2.35):
    draw_polyline(PackedVector2Array(p),c,w,true)
func poly(p:Array,c):
    draw_colored_polygon(PackedVector2Array(p),c)
func _draw():
    var c=Color("efce8c") if lit else Color("e8e4d9")
    if disabled: c.a=.3
    if danger: c=Color("fa795f")
    draw_set_transform(size*.5)
    if is_hovered(): draw_circle(Vector2.ZERO,24,Color(1,.9,.7,.13),true,-1,true)
    match symbol:
        'pause':
            for x in [-6,6]: draw_line(Vector2(x,-11),Vector2(x,11),c,4,true)
        'play': poly([Vector2(-7,-12),Vector2(11,0),Vector2(-7,12)],c)
        'exit': draw_rect(Rect2(-9,-9,18,18),c,false,2.5,true)
        'record':
            draw_arc(Vector2.ZERO,12,0,TAU,48,c,2.1,true)
            draw_circle(Vector2.ZERO,6.5,Color('f76959') if lit else c,true,-1,true)
        'speaker','mute':
            line([Vector2(-3,-11),Vector2(-10,-5),Vector2(-14,-5),Vector2(-14,5),Vector2(-10,5),Vector2(-3,11),Vector2(-3,-11)],c)
            if symbol=='speaker':
                for r in [8,14]: draw_arc(Vector2(-3,0),r,-.83,.83,22,c,2.4,true)
            else:
                for s in [-1,1]: line([Vector2(4,-5*s),Vector2(14,5*s)],c)
        'replay':
            draw_arc(Vector2.ZERO,11,-2.51,3.07,40,c,2.35,true)
            line([Vector2(-9,-14),Vector2(-9,-6),Vector2(-1,-6)],c)
        'book':
            line([Vector2(0,11),Vector2(-12,8),Vector2(-12,-10),Vector2(0,-7),Vector2(12,-10),Vector2(12,8),Vector2(0,11),Vector2(0,-7)],c)
        'close':
            for s in [-1,1]: line([Vector2(-9,-9*s),Vector2(9,9*s)],c)
        'lock','unlock':
            draw_rect(Rect2(-10,-2,20,14),c,false,2.35,true)
            draw_arc(Vector2(0,-3),7,PI,TAU if symbol=='lock' else 1.79*PI,24,c,2.35,true)
            draw_circle(Vector2(0,5),2,c,true,-1,true)
        'view':
            draw_rect(Rect2(-14,-9,28,18),c,false,2,true)
            draw_circle(Vector2.ZERO,5,c,false,2.2,true)
        'folder':
            line([Vector2(-13,10),Vector2(-13,-10),Vector2(-3,-10),Vector2(1,-6),Vector2(13,-6),Vector2(13,10),Vector2(-13,10)],c)
        'director':
            draw_rect(Rect2(-14,-11,28,19),c,false,2.2,true)
            draw_line(Vector2(0,8),Vector2(0,13),c,2.2,true)
            draw_line(Vector2(-8,13),Vector2(8,13),c,2.2,true)
            draw_circle(Vector2.ZERO+Vector2(0,-1),4,c,true,-1,true)
        'setting':
            for s in [-1,1]:
                draw_line(Vector2(-13,s*6),Vector2(13,s*6),c,2.3,true)
                draw_circle(Vector2(s*6,s*6),4,c,true,-1,true)
                draw_circle(Vector2(s*6,s*6),2,Color('161719'),true,-1,true)

