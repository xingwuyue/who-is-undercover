"""Limited local voice renderer, caches each spoken line once. No roles or word assignments."""
import os, asyncio, hashlib, re, sys, json, wave, contextlib
from pathlib import Path
from fastapi import FastAPI, Response, HTTPException, Request
import uvicorn
from cloud_voice import ROOT, RATE, MODEL, configuration, synthesize
VOICE = [10,2,8,3,7,6]
CACHE = ROOT / 'data' / 'voice'
CACHE.mkdir(exist_ok=True, parents=True)
app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
@app.middleware('http')
async def only_local(request: Request, next_request):
    if request.url.hostname not in {'localhost','127.0.0.1'} or 'origin' in request.headers or request.headers.get('sec-fetch-site')=='cross-site':
        return Response(status_code=403)
    return await next_request(request)

local_mode = os.environ.get('WD_VOICE_ENGINE')=='cosy-local'
if local_mode:
    from local_speech import render_line
slots = asyncio.Semaphore(1 if local_mode else 2)
locks = {}
def init():
    # Optionally use a designated workstation profile in memory only.
    source = os.environ.get('WD_VOICE_PROFILE')
    if source and not os.environ.get('DASHSCOPE_API_KEY'):
        with contextlib.suppress(Exception):
            os.environ['DASHSCOPE_API_KEY'] = json.loads(Path(source).read_text(encoding='utf-8-sig'))['api_key']
init()
def configured():
    if local_mode: return True
    try:
        return bool(configuration()['api_key'])
    except Exception:
        return False

async def render(seat, text):
    if not 1 <= seat <= 6 or not text.strip() or len(text)>160:
        raise HTTPException(400)
    voice = f'char_{VOICE[seat-1]:02d}'
    msg = re.sub(r'(\d)号', lambda m: '零一二三四五六七八九'[int(m[1])]+'号', text)
    key = hashlib.sha256((MODEL+'-3'+voice+msg).encode()).hexdigest()
    out = CACHE / (key+'.wav')
    if out.is_file():
        return out
    if os.environ.get('WD_VOICE_CACHE_ONLY')=='1':
        raise HTTPException(404)
    if not configured(): raise HTTPException(503)
    lock=locks.setdefault(key,asyncio.Lock())
    async with lock,slots:
        if out.is_file(): return out
        try:
            if local_mode:
                return await asyncio.to_thread(render_line,seat,msg)
            raw=bytearray()
            async for chunk in synthesize(voice,msg,'质疑' if '？' in msg else ''):
                if isinstance(chunk,bytes): raw.extend(chunk)
            if len(raw)<1200: raise RuntimeError()
            tmp = out.with_suffix('.tmp')
            with wave.open(str(tmp),'wb') as wav:
                wav.setparams((1,2,RATE,0,'NONE','not compressed'))
                wav.writeframes(raw)
            tmp.replace(out)
            return out
        except Exception as exc:
            print('voice unavailable',seat,type(exc).__name__, flush=True)
            raise HTTPException(502) from None

@app.get('/health')
def health():
    return {'app':'mask6-voice','engine':'cosy-local' if local_mode else 'cloud','ready':configured() and os.environ.get('WD_VOICE_CACHE_ONLY')!='1', 'cache':len(list(CACHE.glob('*.wav')))}
@app.post('/line')
async def line(request:dict):
    path=await render(int(request['seat']),str(request['text']))
    return Response(content=path.read_bytes(),media_type='audio/wav')
async def preheat(src):
    rows = [json.loads(l) for l in Path(src).read_text(encoding='utf-8-sig').splitlines() if l]
    rows=[x for x in rows if x.get('type') in ('say','ask','reply','guess')]
    async def play(x):
        text = '我猜是'+x['text']+'。' if x['type']=='guess' else x['text']
        path=await render(x['seat'],text)
        print(x['seat'],round((path.stat().st_size-44)/48000,2),path.name[:10],flush=True)
    await play(rows[0])
    await asyncio.gather(*(play(x) for x in rows[1:]))
if __name__=='__main__':
    if len(sys.argv)>1:
        asyncio.run(preheat(sys.argv[1]))
    else:
        uvicorn.run(app,host='127.0.0.1',port=int(os.environ.get('WD_VOICE_PORT','3918')),access_log=False,log_level='warning')
