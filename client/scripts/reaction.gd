extends Node
## Second live camera on the same stage. It only renders during a question / answer.
var stage
var ui
var tall:bool
var aux=SubViewport.new()
var eye=Camera3D.new()
var layer=Control.new()
var picture=TextureRect.new()
var line=ColorRect.new()
var label
var badge
var left
var right
var position_base=Vector3.ZERO
var target_base=Vector3.ZERO
var elapsed=0.
var show_pair=false
var first=0
var second=0
var emphasis=0.

func setup(theatre,overlay):
    stage=theatre
    ui=overlay
    tall=stage.portrait
    aux.size=Vector2i(1080,1096) if tall else Vector2i(960,1080)
    aux.msaa_3d=Viewport.MSAA_2X
    aux.render_target_update_mode=SubViewport.UPDATE_DISABLED
    aux.world_3d=stage.get_world_3d()
    add_child(aux)
    aux.add_child(eye)
    eye.current=true
    eye.near=.045
    eye.far=45
    var attr=CameraAttributesPractical.new()
    attr.dof_blur_far_enabled=true
    attr.dof_blur_far_distance=2.77
    attr.dof_blur_far_transition=2.3
    attr.dof_blur_amount=.1
    eye.attributes=attr
    ui.add_child(layer)
    ui.move_child(layer,0)
    layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
    picture.texture=aux.get_texture()
    picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
    picture.size=Vector2(aux.size)
    layer.add_child(picture)
    line.mouse_filter=Control.MOUSE_FILTER_IGNORE
    line.color=Color("d7b378")
    layer.add_child(line)
    badge=ui.pane(layer,0,0,205,52,ui.plate("070809e3","e0bd82b0",24))
    badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
    label=ui.txt(badge,"",0,0,205,52,23,Color("f7ddad"))
    layer.hide()

func stop():
    if not show_pair: return
    stage.camera.h_offset=0.
    stage.camera.v_offset=0.
    if tall:
        ui.caption.position.y=1210 if ui.human_live else 1290
        ui.header.show()
        ui.mode_badge.position=Vector2(46,178)
    layer.hide()
    aux.render_target_update_mode=SubViewport.UPDATE_DISABLED
    show_pair=false

func start(who:int,other:int):
    elapsed=0
    show_pair=true
    first=who
    second=other
    emphasis=0.
    layer.modulate.a=1.
    shift(0.)
    layer.show()
    aux.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    var i=other-1
    var s=stage.seats[i]
    var a=stage.people[i].rotation.y*.88
    var facing=Vector3(sin(a),0,cos(a))
    var off=1 if who<other else -1
    var aim=.29 if other==6 else .227
    target_base=s+Vector3(0,aim if tall else .51,0)
    position_base=s+facing*(2.69 if tall else 2.58)+Vector3(0,.79,0)
    if tall:
        ui.header.hide()
        ui.mode_badge.position=Vector2(46,90)
        stage.lens=52.
        stage.camera.fov=stage.lens
        stage.camera.v_offset=-.455
        picture.position=Vector2(0,824)
        line.position=Vector2(0,822)
        line.size=Vector2(1080,4)
        eye.fov=35.5
        ui.caption.position.y=1210 if ui.human_live else 1400
        badge.position=Vector2(58,796)
    else:
        picture.position=Vector2(960 if off>0 else 0,0)
        line.position=Vector2(958,0)
        line.size=Vector2(4,1080)
        eye.fov=32.0
        stage.lens=31.5
        stage.camera.fov=stage.lens
        stage.camera.h_offset=.575*off
        badge.position=Vector2(1425 if off>0 else 288,769)
    label.text="%02d   %s"%[other,ui.NAMES[i]]
    _position()

func answer_badge():
    # Keep the two framings stable while the responder takes the floor.
    label.text="%02d   %s  ·  回应"%[second,ui.NAMES[second-1]]
    stage.view_pos+=(stage.view_pos-stage.aim_pos).normalized()*.105

func shift(u):
    emphasis=u
    line.color=Color("d7b378").lerp(Color("fff0b6"),u)
    label.add_theme_color_override("font_color",Color("f7ddad").lerp(Color("fff2d7"),u))

func _position():
    eye.position=position_base+(target_base-position_base).normalized()*.115*emphasis+Vector3(.022*sin(elapsed*1.25),.009*cos(elapsed),.035*cos(elapsed*.7))
    eye.look_at(target_base)

func _process(dt):
    if not show_pair or not stage.motion: return
    elapsed+=dt
    _position()

