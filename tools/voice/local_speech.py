import os, sys, json
from pathlib import Path
work=Path(__file__).resolve().parent
project=work.parents[1]
root_setting = os.environ.get('WD_COSYVOICE_ROOT')
if not root_setting:
    raise RuntimeError('WD_COSYVOICE_ROOT is required for local voice')
root = Path(root_setting).expanduser().resolve()
if not root.is_dir():
    raise RuntimeError('Local voice model directory is unavailable')
os.chdir(str(root))
for env in ['TEMP','TMP','TORCH_HOME','MODEL_SCOPE_CACHE','MODELSCOPE_CACHE','HF_HOME','NUMBA_CACHE_DIR','MPLCONFIGDIR','XDG_CACHE_HOME','TORCH_EXTENSIONS_DIR','CUDA_CACHE_PATH']:
    path=project/'qa'/'voicebuild'/'cache'/env
    path.mkdir(exist_ok=True,parents=True)
    os.environ[env]=str(path)
os.environ.update(HF_HUB_OFFLINE='1',TRANSFORMERS_OFFLINE='1',HF_HUB_DISABLE_TELEMETRY='1',OMP_NUM_THREADS='3',TOKENIZERS_PARALLELISM='false')
sys.path.insert(0,str(root))
sys.path.append('third_party/Matcha-TTS')
print('offline load',flush=True)
import torch,numpy as np,soundfile as sf
import wetext.wetext as wt
wt.snapshot_download=lambda *a,**k: str(root/'pretrained_models/wetext')
import onnxruntime as ort
orig=ort.InferenceSession
def cpu_session(*args,**kw):
    kw['providers']=['CPUExecutionProvider']
    return orig(*args,**kw)
ort.InferenceSession=cpu_session
from cosyvoice.cli.cosyvoice import AutoModel
model=AutoModel(model_dir='pretrained_models/Fun-CosyVoice3-0.5B',fp16=True)
print('model ready',model.sample_rate,torch.cuda.mem_get_info(),flush=True)
from scipy.signal import butter,sosfilt
import re, hashlib, random
def refpath(t):return project/'data/voice'/(t['key']+'.wav')
profile = Path(os.environ.get('WD_VOICE_REFERENCE_FILE') or project / 'data' / 'voice' / 'reference-presets.json')
original = json.loads(profile.read_text(encoding='utf-8-sig'))
if not isinstance(original, list) or not all(isinstance(t, dict) and isinstance(t.get('seat'), int) and 1 <= t['seat'] <= 6 and isinstance(t.get('spoken'), str) and isinstance(t.get('key'), str) and re.fullmatch(r'[a-f0-9]{64}', t['key']) for t in original):
    raise RuntimeError('Invalid local voice reference profile')
refs={i:[t for t in original if refpath(t).exists() and t['seat']==i] for i in range(1,7)}
if not all(refs.values()):
    raise RuntimeError('Local voice references must include all six seats')
def rms_frames(x):
    n=240
    return np.mean(x[:len(x)//n*n].reshape(-1,n)**2,axis=-1)**.5
def active_rms(x):
    v=rms_frames(x)
    return np.mean(v[v>v.max()*.045]**2)**.5
def clean(x,ref):
    if not np.all(np.isfinite(x)):raise RuntimeError('non-finite')
    x=sosfilt(butter(2,48,fs=24000,btype='highpass',output='sos'),x)
    env=rms_frames(x)
    active=np.flatnonzero(env>max(.0008,env.max()*.012))
    assert len(active)>5
    y=x[max(0,(active[0]-5)*240):min(len(x),(active[-1]+10)*240)]
    y=y*active_rms(ref)/active_rms(y)
    if abs(y).max()>.944:y=y*min(1,.944/abs(y).max())
    y[:160]*=np.linspace(0,1,160)
    y[-380:]*=np.linspace(1,0,380)
    return np.pad(y,(1200,3600))
def synth(t,seed,i,variant=0):
    prompt=refs[t['seat']][([0,0,0,1,2,0,0][t['seat']]+variant)%len(refs[t['seat']])]
    pid=prompt['key']
    if pid not in model.frontend.spk2info:
        model.add_zero_shot_spk('You are a helpful assistant.<|endofprompt|>'+prompt['spoken'],str(refpath(prompt)),pid)
    sd=seed*1337 + i+variant*198
    random.seed(sd)
    torch.manual_seed(sd)
    np.random.seed(sd)
    x=torch.cat([item['tts_speech'] for item in model.inference_zero_shot(t['spoken'],'','',zero_shot_spk_id=pid,text_frontend=False)],dim=-1).flatten().cpu().numpy()
    ref,sr=sf.read(refpath(prompt))
    assert sr==model.sample_rate==24000
    x=clean(x,ref)
    return x,prompt
def render_line(seat,text):
    spoken=re.sub(r'(\d)号',lambda m:'零一二三四五六七八九'[int(m[1])]+'号',text)
    key=hashlib.sha256(('cosyvoice-v3-flash-3char_%02d'%[10,2,8,3,7,6][seat-1]+spoken).encode()).hexdigest()
    t=dict(seat=seat,spoken=spoken,key=key)
    out=refpath(t)
    if out.is_file():return out
    for i in range(3):
        x,p=synth(t,77,int(key[:6],16),i)
        rate=len(re.findall('[一-龥]',spoken))/(len(x)/24000)
        if 1.9<rate<7.4:break
    tmp=out.with_suffix('.part.wav')
    sf.write(tmp,x,24000,subtype='PCM_16')
    tmp.replace(out)
    print('saved',seat,round(len(x)/24000,2),round(rate,2),flush=True)
    return out
