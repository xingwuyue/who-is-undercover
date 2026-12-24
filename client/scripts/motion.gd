extends RefCounted
## Programme camera. One clock, advanced by main while playback is running.
## A move is a pre-roll: no speech, subtitles or vote results until arrival.
var stage
var pair
var active=false
var swap=false
var leaving=false
var entering=false
var origin=0
var dest=0
var elapsed=0.
var duration=0.
var from_eye:Vector3
var from_look:Vector3
var from_offset:Vector2
var to_offset:Vector2
var from_fov:float
var from_blur:float
var arc=0.

func setup(theatre,reaction):
    stage=theatre
    pair=reaction

func cancel():
    active=false
    stage.travelling=false
    pair.layer.modulate.a=1.

func begin(item):
    origin=stage.shot
    dest=int(item.seat) if item.type in ["say","guess","ask","reply","out"] else 0
    swap=item.type=="reply" and pair.show_pair and pair.first==int(item.target) and pair.second==dest
    entering=item.type=="ask"
    leaving=pair.show_pair and not swap
    if origin==dest and not (entering or leaving or swap): return false
    active=true
    stage.travelling=true
    elapsed=0.
    stage.talking=false
    stage.hovered=0
    var cam=stage.camera
    from_eye=cam.position
    from_look=stage.look
    from_fov=cam.fov
    from_blur=cam.attributes.dof_blur_amount if cam.attributes.dof_blur_far_enabled else 0.
    from_offset=Vector2(cam.h_offset,cam.v_offset)
    to_offset=Vector2.ZERO
    stage.active_seat=dest
    stage.listener=int(item.get("target",0))
    if swap:
        # Both people remain on their original side of the frame.
        duration=.57
        pair.answer_badge()
        return true
    stage.focus(dest,stage.listener,false)
    if entering:
        pair.start(dest,int(item.target))
        to_offset=Vector2(cam.h_offset,cam.v_offset)
        pair.layer.modulate.a=0.
    if origin and dest:
        arc=deg_to_rad(stage.SEATS[dest-1]-stage.SEATS[origin-1])
        duration=clampf(.76+absf(arc)*.43,.95,1.85)
    else:
        arc=0.
        duration=1.08 if dest else .92
    cam.attributes.dof_blur_far_enabled=true
    _pose(0.)
    return true

func advance(dt):
    # Keep a stalled frame from skipping a whole move.
    elapsed=minf(duration,elapsed+minf(.06,dt))
    var x=elapsed/duration
    var u=x*x*(3.-2.*x)
    _pose(u)
    if elapsed<duration: return false
    if leaving: pair.stop()
    stage.camera.attributes.dof_blur_far_enabled=dest!=0
    stage.talking=dest!=0
    cancel()
    return true

func _pose(u:float):
    var cam=stage.camera
    if swap:
        pair.shift(u)
        cam.position=from_eye.lerp(stage.view_pos,u)
        return
    var eye=stage.view_pos
    var aim=stage.aim_pos
    var norm=4.*u*(1.-u)
    var widen=0.
    if origin and dest:
        # Follow the ellipse of seated faces. Pull out on long crossings so
        # the camera never looks at the empty space inside the table.
        var angle0=deg_to_rad(stage.SEATS[origin-1])
        var a=angle0+arc*u
        var s:Vector3=stage.seats[origin-1]
        var e:Vector3=stage.seats[dest-1]
        # Recover the radii from the live layout (portrait is narrower and deeper).
        var seat=Vector3(s.x*sin(a)/sin(angle0),0.,s.z*cos(a)/cos(angle0))
        var angle=lerpf(stage.people[origin-1].rotation.y,stage.people[dest-1].rotation.y,u)*.84
        var distance=2.45 if stage.portrait else 2.57
        var offset=Vector3(sin(angle),0.,cos(angle))*distance
        var drift=from_eye-s-_forward(origin)*distance
        var end=eye-e-_forward(dest)*distance
        var travel=clampf((absf(arc)-.35)/2.,0.,1.)*norm
        if stage.portrait:
            # A tight vertical frame needs extra breathing room when passing
            # the wide gap between an outside seat and its neighbour.
            travel=maxf(travel,norm*(.19+.74*absf(sin(a))))
        var back=travel*(1.35 if stage.portrait else .87)
        cam.position=seat+offset+drift.lerp(end,u)+(offset.normalized()+Vector3.UP*.39)*back
        stage.look=seat+(from_look-s).lerp(aim-e,u)
        widen=travel*(16. if stage.portrait else 9.)
    else:
        # Logarithmic dolly distance keeps the face size changing evenly.
        stage.look=from_look.lerp(aim,u)
        var start_ray=from_eye-from_look
        var end_ray=eye-aim
        var distance=exp(lerpf(log(start_ray.length()),log(end_ray.length()),u))
        cam.position=stage.look+start_ray.normalized().slerp(end_ray.normalized(),u)*distance
    cam.look_at(stage.look)
    cam.fov=lerpf(from_fov,stage.lens,u)+widen
    cam.h_offset=lerpf(from_offset.x,to_offset.x,u)
    cam.v_offset=lerpf(from_offset.y,to_offset.y,u)
    cam.attributes.dof_blur_amount=lerpf(from_blur,.085 if dest else 0.,u)*(1.-.96*norm)
    if entering: pair.layer.modulate.a=smoothstep(.38,.94,u)
    if leaving: pair.layer.modulate.a=1.-smoothstep(.0,.52,u)

func _forward(id):
    var yaw=stage.people[id-1].rotation.y*.84
    return Vector3(sin(yaw),0.,cos(yaw))

