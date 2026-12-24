"""Velvet, an original 16-bar loop for Mask6. Run locally with NumPy and FFmpeg.

No sample library, online generation, or intermediate files. Synthesizes at 48 kHz,
sums all performance and reverb tails modulo the cycle, and meters the final print.
"""
from pathlib import Path
import math
import os
import re
import subprocess
import wave

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "client/assets/audio/velvet.wav"
SR, BPM = 48000, 80
BEAT = 60 / BPM
N = round(SR * 64 * BEAT)
PI = np.pi
S = np.zeros((N, 2))
rng = np.random.default_rng(664810)
rr = rng.uniform


def clock(duration):
    return np.arange(round(SR * duration)) / SR


def hz(midi):
    return 440 * 2 ** ((midi - 69) / 12)


def note(beat, tone, gain, pan=0, drift=0.008):
    """Equal-power pan, timing scatter and circular handoff at the last sample."""
    start = round(SR * (beat * BEAT + rr(-drift, drift))) % N
    angle = (pan + 1) * PI / 4
    tone = tone[:, None] * (gain * rr(.955, 1.045) * np.array([math.cos(angle), math.sin(angle)]))
    n = min(N - start, len(tone))
    S[start:start+n] += tone[:n]
    S[:len(tone)-n] += tone[n:]


def noise(t, center, width, lowcut=0, hipass=3):
    freqs = np.fft.rfftfreq(t.size, 1 / SR)
    grams = np.exp(-.5 * ((freqs-center)/width)**2)
    if lowcut > 0:
        grams *= (1 - np.exp(-(freqs/lowcut)**hipass))
    x = np.fft.irfft(np.fft.rfft(rng.normal(size=t.size)) * grams, n=t.size)
    return x / x.std()


def damping(t, length, t60):
    z = np.maximum(0, t - length)
    return np.exp(-6.908 * z / t60)


def bass(pos, key, dur, gain=1):
    t = clock(dur * BEAT + .34)
    # String settles gently down after the pluck, fingerboard snap dies first.
    f = hz(key) * rr(.998, 1.002)
    cycle = 2*PI*f*(t + .00092*(1-np.exp(-38*t)))
    x = np.zeros_like(t)
    for i, amp in enumerate((1, .64, .33, .12, .18, .093, .035, .048, .037, .019, .011), 1):
        x += amp * np.cos(cycle*i*(1+1.5e-5*i*i) + .65) * np.exp(-(1.5+.58*i)*t)
    x += .15*noise(t,610,860,140)*np.exp(-54*t)
    x += .13*np.sin(2*PI*115*t)*np.exp(-10*t)
    x *= (1-np.exp(-240*t)) * damping(t, dur*BEAT, .25)
    note(pos,x,.68*gain,-.08)


def kick(pos, gain):
    t = clock(.46)
    x = np.sin(2*PI*(63*t+1.6*(1-np.exp(-38*t))))
    x += .035*noise(t,440,380)*np.exp(-85*t)
    note(pos, x*(1-np.exp(-530*t))*np.exp(-15*t), .31*gain)


def brush(pos, gain, push):
    t = clock(.48)
    z = .78*noise(t,1400,1270,440)+.31*noise(t,3750,1620,900)
    head = np.sin(2*PI*(191*t+.28*(1-np.exp(-60*t))))
    tap = (.68*z + .82*head) * (1-np.exp(-680*t))*np.exp(-30*t)
    whisk = .44*z*np.sin(PI*np.clip(t/.435,0,1))**1.65 * np.exp(-5*t)
    note(pos, tap+whisk, .135*gain, push)


def cymbal(pos, strength, length):
    t = clock(.92)
    x = noise(t,5320,1975,2400) + .28*noise(t,2950,370,1400)
    for f in (2137,2684,3437,4678,4944,5377,7124,8305):
        x += .127*np.sin(2*PI*f*t + rr(0,2*PI))
    x *= np.exp(-t/length)*(1-np.exp(-890*t))*damping(t,.61,.27)
    note(pos,x,.054*strength,.43)


def piano(pos, key, dur, gain):
    t = clock(dur*BEAT+.6)
    f=hz(key)*rr(.9993,1.0007)
    x=np.zeros_like(t)
    for i,val in enumerate((1,.48,.28,.24,.075,.021,.068,.028,.013,.011),1):
        ph = 2*PI*f*i*(1+i*i*.00013)**.5*t
        y = .54*np.sin(ph+.1) + .46*np.sin(ph*1.00165+.2)
        x += val*y*np.exp(-(.9+.52*i)*t)
    x += .043*noise(t,1220,1500,530)*np.exp(-47*t)
    x *= (1-np.exp(-240*t))*damping(t,dur*BEAT,.46)
    note(pos,x,.265*gain,-.31+(key-60)*.011)


def mallet(pos,key,dur,gain):
    t=clock(dur*BEAT+1.2)
    ph = 2*PI*t*hz(key)
    # Soft yarn mallet and gently rotating resonator shutters.
    x = np.sin(ph)*np.exp(-1.26*t)
    x += .105*np.sin(3.994*ph+.12)*np.exp(-5.8*t)
    x += .066*np.sin(9.85*ph)*np.exp(-27*t)
    x += .068*noise(t,1100,880,340)*np.exp(-98*t)
    x *= (1-np.exp(-250*t)) * (.92+.08*np.cos(t*2*PI*4.6)) * damping(t,dur*BEAT,1.05)
    note(pos, x,.36*gain,.29)
    note(pos+.67, x,.058*gain,-.54)


# Rootless close voicings: Dm9 / G13 / Gm9 / A7b9, wander through Bb and
# a half-diminished cadence, then back to the opening brush stroke.
changes = [
    (53,57,60,64), (53,59,62,64), (53,57,58,62), (55,58,61,65),
    (53,57,60,64), (52,57,60,64), (51,55,58,62), (51,55,57,62),
    (53,57,60,62), (53,57,60,64), (53,57,58,62), (53,59,63,68),
    (53,57,60,64), (55,58,62,65), (55,58,62,64), (55,58,61,64)
]
walk = [
    [(0,38,1.4),(2,45,.62),(3.65,44,.24)],
    [(0,43,.89),(1.66,38,.58),(2.93,35,.6)],
    [(0,31,1.52),(2,38,.67),(3.68,32,.21)],
    [(0,33,1.2),(2.02,40,.43),(3,37,.56)],
    [(0,38,.93),(1.65,45,.52),(2.68,38,.6)],
    [(0,36,1.3),(2,40,.71),(3.69,35,.22)],
    [(0,36,1.21),(2,43,.63),(3,36,.41)],
    [(0,41,.9),(1.67,39,.63),(3,35,.64)],
    [(0,34,1.55),(2,41,.8),(3.66,35,.26)],
    [(0,33,1.03),(1.68,40,.4),(2.67,36,.44)],
    [(0,31,1.57),(2,38,.83),(3.64,36,.31)],
    [(0,37,.8),(1.68,44,.42),(2.94,37,.63)],
    [(0,38,1.28),(2,45,.55),(3,41,.74)],
    [(0,40,1.26),(2,46,.71),(3.69,34,.24)],
    [(0,33,.91),(1.67,40,.64),(3,43,.7)],
    [(0,33,1.62),(2.7,36,.42),(3.55,37,.28)]
]
# Question, hesitation, reply. Breath between these cells is left for dialogue.
motif = [
    (0,.67,69,.6,.87),(0,1.67,72,.31,.61),(0,2,76,1.04,.74),
    (1,2.68,71,.53,.66),(1,3.33,69,.42,.64),
    (2,1,65,1.1,.82),(2,2.67,62,.63,.67),
    (3,2,61,1.2,.75),
    (4,.68,69,.55,.76),(4,1.68,72,.33,.58),(4,2,76,.58,.69),
    (5,.03,74,1.5,.71),(6,2.68,67,.36,.79),(6,3.05,70,.76,.61),
    (7,1.65,69,1.34,.78),
    (8,1.05,72,1.2,.8),(8,2.7,69,.38,.59),(8,3,65,.68,.74),
    (9,2,64,1.13,.66),(10,.69,69,.6,.77),(10,1.7,70,1.29,.76),
    (11,2.67,68,.52,.71),(11,3.33,65,.47,.63),
    (12,.65,64,.61,.75),(12,1.67,65,.29,.64),(12,2.03,69,1.5,.83),
    (13,2.66,67,.34,.66),(13,3,65,1.04,.69),
    (14,1.69,64,.46,.72),(14,2.69,62,.55,.7),
    (15,.03,61,1.43,.77)
]
comping = [
    [(.03,.67,.86),(1.69,.47,.52),(3.02,.5,.68)],
    [(.64,1.15,.8),(2.7,.53,.63)],
    [(.04,1.56,.81),(2.65,.63,.72)],
    [(.7,.38,.74),(1.67,.92,.71)],
]


def play():
    for bar, chord in enumerate(changes):
        b = bar*4
        for i,(delay,key,dur) in enumerate(walk[bar]):
            bass(b+delay,key,dur,1 if i==0 else .78 if delay<3.2 else .54)
        stamps = comping[bar%4]
        if bar==15: stamps=[(.04,1.72,.88)]
        for delay,dur,gain in stamps:
            for k,key in enumerate(chord):
                piano(b+delay+k*.009,key,dur,gain*(1 if k==3 else .78))
        kick(b,.74)
        if bar not in (3,15):
            kick(b+2,.43)
        if bar%4==1:
            kick(b+3.67,.32)
        for k in range(4):
            if bar==15 and k>1: break
            cymbal(b+k+.023,.88 if k%2 else .56,.11 if k%2 else .073)
            if k%2:
                brush(b+k+.033,rr(.83,1.08),-.29)
                cymbal(b+k+.69,.5,.071)
            else:
                brush(b+k+.19,.26,.05)
        if bar in (3,7,11):
            brush(b+3.7,.38,.17)
    for bar,offset,key,dur,gain in motif:
        mallet(bar*4+offset,key,dur,gain)


def room():
    dry=S.copy()
    # Circular convolution allows energy after the last note to continue in bar 1.
    f=np.fft.rfftfreq(N,1/SR)
    shape=(1-np.exp(-(f/42)**6))*np.exp(-(f/12200)**4)
    for i in range(2):
        t=clock(1.7)
        ir=noise(t,1750,2750,490) * np.exp(-4.45*t) * (1-np.exp(-38*t))
        ir[:int(.023*SR)]=0
        ir/=np.linalg.norm(ir)
        for ms,level in [(28,.41),(49,-.37),(85,.22),(138,-.16),(227,.19)]:
            ir[round(SR*(ms+rr(-6,6))/1000)]+=level
        common=dry[:,i]*.58 + dry[:,1-i]*.42
        wet=np.fft.rfft(ir,n=N)*np.fft.rfft(common)
        S[:,i]=np.fft.irfft(shape*(np.fft.rfft(dry[:,i])+.253*wet),n=N)
    S[:]=np.tanh(S*.92)


def meter(track):
    process=subprocess.run(['ffmpeg','-nostdin','-hide_banner','-f','f32le','-ar',str(SR),'-ac','2',
             '-i','pipe:0','-af','ebur128=peak=true','-f','null',os.devnull],
             input=track.astype('<f4').tobytes(),stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,check=True)
    log=process.stderr.decode(errors='replace').split('Summary:')[-1]
    return [float(re.search(expr,log).group(1)) for expr in
            (r'I:\s+(-?[\d.]+) LUFS',r'Peak:\s+(-?[\d.]+) dBFS')]


if __name__=='__main__':
    play()
    room()
    integrated, peak = meter(S)
    S*=10**(min(-19-integrated, -1.5-peak)/20)
    sample=(np.clip(S,-.999,.999)*32767).round().astype('<i2')
    OUT.parent.mkdir(exist_ok=True,parents=True)
    with wave.open(str(OUT),'wb') as w:
        w.setparams((2,2,SR,N,'NONE','NONE'))
        w.writeframes(sample.tobytes())
    print('Velvet, duration',N/SR,'s. LUFS / dBTP:',meter(sample/32767.))
    print('Boundary step:',sample[0]-sample[-1], 'RMS step:',np.diff(sample,axis=0).std(axis=0))
