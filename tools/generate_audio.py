#!/usr/bin/env python3
"""Procedural sound generator for Mortal Clash.

Synthesizes all SFX with the standard library only (wave/math/random),
so the game needs no external audio assets. Re-run anytime:

    python3 tools/generate_audio.py

Output: audio/*.wav  (22050 Hz, 16-bit mono)
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
random.seed(1337)


def clamp(x):
    return max(-1.0, min(1.0, x))


class Track:
    """Tiny helper: a sample buffer with simple one-pole lowpass lines."""

    def __init__(self, dur):
        self.n = int(SR * dur)
        self.buf = [0.0] * self.n
        self._lp_state = 0.0

    def add(self, i, v):
        if 0 <= i < self.n:
            self.buf[i] += v

    def tone(self, f0, f1, dur, vol, decay=4.0, wave="sine", start=0.0, attack=0.004):
        s = int(start * SR)
        n = int(dur * SR)
        phase = 0.0
        for k in range(n):
            t = k / SR
            f = f0 + (f1 - f0) * (k / max(1, n))
            phase += 2.0 * math.pi * f / SR
            if wave == "sine":
                v = math.sin(phase)
            elif wave == "saw":
                v = 2.0 * ((phase / (2.0 * math.pi)) % 1.0) - 1.0
            elif wave == "square":
                v = 1.0 if math.sin(phase) >= 0 else -1.0
            else:
                v = math.sin(phase)
            env = math.exp(-decay * t / max(dur, 0.001) * 1.6)
            a = min(1.0, t / max(attack, 0.0001))
            self.add(s + k, v * vol * env * a)

    def noise(self, dur, vol, decay=4.0, start=0.0, cutoff=0.25, sweep_to=None, attack=0.002):
        s = int(start * SR)
        n = int(dur * SR)
        lp = self._lp_state
        for k in range(n):
            t = k / SR
            c = cutoff if sweep_to is None else cutoff + (sweep_to - cutoff) * (k / max(1, n))
            lp += c * (random.uniform(-1.0, 1.0) - lp)
            env = math.exp(-decay * t / max(dur, 0.001) * 1.4)
            a = min(1.0, t / max(attack, 0.0001))
            self.add(s + k, lp * 3.2 * vol * env * a)
        self._lp_state = lp

    def save(self, name):
        peak = max((abs(x) for x in self.buf), default=1.0)
        gain = 0.92 / peak if peak > 0 else 1.0
        os.makedirs(OUT, exist_ok=True)
        path = os.path.join(OUT, name)
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            frames = b"".join(struct.pack("<h", int(clamp(x * gain) * 32767)) for x in self.buf)
            w.writeframes(frames)
        print("wrote", path, len(self.buf), "samples")


def make_punch():
    t = Track(0.20)
    t.tone(170, 52, 0.16, 0.9, decay=5.0)
    t.noise(0.09, 0.55, decay=6.0, cutoff=0.35)
    t.save("punch.wav")


def make_kick():
    t = Track(0.30)
    t.tone(115, 38, 0.26, 1.0, decay=4.2)
    t.noise(0.14, 0.5, decay=5.0, cutoff=0.22)
    t.save("kick.wav")


def make_whoosh():
    t = Track(0.24)
    # rising then falling noise sweep, bell-shaped envelope via two halves
    t.noise(0.12, 0.5, decay=1.2, cutoff=0.06, sweep_to=0.5)
    t.noise(0.14, 0.5, decay=3.5, cutoff=0.5, sweep_to=0.08, start=0.10)
    t.save("whoosh.wav")


def make_block():
    t = Track(0.16)
    t.tone(1150, 620, 0.12, 0.5, decay=7.0)
    t.tone(2280, 1500, 0.09, 0.28, decay=9.0)
    t.noise(0.05, 0.35, decay=9.0, cutoff=0.6)
    t.save("block.wav")


def make_fireball():
    t = Track(0.40)
    t.tone(320, 85, 0.36, 0.5, decay=2.6, wave="saw")
    t.noise(0.38, 0.65, decay=2.4, cutoff=0.12, sweep_to=0.45, attack=0.03)
    t.save("fireball.wav")


def make_proj_hit():
    t = Track(0.30)
    t.tone(220, 45, 0.26, 0.95, decay=4.5)
    t.noise(0.22, 0.8, decay=4.0, cutoff=0.3, sweep_to=0.06)
    t.save("proj_hit.wav")


def make_boom():
    t = Track(1.0)
    t.tone(95, 26, 0.95, 1.0, decay=2.2)
    t.noise(0.85, 0.7, decay=2.6, cutoff=0.16, sweep_to=0.03, attack=0.004)
    t.tone(55, 24, 0.9, 0.7, decay=2.0, start=0.02)
    t.save("boom.wav")


def make_bell():
    t = Track(1.6)
    for f, v in ((659.0, 0.55), (988.0, 0.34), (1318.0, 0.22), (1976.0, 0.12)):
        t.tone(f, f * 0.995, 1.5, v, decay=2.2)
    t.noise(0.03, 0.25, decay=8.0, cutoff=0.5)
    t.save("bell.wav")


def make_drum():
    t = Track(0.35)
    t.tone(150, 58, 0.3, 0.95, decay=4.0)
    t.noise(0.1, 0.4, decay=5.0, cutoff=0.25)
    t.save("drum.wav")


def make_click():
    t = Track(0.10)
    t.tone(520, 880, 0.09, 0.4, decay=5.0)
    t.save("click.wav")


def make_sweep():
    t = Track(0.26)
    t.noise(0.2, 0.6, decay=3.0, cutoff=0.5, sweep_to=0.08)
    t.tone(120, 45, 0.2, 0.8, decay=4.5, start=0.04)
    t.save("sweep.wav")


def make_jump():
    t = Track(0.16)
    t.noise(0.08, 0.3, decay=1.5, cutoff=0.08, sweep_to=0.35)
    t.noise(0.1, 0.3, decay=4.0, cutoff=0.35, sweep_to=0.1, start=0.06)
    t.save("jump.wav")


def make_fatality():
    t = Track(2.6)
    # dark minor swell + sub boom
    for f in (110.0, 130.81, 164.81, 220.0):
        t.tone(f, f * 0.998, 2.4, 0.30, decay=0.7, wave="saw", start=0.15, attack=0.45)
        t.tone(f * 2.0, f * 2.0, 2.2, 0.10, decay=0.9, start=0.15, attack=0.5)
    t.tone(90, 26, 1.4, 0.9, decay=2.0, start=0.0)
    t.noise(0.7, 0.45, decay=2.4, cutoff=0.2, sweep_to=0.04, start=0.05)
    t.save("fatality.wav")


def make_ambient():
    dur = 5.0
    t = Track(dur)
    lp = 0.0
    raw = []
    for _ in range(t.n):
        lp += 0.04 * (random.uniform(-1.0, 1.0) - lp)
        raw.append(lp * 1.4)
    # crossfade tail into head for a seamless loop
    fade = int(0.7 * SR)
    for i in range(fade):
        a = i / fade
        raw[i] = raw[i] * a + raw[t.n - fade + i] * (1.0 - a)
    t.buf = raw
    t.save("ambient.wav")


if __name__ == "__main__":
    make_punch(); make_kick(); make_whoosh(); make_block(); make_fireball()
    make_proj_hit(); make_boom(); make_bell(); make_drum(); make_click()
    make_sweep(); make_jump(); make_fatality(); make_ambient()
    print("done")
