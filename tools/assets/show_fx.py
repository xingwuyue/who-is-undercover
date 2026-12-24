"""Three original theatre cues for Mask6.  Run with NumPy and FFmpeg.

Audio is synthesized and metered in memory. The only outputs are the stereo
48 kHz PCM files sting.wav, ballot.wav and reveal.wav. No sample libraries.
"""
import math
import os
from pathlib import Path
import re
import subprocess
import wave

import numpy as np

SR = 48000
TAU = math.tau
OUT = Path(__file__).resolve().parents[2] / "client/assets/audio"


def timebase(length):
    return np.arange(round(SR * length)) / SR


def hz(key):
    return 440 * 2 ** ((key - 69) / 12)


def ramp(t, duration):
    return .5 - .5 * np.cos(math.pi * np.clip(t / duration, 0, 1))


def envelope(t, attack, release):
    return ramp(t, attack) * ramp(t[::-1], release)


def meter(track):
    cmd = ['ffmpeg', '-nostdin', '-hide_banner', '-nostats', '-f', 'f32le',
           '-ar', str(SR), '-ac', '2', '-i', 'pipe:0', '-af', 'ebur128=peak=true',
           '-f', 'null', os.devnull]
    proc = subprocess.run(cmd, input=track.astype('<f4').tobytes(),
                          stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, check=True)
    report = proc.stderr.decode(errors='replace').split("Summary:")[-1]
    return [float(re.search(k, report).group(1))
            for k in (r'I:\s+(-?[\d.]+) LUFS', r'Peak:\s+(-?[\d.]+) dBFS')]


class Cue:
    def __init__(self, name, duration, seed):
        self.name = name
        self.t = timebase(duration)
        self.s = np.zeros((len(self.t), 2))
        self.rng = np.random.default_rng(seed)

    def noise(self, t, freq, width, cutoff):
        f = np.fft.rfftfreq(len(t), 1 / SR)
        shape = np.exp(-.5 * ((f - freq) / width)**2) * (1 - np.exp(-(f / cutoff)**4))
        n = np.fft.irfft(np.fft.rfft(self.rng.normal(size=len(t))) * shape, n=len(t))
        return n / np.std(n)

    def play(self, start, mono, gain, pan=0):
        angle = (pan + 1) * TAU / 8
        index = round(start * SR)
        tail = self.s[index:index+len(mono)]
        tail += mono[:len(tail), None] * gain * np.array([math.cos(angle), math.sin(angle)])

    def pizz(self, start, key, length, velocity, pan=-.14):
        # A string slips under the fingertip, then settles into the bridge.
        t = timebase(length)
        ph = TAU * hz(key) * (t + .0008 * (1 - np.exp(-48 * t)))
        x = np.zeros_like(t)
        for k, a in enumerate([1, .72, .39, .19, .10, .13, .09, .08, .06, .025, .016], 1):
            x += a * np.sin(ph * k * (1 + .000012 * k**2) + .38) * np.exp(-(4 + k * 1.5) * t)
        x += .122 * self.noise(t, 830, 840, 320) * np.exp(-100 * t)
        self.play(start, x * envelope(t, .003, .09), velocity, pan)

    def horn(self, start, key, length, velocity, pan, bend=.045):
        # Curved scoop, subtle breath and a moving resonant mute.
        t = timebase(length)
        f = hz(key) * self.rng.uniform(.998, 1.002)
        ph = TAU * f * (t - bend * .036 * (1 - np.exp(-t / .036))
                        + .00007 * np.cos(TAU * 5.37 * t) * ramp(t, .12))
        shape = ramp(t, .053) * ramp(t[::-1], length * .65)
        center = 650 + 550 * shape
        x = np.zeros_like(t)
        for k in range(1, 21):
            reson = .27 + 1.15 * np.exp(-.5 * ((k*f-center) / 437)**2)
            harmon = np.exp(-(k*f / 2950)**2) / k**.87
            x += harmon * reson * np.sin(k * ph + .04 * k**2) * (1 if k % 2 else .78)
        x += .025 * self.noise(t, 1150, 770, 450) * (.36 + .64 * np.exp(-24*t))
        self.play(start, x * envelope(t, .017, min(.125, length * .42)), velocity, pan)

    def bell(self, start, key, length, velocity, pan):
        t = timebase(length)
        p = TAU * t * hz(key)
        x = np.sin(p) * np.exp(-4.5*t) + .103 * np.sin(4.025*p) * np.exp(-15*t)
        x += .058 * np.sin(9.54*p + .32) * np.exp(-43*t)
        x += .045 * self.noise(t, 1430, 688, 660) * np.exp(-70*t)
        self.play(start, x * envelope(t, .004, .12), velocity, pan)

    def drum(self, start, root, velocity, pan=0, depth=1.0):
        # Low felt mallet. Inharmonic membrane modes help on phone speakers.
        t = timebase(.48)
        p = TAU * (root * t + depth * 1.31 * (1 - np.exp(-45 * t)))
        x = np.zeros_like(t)
        for ratio, a, decay in [(1, 1, 11), (1.596, .45, 18), (2.13, .299, 23),
                                (2.87, .19, 33), (3.6, .114, 43)]:
            x += a * np.sin(ratio*p) * np.exp(-decay*t)
        x += .085 * self.noise(t, 520, 355, 243) * np.exp(-56*t)
        self.play(start, x * envelope(t, .004, .08), velocity, pan)

    def brush(self, start, length, velocity, pan, swell=False):
        t = timebase(length)
        x = .69 * self.noise(t, 1550, 1200, 625) + .34 * self.noise(t, 4800, 1550, 1700)
        x *= np.exp(-4 * (1 - t/length if swell else t/length))
        self.play(start, x * envelope(t, .005, .024), velocity, pan)

    def print(self, target, fade, warmth=1):
        n = self.t.size
        dry = self.s
        mix = np.zeros_like(dry)
        for i in range(2):
            # Non-circular early reflections and dense, dark stage return.
            t = timebase(.65)
            ir = self.noise(t, 1300, 1920, 225) * np.exp(-10*t) * ramp(t, .039)
            ir[:round(.021 * SR)] = 0
            ir /= np.linalg.norm(ir)
            for ms, gain in [(28, .59), (46, -.43), (62, .31), (89, -.24), (123, .18)]:
                ir[round(SR * (ms + self.rng.uniform(-4, 4)) / 1000)] += gain
            source = .69 * dry[:, i] + .31 * dry[:, 1-i]
            size = n + len(ir)
            freq = np.fft.rfftfreq(size, 1 / SR)
            filt = (1 - np.exp(-(freq/37)**6)) * np.exp(-(freq / (8600 * warmth))**4)
            wet = np.fft.rfft(source, size) * np.fft.rfft(ir, size)
            mix[:, i] = np.fft.irfft(filt * (.20 * wet + np.fft.rfft(dry[:, i], size)), size)[:n]
        mix = np.tanh(mix * 1.65) * envelope(self.t, .003, fade)[:, None]
        loud, peak = meter(mix)
        mix *= 10 ** (min(target - loud, -3.2 - peak)/20)
        pcm = np.round(mix * 32767).astype('<i2')
        assert not np.any(pcm[[0, -1]]) and np.max(np.abs(mix)) < .76
        with wave.open(str(OUT / (self.name + '.wav')), 'wb') as w:
            w.setparams((2, 2, SR, n, 'NONE', 'NONE'))
            w.writeframes(pcm.tobytes())
        loud, peak = meter(pcm / 32768)
        print(f'{self.name}: {n/SR:.3f} s, {loud:.1f} LUFS, {peak:.1f} dBTP')


def sting():
    s = Cue('sting', .6, 1076)
    # Crooked question on A7(b9): a raised eyebrow in two short strokes.
    s.pizz(.004, 45, .31, .63)
    s.drum(.004, 79, .27)
    s.horn(.009, 55, .17, .35, -.31, .074)
    s.pizz(.190, 46, .34, .61)
    s.horn(.194, 61, .28, .45, .14, .106)
    s.bell(.21, 70, .34, .19, .37)
    s.print(-16.5, .09)


def ballot():
    s = Cue('ballot', 3.5, 1077)
    # Rubato accelerando with a quieter second heart sound.
    for i, pos in enumerate([.018, .746, 1.381, 1.93, 2.39, 2.79, 3.128]):
        progress = i / 6
        strength = .47 + .39 * progress
        s.drum(pos, 73.42 + progress*2.7, strength)
        s.drum(pos + .152 - progress*.047, 105.4, strength*.57, .12, .71)
        s.brush(pos, .13, .026 + .018 * progress, -.26)
    # Small airy crescendo, then leave space for the reveal.
    s.brush(1.55, 1.56, .056, -.35, True)
    s.brush(2.75, .372, .048, .34, True)
    s.print(-17.2, .15, .78)


def reveal():
    s = Cue('reveal', 2.5, 1078)
    # Swing pickup, then a spread Dm6/9 above the tonic. 80 BPM.
    for start, key, v in [(.004, 33, .61), (.26, 40, .49), (.503, 37, .49), (.748, 38, .74),
                          (1.27, 45, .34), (1.497, 38, .48)]:
        s.pizz(start, key, .55, v)
    for start, chord, length, v in [
            (.015, [49, 55, 64], .172, .52),
            (.247, [52, 58, 67], .169, .47),
            (.505, [55, 61, 70], .175, .46),
            (.747, [53, 57, 62, 69], .49, .61),
            (1.376, [52, 57, 65], .124, .38),
            (1.501, [50, 53, 59, 64], .53, .46)]:
        for k, key in enumerate(chord):
            s.horn(start + k*.004, key, length, v * (.89 + k*.05), -.48 + k*.31)
    for i, key in enumerate([62, 65, 69, 72, 76, 81, 79, 76, 74]):
        s.bell(.767 + i*.09375, key, .84, .207 + .023*(i%3), .45 - i*.098)
    s.drum(.007, 82, .38)
    s.drum(.74, 73, .60)
    s.drum(1.496, 73, .43)
    s.brush(.247, .442, .134, .34, True)
    s.brush(.762, .98, .156, -.35)
    s.brush(1.504, .81, .11, .4)
    s.print(-15.5, .215)


if __name__ == '__main__':
    sting()
    ballot()
    reveal()

