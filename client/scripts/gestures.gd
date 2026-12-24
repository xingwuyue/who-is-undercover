extends Node
## Formal gloves in the same coordinate frame as the chair and jacket.
## All measurements are in metres. Each hand is built once and posed by its joints.
const CLOTH = ["283447","a42725","632e4d","ecdbc0","512847","183851"]
const SILK = ["384865","752025","80375f","bb332c","873746","195e6c"]
const SHOULDERS = [.86,1.02,1.135,.865,.965,1.018]
const STYLES = [["present","one","ponder","open","one","ponder"],
                ["aside","present","pledge","pledge","present","one"]]

var stage
var limbs = []
var meshes = {}
var elapsed = 0.
var glove
var gold
var white
var active = 0
var target = 0
var kind = ""
var preferred = 1

func setup(theatre):
    stage=theatre
    glove=stage.mat("eedfca",.045,.56)
    white=stage.mat("ffefd5",.02,.45)
    gold=stage.mat("e9b65c",.68,.25)
    for i in 6:
        for side in [-1,1]:
            limbs.append(_make_arm(i,side))
    cue({})

func _pivot(parent,p=Vector3.ZERO):
    var node=Node3D.new()
    parent.add_child(node)
    node.position=p
    return node

# Periodic sections of a tailored sleeve or rounded glove segment.
# Sections list the height, the two radii, the offset X/Z and fold strength.
func _loft(key,rows,n=16):
    if meshes.has(key): return meshes[key]
    var pts=PackedVector3Array()
    var idx=PackedInt32Array()
    var normals=PackedVector3Array()
    for row in rows:
        var x=0. if row.size()<4 else row[3]
        var z=0. if row.size()<5 else row[4]
        var fold=0. if row.size()<6 else row[5]
        for j in n:
            var r=j*TAU/n
            var wave=1.+fold*(cos(7*r+row[0]*8.)+.4*sin(5*r-row[0]*6.))
            pts.append(Vector3(x+row[1]*cos(r)*wave,row[0],z+row[2]*sin(r)*wave))
    for k in rows.size():
        var start=k*n
        for j in n:
            var a=start+j
            var b=start+(j+1)%n
            var dr=pts[b]-pts[start+(j+n-1)%n]
            var dy=pts[mini(k+1,rows.size()-1)*n+j]-pts[maxi(0,k-1)*n+j]
            normals.append(dy.cross(dr).normalized())
            if k+1<rows.size(): idx.append_array([a,b,b+n,a,b+n,a+n])
    var arrays=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=pts
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_INDEX]=idx
    var mesh=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    meshes[key]=mesh
    return mesh

func _piece(parent,mesh,material,offset=Vector3.ZERO):
    return stage.obj(parent,mesh,material,offset,false)

func _bead(parent,pos,scale_,material):
    if not meshes.has("ball"):
        var ball=SphereMesh.new()
        ball.radius=1
        ball.height=2
        ball.radial_segments=14
        ball.rings=9
        meshes.ball=ball
    var s=_piece(parent,meshes.ball,material,pos)
    s.scale=scale_
    return s

func _band(parent,y,r,h,material):
    var key="b"+str(r)+"/"+str(h)
    var mesh=_loft(key,[[-h,.001,.001],[-h,r*.97,r*.97],[-.63*h,r,r],[.63*h,r,r],[h,r*.97,r*.97],[h,.001,.001]],26)
    return _piece(parent,mesh,material,Vector3(0,y,0))

func _make_arm(i,side):
    var anchor=_pivot(stage.people[i])
    anchor.name="GloveLeft" if side>0 else "GloveRight"
    anchor.scale.x=side
    var coat=stage.mat("242636" if i==4 and side==1 else CLOTH[i],.0,.62)
    var trim=stage.mat(SILK[i],.08,.36)
    var sleeve=_pivot(anchor)
    _piece(sleeve,_loft("sleeve",[
        [-.064,.001,.001],[-.052,.046,.044],[-.025,.075,.074],[.009,.086,.085],
        [.061,.088,.084,0,0,.026],[.09,.081,.081,0,0,.03],[.097,.085,.084,0,0,.028],
        [.13,.079,.078,0,0,.026],[.181,.072,.074,0,0,.016],[.205,.07,.072],
        [.224,.069,.07],[.241,.067,.068],[.245,.051,.051],[.245,.001,.001]],32),coat)
    _band(sleeve,.198,.074,.003,gold)
    _band(sleeve,.221,.073,.018,trim)
    _band(sleeve,.236,.074,.0038,gold)
    _band(sleeve,.26,.063,.023,white)
    _band(sleeve,.278,.064,.003,gold)
    for y in [.214,.157]:
        var x=.066 if y>.2 else .07
        var p=Vector3(x,y,.031)
        _bead(sleeve,p,Vector3(.01,.013,.013),gold)
        _bead(sleeve,p+Vector3(.005,0,.003),Vector3(.007,.008,.008),trim)
    var wrist=_pivot(anchor)
    _piece(wrist,_loft("palm",[
        [-.05,.007,.007],[-.035,.04,.037],[-.012,.046,.039],[0.,.041,.033],
        [.021,.044,.03],[.042,.052,.031,-.003],[.067,.058,.033,-.002],
        [.081,.059,.031,-.002],[.096,.058,.027,-.003],[.107,.053,.020,-.004],
        [.114,.04,.01,-.005],[.117,.003,.002,-.007]],24),glove)
    _bead(wrist,Vector3(-.031,.048,.016),Vector3(.029,.041,.019),glove)
    for x in [-1.,0.,1.]:
        var seam=_bead(wrist,Vector3(x*.016-.004,.062,-.031+x*x*.0018),Vector3(.0017,.033,.0022),white)
        seam.rotation.z=-x*.15
    var digits=[]
    for j in 5:
        var base=_pivot(wrist,[
            Vector3(-.043,.1,.003),Vector3(-.014,.105,.001),
            Vector3(.014,.102,.003),Vector3(.040,.091,.008),Vector3(-.044,.045,.016)][j])
        var lengths=[[.044,.032,.025],[.047,.034,.026],[.044,.032,.024],[.032,.024,.021],[.041,.035]][j]
        var rad=[.0158,.0163,.0154,.014,.0195][j]
        var joint=base
        var rig=[]
        for m in lengths.size():
            var l=lengths[m]
            var w=rad*(1.-.086*m)
            var last=m==lengths.size()-1
            var key="digit%d_%d"%[j,m]
            var end=l-(.005 if last else 0.)
            _piece(joint,_loft(key,[[-.76*w,.0002,.0002],[-.54*w,.72*w,.74*w],
                [0.,w,w],[.2*l,w*.99,w],[.69*end,w*.85,w*.91],
                [end,w*.89,w*.89],[end+.48*w,.77*w,.78*w],
                [end+.76*w,.49*w,.49*w],[end+.88*w,.0002,.0002]],12),glove)
            rig.append(joint)
            if not last: joint=_pivot(joint,Vector3(0,l,0))
        digits.append(rig)
    return {"seat":i+1,"side":side,"wrist":wrist,"sleeve":sleeve,"digits":digits,
        "elbow":.288*SHOULDERS[i]+.034,"pose":"","curl":[0.,0.,0.,0.,0.],"spread":0.,"raised":0.}

func cue(item:Dictionary):
    elapsed=0.
    kind=item.get("type","")
    active=int(item.get("seat",0))
    target=int(item.get("target",0))
    var winner=item.get("winner","")
    var roles=item.get("roles",[])
    var content=item.get("text","")
    var round_index=maxi(0,int(item.get("round",1))-1)
    preferred=-1 if active<=3 else 1
    for arm in limbs:
        var style=""
        if arm.seat==active:
            match kind:
                "say":
                    style=STYLES[round_index%2][active-1]
                    if content.contains("两") or content.contains("俩"): style="two"
                    if item.get("defense",false): style="open"
                "ask":
                    preferred=-1 if target>active else 1
                    style="point"
                "reply": style="open" if active%2==0 else "pledge"
                "guess": style="realize"
                "out": style="temple"
        elif arm.seat==target and kind in ["ask","reply"]:
            style="ponder" if kind=="ask" else "aside"
        elif kind=="end" and roles.size()==6:
            var role=roles[arm.seat-1]
            if role==winner or (winner=="潜伏者" and role!="平民"):
                style="applaud"
        var which=preferred if arm.seat==active else (1 if arm.seat>3 else -1)
        if style=="open":
            style="present" if arm.side==which else "aside"
        elif arm.side!=which and style!="applaud": style=""
        arm.pose=style
        if item.is_empty(): _pose(arm,1.)

func _process(dt):
    if stage==null or not stage.motion: return
    elapsed+=dt
    for arm in limbs:
        if arm.pose=="" and arm.raised<.0001: continue
        _pose(arm,1.-exp(-dt*13.))

func _axes(long_axis:Vector3,normal:Vector3):
    var y=long_axis.normalized()
    var x=y.cross(normal).normalized()
    return Basis(x,y,x.cross(y))

func _pose(arm,alpha):
    var pose=arm.pose
    var v=stage.intensity if arm.seat==active else 0.
    var t=elapsed
    if pose=="aside": t-=.16
    if pose=="ponder" and arm.seat!=active: t-=.28
    var phase=arm.seat*1.7
    var wave=sin(5.2*t-1.+phase)*.010+v*.026
    if pose=="applaud": t-=.09*(arm.seat%4)
    var lift=0.
    var p=Vector3(.218+.017*sin(phase+arm.side),.135,.388+.019*cos(phase*arm.side+.65))
    var y=Vector3(-.67,-.09,.85)
    var z=Vector3(0,-1.,0)
    var curl=[.24,.27,.29,.35,.36]
    var spread=.0
    var q=p
    if pose!="":
        lift=smoothstep(.01,.4,t)
        var beat=clampf(wave*25.,-.28,1.)
        var decay=1.-.24*smoothstep(1.45,2.15,t)-.76*smoothstep(2.65,3.25,t)
        match pose:
            "applaud":
                # Independent rhythm. Palms slow as they part and meet sharply.
                var tempo=2.16+.27*cos(phase)
                var now=maxf(0.,t-.39)
                var beats=6.+float(arm.seat%3)
                var beat_time=minf(now*tempo,beats)
                var openness=maxf(0.,(absf(cos(beat_time*PI))-.17)/.83)
                var reach=.046+.134*openness
                alpha=maxf(alpha,smoothstep(.24,.51,t))
                var flutter=.014*sin(now*6.+phase)
                var twist=.025*sin(now*3.)
                lift*=1.-smoothstep(beats/tempo+.51,beats/tempo+1.05,t)
                q=Vector3(reach+arm.side*twist,.229+.017*openness+flutter+.011*arm.side,.294-.017*arm.side)
                y=Vector3(-.12,.78+arm.side*.14,.74)
                z=Vector3(-1.,-.05,.1*openness)
                curl=[.018,.019,.02,.022,.03]
                spread=.1
            "present","aside":
                lift*=decay
                q=Vector3(.24 if pose=="present" else .28,.296+wave,.339+.015*sin(t*4.))
                y=Vector3(-.26+.12*cos(t*3.+phase),.23+beat*.18,.79)
                z=Vector3(-.50,.97,.53)
                curl=[.15-v*.045,.20-v*.05,.25,.38,.12]
                spread=.70+.18*v
            "one","two","realize":
                lift*=decay if pose!="realize" else 1.
                q=Vector3(.279+.017*sin(4.*t+phase),.332+wave,.29)
                y=Vector3(-.1+sin(t*6.)*.14,1.,.15)
                z=Vector3(-.21,.07,.9)
                curl=[.044,.08 if pose=="two" else 1.06,1.18,1.26,.84]
                spread=.88 if pose=="two" else .4
            "ponder":
                q=Vector3(.147,.31+wave*.40,.287)
                y=Vector3(-.63,.84,-.23)
                z=Vector3(-.55,0.,-.93)
                curl=[.5,.92,.98,1.04,.64]
                spread=.2
            "point":
                lift*=1.-.3*smoothstep(1.6,2.3,t)
                var accent=smoothstep(.52,.8,t)-smoothstep(.9,1.25,t)
                q=Vector3(.155-.042*accent,.305+wave,.363)
                y=Vector3(-.95,.30+beat*.20,.18)
                z=Vector3(.12,-1.,.12)
                curl=[.045,1.05,1.2,1.33,.9]
                spread=.25
            "pledge":
                q=Vector3(.208,.239+wave,.27)
                y=Vector3(-.81,.45,-.1)
                z=Vector3(-.22,-.14,-1.)
                curl=[.16,.19,.22,.29,.46]
                spread=.24
            "temple":
                q=Vector3(.275,.423+sin(4*t)*.01,.195)
                y=Vector3(-.14,.97,-.29)
                z=Vector3(-.97,0.,-.17)
                curl=[.19,.21,.26,.34,.34]
                spread=.32
        p=p.lerp(q,lift)
        p.y+=.046*sin(lift*PI)
        p.z+=.021*sin(lift*PI)
    var base=_axes(Vector3(-.67,-.09,.85),Vector3.DOWN)
    var final=base.slerp(_axes(y,z),lift)
    var wrist=arm.wrist
    if alpha>=1.:
        wrist.position=p
        wrist.basis=final
    else:
        wrist.position=wrist.position.lerp(p,alpha)
        wrist.basis=wrist.basis.slerp(final,alpha).orthonormalized()
    var sleeve=arm.sleeve
    var pivot=Vector3(arm.elbow,.097,.081)
    var dir=(wrist.position-pivot).normalized()
    var length=clampf(wrist.position.distance_to(pivot),.307,.366)
    var elbow=wrist.position-dir*length
    sleeve.position=elbow
    sleeve.basis=_axes(dir,Vector3(0,-1,.3))
    sleeve.scale.y=length/.286
    arm.spread=lerpf(arm.spread,spread*lift,alpha)
    arm.raised=0. if alpha>=1. else lerpf(arm.raised,lift,alpha)
    for j in 5:
        var f=arm.digits[j]
        var relaxed=[.24,.27,.29,.35,.36][j]
        var c=lerpf(arm.curl[j],lerpf(relaxed,curl[j],lift),alpha)
        arm.curl[j]=c
        if j==4:
            f[0].rotation=Vector3(.29+.52*c,-.2,.85-1.21*c)
            f[1].rotation=Vector3(-.37*c,-.24,-1.14*c)
        else:
            f[0].rotation=Vector3(c*.82,0.,[.17,.035,-.064,-.27][j]*(arm.spread+.26))
            f[1].rotation.x=c*1.16
            f[2].rotation.x=c*.71

