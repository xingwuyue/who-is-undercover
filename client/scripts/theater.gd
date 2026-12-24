extends Node3D
# 舞台坐标以牌桌为地平线。六席均朝向开口，镜头位于 +Z。
const SEATS = [-70.0,-37.5,-11.6,11.6,37.5,70.0]
var people: Array = []
var heads: Array = []
var cards: Array = []
var seats: Array = []
var spots: Array = []
var muted: Array = []
var camera: Camera3D
var shot = 0
var talking = false
var listener = 0
var hovered = 0
var t = 0.0
var motion = true
var travelling=false
var lens = 35.0
var view_pos = Vector3(0,2.10,5.95)
var aim_pos = Vector3(0,0.08,-0.68)
var look = aim_pos
var base = Color("110f19")
var brass: StandardMaterial3D
var polished: StandardMaterial3D
var dark: StandardMaterial3D
var wood: StandardMaterial3D
var light: StandardMaterial3D
var library = {}
var portrait = false
var active_seat = 0
var intensity=0.0
var dealing=[]

func mat(hex:String, metal=0.0, rough=0.50, emission=0.0):
    var tag = hex+str(metal)+str(rough)+str(emission)
    if library.has(tag): return library[tag]
    var m = StandardMaterial3D.new()
    m.albedo_color = Color(hex)
    m.metallic = metal
    m.roughness = rough
    if emission>0:
        m.emission_enabled = true
        m.emission = Color(hex)
        m.emission_energy_multiplier = emission
    library[tag] = m
    return m

func obj(parent,mesh,material,pos:Vector3,shadows=true):
    var n = MeshInstance3D.new()
    n.mesh = mesh
    n.material_override = material
    n.position = pos
    if not shadows: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(n)
    return n

func box(parent,pos:Vector3,size:Vector3,m,shadow=true):
    var mesh = BoxMesh.new()
    mesh.size = size
    return obj(parent,mesh,m,pos,shadow)
func orb(parent,pos,r,m,stretch=Vector3.ONE):
    var mesh = SphereMesh.new()
    mesh.radius=r
    mesh.height=2*r
    mesh.radial_segments=32
    mesh.rings=16
    var n=obj(parent,mesh,m,pos,false)
    n.scale=stretch
    return n
func cyl(parent,pos,r,h,m,bottom=-1.0,segments=72):
    var mesh = CylinderMesh.new()
    mesh.top_radius=r
    mesh.bottom_radius=r if bottom<0 else bottom
    mesh.height=h
    mesh.radial_segments=segments
    return obj(parent,mesh,m,pos)
func ring(parent,pos,r,width,m,flat=1.0):
    var mesh = TorusMesh.new()
    mesh.inner_radius=r-width
    mesh.outer_radius=r+width
    mesh.rings=144
    mesh.ring_segments=14
    var n=obj(parent,mesh,m,pos,false)
    n.scale=Vector3(1,1,flat)
    return n

func surface(parent,pos:Vector3,size:Vector2,m):
    var mesh = PlaneMesh.new()
    mesh.size = size
    return obj(parent,mesh,m,pos,false)
func texmat(path:String,alpha=false,tint=Color.WHITE):
    var m = StandardMaterial3D.new()
    m.albedo_texture=load(path)
    m.albedo_color=tint
    m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    m.roughness=.44
    if alpha: m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    return m

func beam(pos:Vector3,target:Vector3,hex:String,energy:float,angle:float,reach:float,shadows=false):
    var n=SpotLight3D.new()
    n.light_color=Color(hex)
    n.light_energy=energy*.25
    n.spot_range=reach
    n.spot_angle=angle
    n.spot_angle_attenuation=1.4
    n.shadow_enabled=shadows
    n.shadow_bias=.021
    n.shadow_normal_bias=.8
    n.light_size=.12
    add_child(n)
    n.position=pos
    n.look_at(target)
    return n
func pin(pos:Vector3,hex,energy,reach):
    var n=OmniLight3D.new()
    n.light_energy=energy*.25
    n.light_color=Color(hex)
    n.omni_range=reach
    n.light_size=.3
    add_child(n)
    n.position=pos
    return n

func _ready():
    brass=mat("bb8649",.76,.38)
    polished=mat("fac780",.76,.2)
    dark=mat("11161b",.24,.32)
    wood=mat("47251d",.16,.26)
    light=mat("ffc678",0,.25,1.4)
    var env=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=base
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("c9d7f0")
    env.ambient_light_energy=.42
    env.tonemap_mode=Environment.TONE_MAPPER_ACES
    env.tonemap_exposure=.84
    env.tonemap_white=5.5
    env.ssao_enabled=true
    env.ssao_radius=.48
    env.ssao_intensity=2.4
    env.ssao_detail=.85
    env.glow_enabled=true
    env.glow_intensity=.22
    env.glow_bloom=.012
    env.glow_hdr_threshold=1.35
    var wo=WorldEnvironment.new()
    wo.environment=env
    add_child(wo)
    camera=Camera3D.new()
    camera.attributes=CameraAttributesPractical.new()
    camera.near=.045
    camera.far=45
    camera.current=true
    wide()
    look=aim_pos
    camera.fov=lens
    add_child(camera)
    camera.position=view_pos
    camera.look_at(look)
    _salon()
    _table()
    _cast()
    if portrait:
        for i in 6:
            var p=seats[i]
            p.x*=.649
            p.z*=1.60
            people[i].position=p
            people[i].rotation.y*=1.10
            seats[i]=p
            spots[i].position+=p-Vector3(sin(deg_to_rad(SEATS[i]))*3.25,0,-cos(deg_to_rad(SEATS[i]))*2.13)
            var card=cards[i]
            var v=card.position
            v.x*=.647
            v.z*=1.78
            card.position=v
            card.set_meta("home",v)

    beam(Vector3(-3.5,4.4,2.5),Vector3(-.6,.45,-1.25),"ffe1bc",14,44,12,true)
    beam(Vector3(3.8,3.2,2.0),Vector3(.45,.48,-1.32),"dceaff",11,41,12,true)
    beam(Vector3(.1,3.8,-3.4),Vector3(0,.36,-.95),"ffd28c",17,62,9,true)
    pin(Vector3(0,2.9,.8),"fff1d5",2.9,7)
    for s in [-1,1]:
        beam(Vector3(s*4.0,2.2,-2.1),Vector3(s*2.3,.56,-1.1),"95e8fb",6,48,5)
    var fill=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-30,24,0)
    fill.light_color=Color("fff1ed")
    fill.light_energy=.34
    add_child(fill)

func _salon():
    box(self,Vector3(0,-1.12,-1),Vector3(22,.15,18),mat("221818",.05,.35))
    var wall=mat("1a2329",.12,.52)
    box(self,Vector3(0,2,-5.86),Vector3(18,7,.15),wall)
    # Velvet panels with real pleats, a recessed shell and brass sunbursts
    var velvet=mat("691828",.09,.69)
    velvet.cull_mode=BaseMaterial3D.CULL_DISABLED
    var st=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in 540:
        var x=-9.0+i/30.0
        var pts=[]
        for u in [x,x+1.0/30.0]:
            for v in [-1.0,5.7]:
                pts.append(Vector3(u,v,-5.54+.121*sin(u*14)+.043*sin(u*28)+.16*cos(u*3.2)+v*.006))
        for k in [0,1,2,2,1,3]: st.add_vertex(pts[k])
    st.generate_normals()
    st.index()
    obj(self,st.commit(),velvet,Vector3.ZERO,false)
    for s in [-1,1]:
        box(self,Vector3(s*6.8,2,0),Vector3(.2,7,13),wall)
        for x in [1.78,4.38,6.3]:
            var p=Vector3(s*x,1.8,-4.95)
            cyl(self,p,.195,6,mat("22232a",.45,.31))
            for i in 12:
                var a=i*PI/6
                cyl(self,p+Vector3(.193*cos(a),0,.193*sin(a)),.013,6,brass,-1,8)
            for y in [-.32,-.21,2.4,2.48,2.56,3.7]:
                cyl(self,Vector3(p.x,y,p.z),.24,.048,polished)
            var lp=Vector3(s*(x+.43),1.60,-4.50)
            _lamp(lp)
        for z in [-3.2,-.75,1.7,4.15]:
            var x=s*6.33
            _lamp(Vector3(x,1.35,z))
            box(self,Vector3(x,1.7,z-.42),Vector3(.05,6,.04),brass)
            box(self,Vector3(x,1.7,z+.42),Vector3(.05,6,.04),brass)
        beam(Vector3(s*2.95,-.45,-4.2),Vector3(s*3.23,1.4,-5.5),"ff8140",8,38,6)
        beam(Vector3(s*5.4,-.4,-4.1),Vector3(s*5.45,1.4,-5.5),"eb5e29",5,43,6)
    var back=Vector3(0,1.35,-5.08)
    var disc=cyl(self,back,1.60,.09,mat("16262a",.34,.48))
    disc.rotation.x=PI*.5
    for radius in [1.62,1.56,1.44,.924,.86]:
        ring(self,back+Vector3(0,0,.10),radius,.015,polished).rotation.x=PI*.5
    for i in 64:
        var a=i*TAU/64
        var l=.44 if i%2==0 else .30
        box(self,back+Vector3(1.17*cos(a),1.17*sin(a),.1),Vector3(l,.018,.02),brass,false).rotation.z=a
    var inlay=texmat("res://assets/stage/inlay.svg",true,Color("ffda9a"))
    inlay.emission_enabled=true
    inlay.emission=Color("ffc573")
    inlay.emission_energy_multiplier=.44
    inlay.emission_texture=inlay.albedo_texture
    surface(self,back+Vector3(0,0,.12),Vector2.ONE*1.76,inlay).rotation.x=PI*.5
    pin(Vector3(0,1.65,-3.7),"ffc378",2.7,3.8)
    for i in 4:
        box(self,Vector3(0,-.32+i*.068,-4.1),Vector3(15,.038,.08),brass,false)
    for i in 61:
        orb(self,Vector3((i-30)*.236,.04,-4.12),.021,light)

func _lamp(p:Vector3):
    cyl(self,p,.105,.68,light)
    for j in 8:
        var a=j*PI/4
        cyl(self,p+Vector3(.108*cos(a),0,.108*sin(a)),.010,.72,brass,-1,8)
    for s in [-1,1]:
        cyl(self,p+Vector3(0,s*.37,0),.15,.09,brass)
        orb(self,p+Vector3(0,s*.46,0),.052,polished,Vector3(1,1.7,1))
    pin(p+Vector3(0,0,.13),"ffb56b",1.5,2.1)

func _table():
    var ratio=.616
    var base_index=get_child_count()
    var felt=ShaderMaterial.new()
    felt.shader=load("res://scripts/felt.gdshader")
    for layer in [[2.87,-.27,.25,wood],[2.93,-.145,.045,brass],[2.96,-.098,.06,dark],[2.96,-.05,.04,wood],[2.70,-.03,.06,felt]]:
        var pl=cyl(self,Vector3(0,layer[1],0),layer[0],layer[2],layer[3],-1,192)
        pl.scale.z=ratio
    for band in [[2.874,.096,-.018,mat("291c1a",.06,.36)],[2.744,.024,-.002,polished],[2.994,.016,-.027,polished],[2.914,.015,-.22,polished],[2.940,.011,-.091,light],[2.56,.006,.001,brass],[2.50,.003,.001,brass],[1.48,.003,.001,brass]]:
        ring(self,Vector3(0,band[2],0),band[0],band[1],band[3],ratio)
    for j in 64:
        var a=j*TAU/64
        var c=Vector3(sin(a)*2.867,.079,cos(a)*2.867*ratio)
        orb(self,c,.014,brass,Vector3(1,.46,1))
    var decal=texmat("res://assets/stage/inlay.svg",true,Color(.74,.71,.57,.54))
    var logo_size=Vector2(2.12,.85) if portrait else Vector2.ONE*1.56
    surface(self,Vector3(0,.002,0),logo_size,decal)
    for s in [-1,1]:
        for x in [1.41,1.56,1.71]:
            var p=Vector3(x*s,.008,.34)
            var rim=ring(self,p,.047,.006,brass)
            var chip=cyl(self,p,.043,.012,mat("932f30",.27,.52))
            if portrait:
                rim.scale.z=.40
                chip.scale.z=.40
    if portrait:
        var table=Node3D.new()
        add_child(table)
        for index in range(get_child_count()-2,base_index-1,-1):
            get_child(index).reparent(table)
        table.scale=Vector3(.64,1,1.59)
        cyl(self,Vector3(0,-.66,0),1.21,.66,dark,1.31)
        ring(self,Vector3(0,-.96,0),1.31,.028,brass)
    for j in 6:
        var ang=deg_to_rad(SEATS[j])
        var p=Vector3(2.20*sin(ang),.016,-1.21*cos(ang))
        var pivot=Node3D.new()
        add_child(pivot)
        cards.append(pivot)
        pivot.position=p
        pivot.rotation.y=-ang*.66
        var paper=mat("e1bd80",.36,.38)
        box(pivot,Vector3.ZERO,Vector3(.355,.012,.531),paper)
        surface(pivot,Vector3(0,.007,0),Vector2(.347,.522),texmat("res://assets/stage/card.svg"))
        pivot.set_meta("home",p)
        var a=Area3D.new()
        var co=CollisionShape3D.new()
        var sh=BoxShape3D.new()
        sh.size=Vector3(.40,.075,.58)
        co.shape=sh
        a.add_child(co)
        a.set_meta("seat",j+1)
        pivot.add_child(a)

func _cast():
    for i in 6:
        var ang=deg_to_rad(SEATS[i])
        var p=Vector3(sin(ang)*3.25,0,-cos(ang)*2.13)
        var root=Node3D.new()
        add_child(root)
        root.position=p
        root.rotation.y=-ang*.73
        seats.append(p)
        people.append(root)
        var head=Node3D.new()
        root.add_child(head)
        head.position=Vector3(0,.62,0)
        heads.append(head)
        for kind in ["body","head"]:
            var path="res://assets/cast/%s_%02d.glb"%[kind,i+1]
            var base_node=head if kind=="head" else root
            if ResourceLoader.exists(path):
                var model=load(path).instantiate()
                base_node.add_child(model)
            else:
                if kind=="body": orb(root,Vector3(0,0,0),.39,dark,Vector3(1,1.08,.48))
                else: orb(head,Vector3.ZERO,.25,brass,Vector3(.99,1.12,.94))
        var lamp=beam(p+Vector3(-sin(ang)*.55,2.3,.92),p+Vector3(0,.40,0),"ffe2b6",.6,24,4)
        spots.append(lamp)
        muted.append(false)


func pick(pos:Vector2) -> int:
    var start = camera.project_ray_origin(pos)
    var q=PhysicsRayQueryParameters3D.create(start,start+camera.project_ray_normal(pos)*22)
    q.collide_with_areas=true
    var h=get_world_3d().direct_space_state.intersect_ray(q)
    if h.is_empty(): return 0
    return int(h.collider.get_meta("seat",0))

func wide():
    shot=0
    talking=false
    listener=0
    view_pos=Vector3(0,2.10,5.95)
    aim_pos=Vector3(0,.08,-.68)
    lens=35.0
    if portrait:
        view_pos=Vector3(0,4.48,5.37)
        aim_pos=Vector3(0,.39,-.76)
        lens=61.5
func focus(id:int,target:int=0,speaks=true):
    if id<1 or id>6:
        wide()
        return
    shot=id
    listener=target
    talking=speaks
    var s=seats[id-1]
    var off=Vector3(sin(people[id-1].rotation.y*.84),0,cos(people[id-1].rotation.y*.84))
    var toward=1 if id<=3 else -1
    aim_pos=s+Vector3(.125*toward,.53,.01)
    view_pos=s+off*2.57+Vector3(.07*toward,.84,0)
    lens=30.5
    if portrait:
        lens=39.5
        aim_pos=s+Vector3(.03*toward,.48,0)
        view_pos=s+off*2.45+Vector3(.01*toward,.90,0)

func cancel_deal():
    for tw in dealing:
        if tw.is_valid(): tw.kill()
    dealing.clear()
func deal():
    cancel_deal()
    for i in 6:
        var c=cards[i]
        var p=c.get_meta("home")
        c.visible=true
        c.position=Vector3(0,.13+i*.003,.27)
        c.scale=Vector3.ONE
        var tw=create_tween()
        dealing.append(tw)
        tw.tween_interval(.06*i)
        tw.tween_property(c,"position",p,.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _process(delta):
    if not motion: return
    t+=delta
    var approach=1-exp(-delta*5.0)
    var cp=view_pos+Vector3(.036*sin(t*.32),.015*sin(.47*t),.03*cos(t*.35))
    if not travelling:
        camera.position=camera.position.lerp(cp,approach)
        look=look.lerp(aim_pos,approach)
        camera.look_at(look)
        camera.fov=lerpf(camera.fov,lens,approach)
    for i in 6:
        var h=heads[i]
        var active=active_seat==i+1
        var eye=0.0
        if active_seat!=0 and not active:
            var dir=seats[active_seat-1]-seats[i]
            eye=clampf(wrapf(atan2(dir.x,dir.z)-people[i].rotation.y,-PI,PI),-.53,.53)
        elif active and listener>0: eye=(.18 if listener>i+1 else -.18)
        elif active_seat==0: eye=-people[i].rotation.y*.23+sin(t*.74+i*3)*.049
        var nod=0.0
        if active and talking:
            nod=sin(t*5.1)*.04+intensity*(sin(t*10.8)*.08+.044)
        if i+1==listener and not muted[i]:
            eye=clampf(eye*1.2,-.60,.60)
            nod=-.04+sin(t*4.4)*.029
        var lean=0.025*intensity if active else (-.03 if muted[i] else 0.0)
        people[i].rotation.x=lerpf(people[i].rotation.x,lean+.008*sin(t*1.64+i),approach)
        people[i].rotation.z=.008*cos(t*.86+i)*(.75 if not active else 1.9)
        var rx=-.27 if muted[i] and not active else .045+nod+.02*sin(t*1.36+i)
        h.rotation.x=lerpf(h.rotation.x,rx,approach*.74)
        h.rotation.y=lerpf(h.rotation.y,eye+.032*sin(t*2.8+i),approach*.62)
        h.rotation.z=sin(t*.83+1.75*i)*(.075 if active else .038)
        if listener==i+1 and not muted[i]: h.rotation.z+=.075
        h.position.y=.62+.006*sin(t*2.05+i)+(nod*.07)
        spots[i].light_energy=lerpf(spots[i].light_energy,1.0 if active else (.03 if muted[i] else .20),approach)
        var goal=1.13 if hovered==i+1 else 1.0
        cards[i].scale=cards[i].scale.lerp(Vector3.ONE*goal,approach)


var held=null
var held_id=0
var held_tween
func inspect_card(id:int,word:String,font:Font):
    put_back()
    held_id=id
    var c=cards[id-1]
    held=Node3D.new()
    add_child(held)
    held.global_transform=c.global_transform.orthonormalized()
    c.hide()
    box(held,Vector3.ZERO,Vector3(.355,.012,.531),brass,false)
    surface(held,Vector3(0,.007,0),Vector2(.35,.523),texmat("res://assets/stage/card.svg"))
    var m=mat("ffe5bd",0,.73)
    m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    var face=surface(held,Vector3(0,-.007,0),Vector2(.344,.518),m)
    face.rotation.x=PI
    for j in [-1,1]:
        box(held,Vector3(.157*j,-.008,0),Vector3(.001,.001,.486),brass,false)
        box(held,Vector3(0,-.008,.243*j),Vector3(.315,.001,.001),brass,false)
        box(held,Vector3(0,-.008,.137*j),Vector3(.022,.001,.022),brass,false).rotation.y=PI*.25
    var roleword="—" if word=="白板" else word
    var disp=roleword
    if word.length()>3: disp=word.substr(0,3)+"\n"+word.substr(3)
    for spec in [[disp,0.0,90 if word.length()==2 else 70,"231918"],["第 "+str(id)+" 席",.192,35,"885731"],["白 板" if word=="白板" else "私 密 词 牌",-.193,33,"885731"]]:
        var label=Label3D.new()
        label.font=font
        label.font_size=spec[2]
        label.pixel_size=.00115
        label.outline_size=0
        label.modulate=Color(spec[3])
        label.text=spec[0]
        label.position=Vector3(0,-.011,spec[1])
        label.rotation.x=PI*.5
        label.double_sided=false
        label.shaded=false
        held.add_child(label)
    var depth=(.82 if shot==0 else 1.30) if portrait else 1.19
    var target=camera.global_transform*Transform3D(Basis(Vector3.RIGHT,-PI/2),Vector3(0,0,-depth))
    held_tween=create_tween()
    held_tween.tween_property(held,"global_transform",target,.46).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
    motion=false
func put_back():
    if is_instance_valid(held):
        if held_tween: held_tween.kill()
        held.queue_free()
        held=null
        cards[held_id-1].show()
        held_id=0
        motion=true
func cut_to(id:int,target=0,speaks=true):
    active_seat=id
    if id==shot and id!=0 and not travelling:
        focus(id,target,speaks)
        return
    focus(id,target,speaks)
    camera.position=view_pos+Vector3(0,.026,.13)
    look=aim_pos
    camera.look_at(look)
    camera.fov=lens+.57
    var a=camera.attributes
    a.dof_blur_far_enabled=id!=0
    a.dof_blur_far_distance=2.72
    a.dof_blur_far_transition=3.4
    a.dof_blur_amount=.085


# Public final: use six independent meshes. Hidden words are only attached on end.
var reveal_cards=[]
var flips=[]
func clear_reveal():
    for tw in flips:
        if tw.is_valid(): tw.kill()
    flips.clear()
    for n in reveal_cards: n.queue_free()
    reveal_cards.clear()
    for c in cards: c.show()

func finale(words,roles,names,font):
    clear_reveal()
    hovered=0
    for i in 6:
        var node=Node3D.new()
        add_child(node)
        node.global_transform=cards[i].global_transform.orthonormalized()
        cards[i].hide()
        reveal_cards.append(node)
        box(node,Vector3.ZERO,Vector3(.355,.012,.531),brass,false)
        surface(node,Vector3(0,.007,0),Vector2(.35,.523),texmat("res://assets/stage/card.svg"))
        var ink="3e261b"
        var paper="ffe5bd"
        if roles[i]=="卧底":
            paper="f58a70"
            ink="43140f"
        elif roles[i]=="白板":
            paper="fff9ed"
            ink="42291a"
        var m=mat(paper,0,.73)
        m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        var face=surface(node,Vector3(0,-.007,0),Vector2(.344,.518),m)
        face.rotation.x=PI
        for side in [-1,1]:
            box(node,Vector3(.154*side,-.008,0),Vector3(.002,.001,.484),brass,false)
            box(node,Vector3(0,-.008,.241*side),Vector3(.31,.001,.002),brass,false)
            box(node,Vector3(0,-.008,.127*side),Vector3(.21,.001,.002),brass,false)
        var value="—" if roles[i]=="白板" else str(words[i])
        if value.length()>3: value=value.left(3)+"\n"+value.substr(3)
        var sizes=202 if value.length()<3 else (146 if value.length()==3 else 130)
        for item in [["%d  %s"%[i+1,names[i]],.184,98 if names[i].length()==2 else 84],[value,0.,sizes],[roles[i],-.18,124]]:
            var l=Label3D.new()
            l.font=font
            l.font_size=item[2]
            l.pixel_size=.00057
            l.outline_size=0
            l.modulate=Color(ink)
            l.text=item[0]
            l.position=Vector3(0,-.011,item[1])
            l.rotation.x=PI*.5
            l.shaded=false
            l.double_sided=false
            node.add_child(l)
        var point=Vector2(540+(i-2.5)*155,1096) if portrait else Vector2(960+(i-2.5)*217,590)
        var distance=1.66 if portrait else 2.11
        var width=134 if portrait else 142
        var dst=camera.project_position(point,distance)
        var factor=camera.project_position(point+Vector2(width,0),distance).distance_to(dst)/.355
        var axis=camera.global_transform.basis*Basis(Vector3.RIGHT,-PI*.5)
        var target=Transform3D(axis.scaled(Vector3.ONE*factor),dst)
        var tw=create_tween()
        flips.append(tw)
        tw.tween_interval(.11+.064*i)
        tw.tween_property(node,"global_transform",target,.49).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

