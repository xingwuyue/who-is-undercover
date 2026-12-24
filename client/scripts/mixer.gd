extends Node
var music=AudioStreamPlayer.new()
var dialog=AudioStreamPlayer.new()
var pool=[]
var idx=0
var clips={}
var work=[]
var jobs=0
var voice_url="http://127.0.0.1:3918"
var online=false
var local_voice=false
signal availability(is_online:bool)
var enabled=true
var missed=0
var lines=0
var amplitude=0.
var phonemes=PackedFloat32Array()
var cached=0
const IDS=[10,2,8,3,7,6]

func _ready():
    if OS.has_environment("WD_VOICE_PORT"): voice_url="http://127.0.0.1:"+OS.get_environment("WD_VOICE_PORT")
    add_child(music)
    add_child(dialog)
    dialog.volume_db=0
    for i in 5:
        var fx=AudioStreamPlayer.new()
        add_child(fx)
        pool.append(fx)
    if ResourceLoader.exists("res://assets/audio/velvet.wav"):
        music.stream=load("res://assets/audio/velvet.wav")
        music.stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
        music.stream.loop_begin=0
        music.stream.loop_end=roundi(music.stream.get_length()*music.stream.mix_rate)
        music.volume_db=-12
        music.play()
    _check_voice()
func _check_voice():
    var req=HTTPRequest.new()
    add_child(req)
    req.timeout=2.0
    if req.request(voice_url+"/health")==OK:
        var res=await req.request_completed
        if res[1]==200:
            var v=JSON.parse_string(res[3].get_string_from_utf8())
            if v is Dictionary:
                online=v.get("app","")=="mask6-voice" and v.get("ready",false)
                local_voice=online and v.get("engine","")=="cosy-local"
    req.queue_free()
    availability.emit(online)
func sound(id:String,db=-9.0):
    if not enabled: return
    var s=pool[idx]
    idx=(idx+1)%pool.size()
    s.stream=load("res://assets/audio/"+id+".wav")
    s.volume_db=db
    s.play()
func _process(dt):
    var wave=0.
    if dialog.playing and not dialog.stream_paused:
        var idx_now=int(dialog.get_playback_position()*50.)
        if idx_now>=0 and idx_now<phonemes.size(): wave=phonemes[idx_now]
    amplitude=lerpf(amplitude,wave,1.-exp(-dt*(25. if wave>amplitude else 10.)))
    music.volume_db=lerpf(music.volume_db,-80. if not enabled else (-17. if dialog.playing else -10.),1-exp(-dt*8))
    while jobs<2 and work.size() and enabled:
        _fetch_voice(work.pop_front())
func spoken(e):
    return "我猜是"+e.text+"。" if e.type=="guess" else e.get("text","")
func key(e):
    var txt=spoken(e)
    for i in range(1,7): txt=txt.replace(str(i)+"号","一二三四五六"[i-1]+"号")
    return ("cosyvoice-v3-flash-3char_%02d"%IDS[int(e.seat)-1]+txt).sha256_text()
func prepare(e):
    if e.type not in ["say","ask","reply","guess"]: return
    var k=key(e)
    if clips.has(k) and clips[k]!=null: return
    var path=ProjectSettings.globalize_path("res://../data/voice/"+k+".wav")
    if FileAccess.file_exists(path):
        clips[k]=AudioStreamWAV.load_from_file(path)
        if clips[k]!=null:
            cached+=1
            return
    if online and enabled:
        clips[k]=false
        work.append(e)
func _fetch_voice(e):
    var k=key(e)
    var req=HTTPRequest.new()
    add_child(req)
    req.timeout=65 if local_voice else 20
    jobs+=1
    var audio=null
    if req.request(voice_url+"/line",["Content-Type: application/json"],HTTPClient.METHOD_POST,JSON.stringify({"seat":int(e.seat),"text":spoken(e)}))==OK:
        var res=await req.request_completed
        if res[1]==200 and res[3].size()>80: audio=AudioStreamWAV.load_from_buffer(res[3])
    clips[k]=audio
    jobs-=1
    req.queue_free()
func waiting(e)->bool:
    if not enabled or not e.type in ["say","ask","reply","guess"]: return false
    return typeof(clips.get(key(e)))==TYPE_BOOL
func play_voice(e):
    dialog.stop()
    var src=clips.get(key(e))
    if enabled and src is AudioStreamWAV:
        lines+=1
        dialog.stream=src
        phonemes.clear()
        if src.format==AudioStreamWAV.FORMAT_16_BITS:
            var pcm=src.data
            var step=maxi(1,int(src.mix_rate/50))*2
            for offset in range(0,pcm.size(),step):
                var peak=0
                for b in range(offset,mini(offset+step,pcm.size()-1),16):
                    peak=maxi(peak,absi(pcm.decode_s16(b)))
                phonemes.append(clampf(sqrt(peak/13200.),0.,1.))
        dialog.play()
        return src.get_length()
    if enabled: missed+=1
    return maxf(1.85,spoken(e).length()*.172)
func stop():
    dialog.stream_paused=false
    dialog.stop()
    for e in work: clips.erase(key(e))
    work.clear()
func shutdown():
    enabled=false
    stop()
    music.stop()
    music.stream=null
    dialog.stream=null
    for s in pool:
        s.stop()
        s.stream=null
    clips.clear()
func reset():
    stop()
    missed=0
    lines=0
    cached=0
    if clips.size()>180 and jobs==0: clips.clear()

