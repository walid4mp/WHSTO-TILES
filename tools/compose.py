#!/usr/bin/env python3
"""Composes the WHSTO TILES songs and derives tile charts from the same notes.

Every song is either an original written for WHSTO or a new performance of a public
domain piece. Because charts come from the score, tiles and audio share one timeline.
Usage: python3 tools/compose.py [--charts] [song_id ...]   (needs numpy, scipy, ffmpeg)
"""
import json, os, subprocess, sys, tempfile
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy.signal import butter, lfilter, fftconvolve
from scipy.io import wavfile

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEAD_IN = 2.0  # silence before bar 1, so the first tiles have time to travel

hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)
def filt(x, f, kind='low', o=2):
    b, a = butter(o, np.clip(np.array(f) / (SR / 2), 1e-4, .99), kind)
    return lfilter(b, a, x)
def env(n, a, d, s, r):
    t = np.arange(n) / SR; L = n / SR
    e = np.minimum(t / max(a, 1e-4), 1) * (s + (1 - s) * np.exp(-np.maximum(t - a, 0) / max(d, 1e-3)))
    return e * np.clip((L - t) / max(r, 1e-3), 0, 1)
def saw(f, n, ph=0):
    p = (np.arange(n) * f / SR + ph) % 1; dt = f / SR
    y = 2 * p - 1
    m = p < dt; q = p[m] / dt; y[m] -= q + q - q * q - 1
    m = p > 1 - dt; q = (p[m] - 1) / dt; y[m] -= q * q + q + q + 1
    return y

def piano(m, d, v):
    n = int((d + 1.1) * SR); t = np.arange(n) / SR; f = hz(m); y = np.zeros(n)
    for k in range(1, 13):
        fk = f * k * np.sqrt(1 + .0004 * k * k)
        if fk > 15000: break
        y += np.sin(2 * np.pi * fk * t + k) * (1 / k ** 1.25) * np.exp(-t * (1.1 + .55 * k) * (f / 260) ** .45)
    y += filt(np.random.randn(n), [300, 3000], 'band') * np.exp(-t * 90) * .12
    rel = np.where(t > d, np.exp(-(t - d) * 7), 1)
    return y * rel * np.minimum(t / .002, 1) * v * .5
def pluck(m, d, v):
    n = int((d + .35) * SR); f = hz(m); y = sum(saw(f * x, n, p) for x, p in ((1, 0), (1.006, .3), (.994, .6)))
    lo = filt(y, min(f * 3, 9000)); hi = filt(y, min(f * 9, 15000)); t = np.arange(n) / SR
    return (lo + (hi - lo) * np.exp(-t * 9)) * env(n, .003, .28, .35, .3) * v * .26
def oud(m, d, v):
    n = int(max(d + .5, .9) * SR); f = hz(m); N = max(2, int(SR / f)); rng = np.random.RandomState(m)
    ex = filt(rng.uniform(-1, 1, N), 5200, o=1); x = np.zeros(n); x[:N] = ex
    a = np.zeros(N + 2); a[0] = 1; g = .9965 ** (220 / f + .4); a[N] = -.5 * g; a[N + 1] = -.5 * g
    y = lfilter([1], a, x); t = np.arange(n) / SR
    y = y + .5 * filt(y, [180, 420], 'band')
    return y / (np.abs(y).max() + 1e-9) * np.clip((n / SR - t) / .3, 0, 1) * v * .62
def bell(m, d, v):
    n = int((d + .9) * SR); t = np.arange(n) / SR; f = hz(m)
    return np.sin(2 * np.pi * f * t + 2.2 * np.exp(-t * 5) * np.sin(2 * np.pi * f * 3.01 * t)) * np.exp(-t * 3.2) * np.clip((n / SR - t) / .1, 0, 1) * v * .45
def bass(m, d, v):
    n = int(d * SR); f = hz(m); t = np.arange(n) / SR
    y = np.sin(2 * np.pi * f * t) + .55 * filt(saw(f, n) + saw(f * 1.004, n, .4), 520)
    return np.tanh(y * 1.2) * env(n, .004, .25, .6, .04) * v * .5
def pad(m, d, v):
    n = int((d + .4) * SR); f = hz(m)
    return filt(sum(saw(f * x, n, p) for x, p in ((1, .1), (1.008, .5), (.992, .8))), 1500) * env(n, .18, 1, .8, .5) * v * .1
def ney(m, d, v):
    n = int((d + .25) * SR); t = np.arange(n) / SR; f = hz(m); rng = np.random.RandomState(m)
    ph = 2 * np.pi * f * (t - .0035 * np.minimum(t / .5, 1) * np.cos(2 * np.pi * 5.2 * t) / 5.2)
    y = np.sin(ph) + .42 * np.sin(2 * ph) + .2 * np.sin(3 * ph) + .07 * np.sin(4 * ph)
    air = filt(rng.randn(n), [min(f * 1.5, 6000), min(f * 5, 12000)], 'band')
    return (y + air * (.12 + .9 * np.exp(-t * 45))) * env(n, .008, .3, .75, .2) * v * .42
def marimba(m, d, v):
    n = int(.9 * SR); t = np.arange(n) / SR; f = hz(m)
    y = np.sin(2 * np.pi * f * t) * np.exp(-t * 5) + .5 * np.sin(2 * np.pi * f * 3.93 * t) * np.exp(-t * 16) + .22 * np.sin(2 * np.pi * min(f * 9.2, 16000) * t) * np.exp(-t * 40)
    return y * np.minimum(t / .001, 1) * np.clip((.9 - t) / .1, 0, 1) * v * .75
def lead(m, d, v):
    """Seven detuned saws: the big festival sound."""
    n = int((d + .22) * SR); f = hz(m); t = np.arange(n) / SR
    y = sum(saw(f * x, n, p) * g for x, p, g in ((1, 0, 1), (1.005, .3, .8), (.995, .6, .8), (1.011, .15, .6), (.989, .45, .6), (1.018, .75, .4), (.982, .9, .4)))
    lo, hi = filt(y, min(f * 5, 9000)), filt(y, 13000); y = lo + (hi - lo) * (.35 + .65 * np.exp(-t * 7))
    return filt(y, 160, 'high') * env(n, .003, .22, .62, .18) * v * .2
def brass(m, d, v):
    n = int((d + .15) * SR); f = hz(m); t = np.arange(n) / SR; y = saw(f, n) + saw(f * 1.004, n, .4) + .5 * saw(f * 2, n, .2)
    lo, hi = filt(y, min(f * 2.5, 6000)), filt(y, min(f * 9, 13000)); return np.tanh((lo + (hi - lo) * np.exp(-t * 5)) * .9) * env(n, .005, .2, .7, .12) * v * .42
def cow(m, d, v):
    n = int(.42 * SR); f = hz(m); t = np.arange(n) / SR; sq = lambda q: np.sign(np.sin(2 * np.pi * q * t))
    y = filt(sq(f) + .8 * sq(f * 1.504), [f * .8, min(f * 6, 12000)], 'band'); return np.tanh(y * 1.6) * (np.exp(-t * 28) * .6 + np.exp(-t * 7) * .55) * np.clip((.42 - t) / .06, 0, 1) * v * .5
def reese(m, d, v):
    n = int(d * SR); f = hz(m); y = saw(f, n) + saw(f * 1.012, n, .3) + saw(f * .988, n, .7); t = np.arange(n) / SR
    return (np.tanh(filt(y, 900) * 1.3) * .6 + np.sin(2 * np.pi * f * t) * .8) * env(n, .003, .3, .75, .03) * v * .5
def chip(m, d, v):
    """A 25% pulse wave with late vibrato: old game consoles."""
    n = int((d + .05) * SR); t = np.arange(n) / SR; f = hz(m); ph = f * (t - .0025 * np.clip((t - .12) / .2, 0, 1) * np.cos(2 * np.pi * 6 * t) / 6)
    y = sum(np.sin(np.pi * k * .25) / k * np.cos(2 * np.pi * k * ph) for k in range(1, 24) if k * f < 16000)
    return y * env(n, .002, .12, .6, .03) * v * .62
def mizmar(m, d, v):
    """Reed pipe of the wedding band: nasal, loud, with a small scoop into each note."""
    n = int((d + .06) * SR); t = np.arange(n) / SR; f = hz(m); ph = f * (t - .012 * np.exp(-t * 40) - .003 * np.cos(2 * np.pi * 6.5 * t) / 6.5)
    y = sum(a * np.sin(2 * np.pi * k * ph) for k, a in enumerate((.55, .8, 1, .85, .6, .5, .32, .2, .14, .1), 1) if k * f < 15000)
    return np.tanh(y * .6) * env(n, .012, .3, .85, .04) * v * .5
def logdrum(m, d, v):
    n = int(max(d, .3) * SR); t = np.arange(n) / SR; f = hz(m); ph = 2 * np.pi * (f * t + f * .9 / 30 * (1 - np.exp(-t * 30)))
    return np.tanh((np.sin(ph) + .35 * np.sin(2 * ph) * np.exp(-t * 14)) * 1.5) * np.exp(-t * 4.5) * env(n, .003, 1, 1, .04) * v * .85
def growl(m, d, v):
    """Dubstep bass: a saw whose brightness wobbles in time."""
    n = int(d * SR); t = np.arange(n) / SR; f = hz(m); y = saw(f, n) + saw(f * 1.01, n, .4) + np.sign(np.sin(2 * np.pi * f * t)) * .5
    lo, hi = filt(y, 260), filt(y, 3800); w = .5 - .5 * np.cos(2 * np.pi * t * 7.0)
    return (np.tanh((lo + (hi - lo) * w) * 1.1) * .62 + np.sin(2 * np.pi * f * t) * .7) * env(n, .004, .4, .85, .03) * v * .5
def vox(m, d, v):
    """Sung "ah": a buzzing source through vowel formants, sliding up into the note."""
    n = int((d + .08) * SR); t = np.arange(n) / SR; f = hz(m); ph = f * (t - .02 * np.exp(-t * 30) - .004 * np.clip((t - .15) / .2, 0, 1) * np.cos(2 * np.pi * 5.5 * t) / 5.5)
    form = lambda q: sum(a * np.exp(-((q - c) / w) ** 2) for c, w, a in ((720, 180, 1), (1180, 220, .8), (2700, 420, .4), (3500, 500, .22))) + .1
    y = sum(form(k * f) * np.sin(2 * np.pi * k * ph + k * k * .7) / k ** .35 for k in range(1, 30) if k * f < 7000)
    return y * env(n, .015, .25, .8, .07) * v * .5
def guitar(m, d, v):
    """Power chord through a driven amp."""
    n = int((d + .05) * SR); t = np.arange(n) / SR; y = sum(a * saw(hz(m + k) * q, n, k * .03) for k, a, q in ((0, 1, 1), (0, .7, 1.004), (7, .7, 1), (-12, .6, 1)))
    y = np.tanh(filt(y, 3200) * (2.6 * np.exp(-t * 1.6) + .7)); return filt(filt(y, 4600), 110, 'high') * env(n, .003, .4, .8, .04) * v * .42
def accordion(m, d, v):
    """Two reeds a little apart, so they beat like the accordion of rai."""
    n = int((d + .05) * SR); t = np.arange(n) / SR; f = hz(m); y = 0
    for q, a in ((1, 1), (1.009, .8), (2.003, .35)): y = y + a * sum(np.sin(2 * np.pi * k * f * q * t + k) / k ** .9 for k in (1, 2, 3, 4, 5, 6, 7, 9, 11) if k * f * q < 11000)
    return y * env(n, .018, .3, .88, .04) * v * .23
def steel(m, d, v):
    n = int(max(d, .45) * SR); t = np.arange(n) / SR; f = hz(m)
    y = np.sin(2 * np.pi * f * t + .5 * np.exp(-t * 25) * np.sin(2 * np.pi * f * 3.98 * t)) + .55 * np.sin(2 * np.pi * f * 2.003 * t + 1) * np.exp(-t * 3) + .25 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 7)
    return y * np.exp(-t * 4.2) * env(n, .002, 1, 1, .05) * v * .6
def strings(m, d, v):
    """A small string section: many bows, none quite in tune, swelling into the note."""
    n = int((d + .12) * SR); t = np.arange(n) / SR; f = hz(m); vib = .0035 * np.sin(2 * np.pi * 5.8 * t) * np.clip((t - .12) / .2, 0, 1)
    y = sum(saw(f * q, n, q * 7 % 1) for q in (.994, .998, 1, 1.003, 1.007)) * .22 + .3 * saw(f * 2.001, n, .3) * (1 + 40 * vib)
    return filt(filt(y, 5200), 160, 'high') * env(n, .035, .3, .88, .11) * v * .62
def sax(m, d, v):
    n = int((d + .05) * SR); t = np.arange(n) / SR; f = hz(m); ph = f * (t - .012 * np.exp(-t * 26) - .0045 * np.clip((t - .2) / .2, 0, 1) * np.cos(2 * np.pi * 5.2 * t) / 5.2)
    form = lambda q: 1 / (1 + (q / 1500) ** 2) + .55 * np.exp(-((q - 1350) / 420) ** 2) + .25 * np.exp(-((q - 2900) / 600) ** 2)
    y = sum(form(k * f) * np.sin(2 * np.pi * k * ph + .6 * k) * (1.15 if k % 2 else .8) for k in range(1, 20) if k * f < 9000)
    y = np.tanh(y * 1.1) + filt(np.random.randn(n), 2600) * .05 * (np.exp(-t * 18) + .25); return y * env(n, .012, .2, .82, .05) * v * .5
def organ(m, d, v):
    n = int((d + .04) * SR); t = np.arange(n) / SR; f = hz(m); y = sum(a * np.sin(2 * np.pi * f * k * t + .25 * np.sin(2 * np.pi * 6.4 * t + k)) for k, a in ((.5, .6), (1, 1), (1.5, .35), (2, .7), (3, .4), (4, .4), (6, .18), (8, .2)) if f * k < 12000)
    return (y + np.random.randn(n) * .25 * np.exp(-t * 300)) * env(n, .004, .1, .95, .035) * v * .27
def kalimba(m, d, v):
    n = int(max(d, .7) * SR); t = np.arange(n) / SR; f = hz(m)
    y = np.sin(2 * np.pi * f * t) * np.exp(-t * 4.5) + .3 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t * 7) + .35 * np.sin(2 * np.pi * min(f * 5.4, 9000) * t) * np.exp(-t * 28) + .12 * np.random.randn(n) * np.exp(-t * 220)
    return y * env(n, .001, 1, 1, .08) * v * .85
def mandole(m, d, v):
    """Doubled metal strings; long notes are picked again and again, as in chaabi."""
    n = int((d + .15) * SR); y = np.zeros(n); f = hz(m); step = .115 if d > .4 else d + 1; at = 0.
    while at < d - .05 or at == 0:
        k = int(at * SR); q = np.arange(n - k) / SR; y[k:] += (1 if at == 0 else .62) * sum(np.sin(2 * np.pi * f * h * s * q + h) * np.exp(-q * (3.5 + h * 1.6)) / h ** .85 for s in (1, 1.004) for h in range(1, 13) if f * h < 10000) * .5; at += step
    return np.tanh(y * .9) * env(n, .001, 1, 1, .1) * v * .75
def gasba(m, d, v):
    """The breathy reed flute of the Aures."""
    n = int((d + .06) * SR); t = np.arange(n) / SR; f = hz(m); ph = f * (t - .02 * np.exp(-t * 22) - .008 * np.cos(2 * np.pi * 6.2 * t) / 6.2); y = np.sin(2 * np.pi * ph) + .55 * np.sin(4 * np.pi * ph) + .4 * np.sin(6 * np.pi * ph) + .15 * np.sin(8 * np.pi * ph)
    air = filt(filt(np.random.randn(n), 5200), 900, 'high'); return (np.tanh(y * .9) + air * (.22 + .3 * np.exp(-t * 14))) * env(n, .02, .2, .86, .05) * v * .52
VOICE = dict(strings=strings, sax=sax, organ=organ, kalimba=kalimba, mandole=mandole, gasba=gasba, vox=vox, guitar=guitar, accordion=accordion, steel=steel, chip=chip, mizmar=mizmar, lead=lead, brass=brass, cow=cow, piano=piano, pluck=pluck, oud=oud, bell=bell, ney=ney, marimba=marimba)

def kick():
    t = np.arange(int(.32 * SR)) / SR
    return np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 34)))) * np.exp(-t * 11) + .25 * np.random.randn(len(t)) * np.exp(-t * 400)
def snare():
    t = np.arange(int(.24 * SR)) / SR
    return filt(np.random.randn(len(t)), 1400, 'high') * np.exp(-t * 20) * .5 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 26) * .5
def hat(o=False):
    t = np.arange(int((.2 if o else .05) * SR)) / SR
    return filt(np.random.randn(len(t)), 7500, 'high') * np.exp(-t * (18 if o else 80)) * .3
def punch():
    t = np.arange(int(.3 * SR)) / SR
    return np.tanh(2.2 * np.sin(2 * np.pi * (50 * t + 13 * (1 - np.exp(-t * 42)))) * np.exp(-t * 9)) + .3 * np.random.randn(len(t)) * np.exp(-t * 500)
def clap():
    t = np.arange(int(.28 * SR)) / SR; e = sum(np.where(t >= q, np.exp(-(t - q) * (140 if q < .02 else 17)), 0) for q in (0, .009, .018, .026))
    return filt(np.random.randn(len(t)), [900, 7500], 'band') * e * .75
def crash():
    t = np.arange(int(1.9 * SR)) / SR
    return filt(np.random.randn(len(t)), 4200, 'high') * np.exp(-t * 2.3) * .5
def riser(d):
    n = int(d * SR); x = np.random.randn(n); a = np.linspace(0, 1, n)
    return (filt(x, [500, 2500], 'band') * (1 - a) + filt(x, 5000, 'high') * a) * a ** 2 * .5 + np.sin(2 * np.pi * np.cumsum(220 * 2 ** (a * 2.5)) / SR) * a ** 2 * .1
def dum():
    t = np.arange(int(.35 * SR)) / SR
    return np.sin(2 * np.pi * (88 * t + 2.2 * (1 - np.exp(-t * 40)))) * np.exp(-t * 10)
def tek():
    t = np.arange(int(.12 * SR)) / SR
    return (np.sin(2 * np.pi * 620 * t) * .4 + filt(np.random.randn(len(t)), [1800, 7000], 'band') * .8) * np.exp(-t * 46)

class Mix:
    def __init__(s, sec): s.n = int((sec + 3) * SR); s.b = {}
    def add(s, bus, t, y, pan=0.):
        b = s.b.setdefault(bus, np.zeros((s.n, 2))); i = int(round(t * SR)); y = y[:max(0, s.n - i)]
        b[i:i + len(y), 0] += y * np.sqrt(.5 * (1 - pan)); b[i:i + len(y), 1] += y * np.sqrt(.5 * (1 + pan))
    def render(s, kicks):
        rng = np.random.RandomState(5); L = int(1.7 * SR); t = np.arange(L) / SR
        ir = np.stack([filt(rng.randn(L), 5500) * np.exp(-t * 3.6) for _ in (0, 1)], 1); ir /= np.sqrt((ir ** 2).sum(0))
        duck = np.ones(s.n)
        for k in kicks:
            i = int(k * SR); m = min(int(.26 * SR), s.n - i); duck[i:i + m] = np.minimum(duck[i:i + m], .42 + .58 * np.linspace(0, 1, m) ** .7)
        out = np.zeros((s.n, 2)); send = np.zeros((s.n, 2))
        for bus, (g, r, dk) in dict(lead=(1., .32, 0), acc=(.62, .3, 1), bass=(.8, 0, 1), pad=(.9, .4, 1), drum=(.8, .06, 0)).items():
            if bus not in s.b: continue
            x = s.b[bus] * g * (duck[:, None] if dk else 1); out += x; send += x * r
        out += np.stack([fftconvolve(send[:, c], ir[:, c])[:s.n] for c in (0, 1)], 1) * .5
        out = np.tanh(out / (np.percentile(np.abs(out), 99.8) + 1e-9) * .95); return out / np.abs(out).max() * .89

SCALES = dict(minor=[0, 2, 3, 5, 7, 8, 10], major=[0, 2, 4, 5, 7, 9, 11], hijaz=[0, 1, 4, 5, 7, 8, 10], phrygian=[0, 1, 3, 5, 7, 8, 10], dorian=[0, 2, 3, 5, 7, 9, 10])
def deg(root, sc, d): return root + 12 * (d // 7) + SCALES[sc][d % 7]

def original(c):
    """Sections -> phrases -> motif, so tunes repeat and develop instead of wandering."""
    r = np.random.RandomState(c['seed']); sx = 60 / c['bpm'] / 4; rh = c['rhythms']; mel = []; other = []; drums = []
    def motif(pats):
        cur = 4; m = []
        for b in range(4):
            bar = []
            for st, ln in pats[b % len(pats)]:
                strong = st % 8 == 0
                cur = int(np.clip(cur + (r.choice([-2, -1, 1, 2]) if not strong else r.choice([-2, 0, 2])), 0, 10)); bar.append((st, ln, cur, strong))
            m.append(bar)
        return m
    themes = {k: motif([rh[k][r.randint(len(rh[k]))] for _ in range(2)]) for k in rh}
    bar = 0
    for name, theme, bars, lvl in c['form']:
        for b in range(bars):
            t0 = LEAD_IN + (bar + b) * 16 * sx; ch = c['prog'][(b // c.get('hold', 1)) % len(c['prog'])]
            phrase = themes[theme][b % 4]; last = b % 8 == 7
            for st, ln, d, strong in phrase:
                if last and st >= 8 and lvl < 3:
                    if st == 8 or not any(x[0] == t0 + 8 * sx for x in mel): mel.append((t0 + 8 * sx, 7 * sx, deg(c['root'] + 12, c['scale'], ch), 1.0, 2))
                    break
                dd = d
                if strong: dd = min((ch + k for k in (0, 2, 4, 7, 9, 11) ), key=lambda q: abs(q - d))
                mel.append((t0 + st * sx, ln * sx, deg(c['root'] + 12, c['scale'], dd), 1.0 if strong else .82, 2 if st % 8 == 0 else 1 if st % 4 == 0 else 0))
            tri = [deg(c['root'], c['scale'], ch + k) for k in (0, 2, 4)]
            if lvl >= 1: other += [('pad', t0, 16 * sx, m, .8) for m in tri]
            if lvl >= 1:
                for st in c['bassline'][min(lvl, len(c['bassline'])) - 1]: other.append(('bass', t0 + st * sx, 1.9 * sx, deg(c['root'] - 24, c['scale'], ch) + (12 if st % 8 == 6 else 0), .9))
            if lvl >= 2:
                for i in range(0, 16, 2): other.append(('acc', t0 + i * sx, 1.6 * sx, tri[(i // 2) % 3] + 12 * ((i // 2) % 2), .42))
            for ins, hits in c['drums'][min(lvl, len(c['drums']) - 1)].items(): drums += [(ins, t0 + h * sx) for h in hits]
            if c.get('hype'):
                if lvl == 3 and b % 8 == 0: drums.append(('crash', t0))
                if lvl == 3: other += [('acc', t0 + h * sx, 1.4 * sx, m + 12, .5) for h in c.get('stab', (0, 3, 6, 10)) for m in tri]
                if lvl == 2 and bars - b == 2: other.append(('rise', t0, 32 * sx, 0, 1.))
                if lvl == 2 and bars - b <= 2: drums += [('snare', t0 + h * sx) for h in (range(0, 16, 2) if bars - b == 2 else range(12))]; continue
            if b == bars - 1 and lvl >= 1: drums += [('snare', t0 + h * sx) for h in (12, 13, 14, 15)]
        bar += bars
    end = LEAD_IN + bar * 16 * sx; mel.append((end, 4 * 4 * sx, c['root'] + 12, 1.0, 2)); other += [('pad', end, 16 * sx, c['root'] + k, .8) for k in (0, 7, 12)]
    return mel, other, drums, end + 16 * sx, 4 * sx

NOTE = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
def parse(s, t, u):
    out = []
    for tok in s.split():
        n, _, l = tok.partition(':'); l = float(l or 1)
        if n != 'r':
            p = NOTE[n[0]] + (1 if '#' in n else 0); out.append((t, l * u, p + 12 * (int(n[-1]) + 1)))
        t += l * u
    return out, t
def lh(chords, t, u, bar_u, style):
    o = []; V = dict(b=[47, 54, 59, 62, 66], f=[42, 54, 58, 61, 66], A=[45, 52, 57, 60, 64], E=[40, 52, 56, 59, 62], C=[48, 55, 60, 64, 67], G=[43, 55, 59, 62, 65], D=[50, 57, 62, 65, 69], F=[41, 53, 57, 60, 65], B=[47, 54, 59, 63, 66], d=[50, 57, 62, 66, 69], a=[45, 52, 57, 61, 64], e=[40, 52, 55, 59, 64])  # small letters: D and A major, E minor
    for ch in chords.split():
        if ch != '-':
            v = V[ch]
            if style == 'arp': o += [('piano_l', t + i * u, 2.4 * u, v[i], .5) for i in range(3)]
            else: o += [('piano_l', t + i * 2 * u, 1.7 * u, m, .42) for i in range(int(bar_u // 2)) for m in ([v[0]] if i % 4 == 0 else v[2:5])]
        t += bar_u * u
    return o
def classical(c):
    u = c['unit']; t = LEAD_IN; mel = []; other = []; drums = []
    for i, k in enumerate(c['order']):
        s, chords, pick = c['parts'][k]
        ms, t2 = parse(s, t, u); ps = c.get('pulse', 2) / 2; other += lh(chords, t + pick * u, u * ps, c['bar'] / ps, c['lh'])
        mel += [(a, d, m, 1. if round((a - t) / u - pick) % c['bar'] == 0 else .84, 2 if round((a - t) / u - pick) % c['bar'] == 0 else 1 if round((a - t) / u - pick) % 2 == 0 else 0) for a, d, m in ms]
        if i >= c.get('drums_from', 99):
            x = t + pick * u
            while x < t2 - .01:
                drums += [('kick', x), ('hat', x + 2 * u), ('snare', x + 4 * u), ('hat', x + 6 * u)]; x += c['bar'] * u
        if c.get('hype') and i >= c['switch']:
            c.setdefault('at', t); q = t + pick * u; hot = i >= c['switch'] + 1
            if i in (c['switch'], c['switch'] + 4): drums.append(('crash', q))
            roots = [o for o in lh(chords, q, u * ps, c['bar'] / ps, 'oom') if o[4] == .42]; now = 40
            while q < t2 - .01:
                now = next((o[2] for o in reversed(roots) if o[1] <= q + 1e-6 and o[2] < 52), now); drums += [('kick', q), ('ohat', q + u * ps)]; other.append(('bass', q + u * ps, .9 * u * ps, now - 12 if now > 44 else now, .9))
                if round((q - t) / u / ps / 2) % 2: drums.append(('clap', q))
                q += 2 * u * ps
        t = t2
    return mel, other, drums, t + 1.5, u * c['beat']

F4 = [0, 4, 8, 12]; EIGHT = list(range(0, 16, 2)); OFF = [2, 6, 10, 14]
ED = [{}, {'hat': EIGHT}, {'kick': F4, 'hat': OFF, 'snare': [4, 12]}, {'kick': F4, 'ohat': OFF, 'hat': list(range(16)), 'snare': [4, 12]}]
MAQ = [{'tek': [0]}, {'dum': [0, 8], 'tek': [2, 6, 12]}, {'dum': [0, 8], 'tek': [2, 6, 12, 14], 'hat': EIGHT}, {'dum': [0, 8], 'kick': [0, 8], 'tek': [2, 5, 6, 10, 12, 14, 15], 'hat': EIGHT}]
SOFT = [{}, {'hat': F4}, {'kick': [0, 10], 'snare': [4, 12], 'hat': EIGHT}, {'kick': [0, 7, 10], 'snare': [4, 12], 'hat': EIGHT}]
BS = [[0], [0, 6, 8, 14], [2, 4, 6, 10, 12, 14, 0, 8]]
FORM = [('intro', 'a', 4, 0), ('verse', 'a', 8, 1), ('build', 'b', 4, 2), ('drop', 'c', 8, 3), ('break', 'a', 4, 1), ('drop', 'c', 8, 3)]
RA = [[(0, 4), (4, 4), (8, 6), (14, 2)], [(0, 6), (6, 2), (8, 4), (12, 4)], [(0, 3), (3, 3), (6, 2), (8, 8)]]
RB = [[(0, 2), (2, 2), (4, 4), (8, 2), (10, 2), (12, 4)], [(0, 3), (3, 3), (6, 2), (8, 3), (11, 3), (14, 2)]]
RC = [[(0, 2), (2, 1), (3, 1), (4, 2), (6, 2), (8, 2), (10, 1), (11, 1), (12, 2), (14, 2)], [(0, 3), (3, 1), (4, 2), (6, 2), (8, 3), (11, 1), (12, 2), (14, 1), (15, 1)], [(0, 2), (2, 2), (4, 1), (5, 1), (6, 2), (8, 2), (10, 2), (12, 1), (13, 1), (14, 2)]]
RH = dict(a=RA, b=RB, c=RC); RS = dict(a=RA, b=RB, c=RB)
EL_A = 'E5 D#5 E5 D#5 E5 B4 D5 C5 A4:2 r C4 E4 A4 B4:2 r E4 G#4 B4 C5:2 r E4 E5 D#5 E5 D#5 E5 B4 D5 C5 A4:2 r C4 E4 A4 B4:2 r E4 C5 B4 '
EL_B = 'E5:3 G4 F5 E5 D5:3 F4 E5 D5 C5:3 E4 D5 C5 B4:2 r E4 E5:2 r E5 E6:2 r D#5 E5:2 r D#5 E5 D#5 '
EL_R = 'E5 D#5 E5 B4 D5 C5 A4:2 r C4 E4 A4 B4:2 r E4 G#4 B4 C5:2 r E4 E5 D#5 E5 D#5 E5 B4 D5 C5 A4:2 r C4 E4 A4 B4:2 r E4 C5 B4 '
TK_A = 'B4 A4 G#4 A4 C5:2 r:2 D5 C5 B4 C5 E5:2 r:2 F5 E5 D#5 E5 B5 A5 G#5 A5 B5 A5 G#5 A5 C6:4 A5:2 C6:2 B5:2 A5:2 G5:2 A5:2 B5:2 A5:2 G5:2 A5:2 B5:2 A5:2 G5:2 F#5:2 E5:4 '
TK_B = 'E5:2 F5:2 G5:2 G5:2 A5 G5 F5 E5 D5:4 E5:2 F5:2 G5:2 G5:2 A5 G5 F5 E5 D5:4 C5:2 D5:2 E5:2 E5:2 F5 E5 D5 C5 B4:4 C5:2 D5:2 E5:2 E5:2 F5 E5 D5 C5 B4:4 '
TK_C = 'B4 A4 G#4 A4 C5:2 r:2 D5 C5 B4 C5 E5:2 r:2 F5 E5 D#5 E5 B5 A5 G#5 A5 B5 A5 G#5 A5 C6:4 A5:2 B5:2 C6:2 B5:2 A5:2 G#5:2 A5:2 E5:2 F5:2 D5:2 C5:4 B4:4 A4:4 '
MK_A = 'B3 C#4 D4 E4 F#4 D4 F#4:2 F4 C#4 F4:2 E4 C4 E4:2 B3 C#4 D4 E4 F#4 D4 F#4 B4 A4 F#4 D4 F#4 A4:4 '
MK_B = 'F#4 G#4 A#4 B4 C#5 A#4 C#5:2 D5 A#4 D5:2 C#5 A#4 C#5:2 F#4 G#4 A#4 B4 C#5 A#4 C#5:2 D5 A#4 D5:2 C#5:4 '
up = lambda s: ' '.join(k.replace(k.split(':')[0][-1], str(int(k.split(':')[0][-1]) + 1), 1) for k in s.split()) + ' '
CC_1 = 'C5:4 D5 F5 E5 D5 G5:2 G5:2 G5 A5 E5 F5 D5:2 D5:2 D5 F5 E5 D5 C5 C6 B5 A5 G5 F5 E5 D5 C5:4 D5 F5 E5 D5 G5:2 G5:2 G5 A5 E5 F5 D5:2 D5:2 D5 F5 E5 D5 C5 G5 D5 E5 C5:4 '
CC_2 = 'C5 E5 G5 E5 D5 F5 E5 D5 G5 E5 G5 E5 G5 A5 E5 F5 D5 B4 D5 B4 D5 F5 E5 D5 C5 C6 B5 A5 G5 F5 E5 D5 C5 E5 G5 E5 D5 F5 E5 D5 G5 E5 G5 E5 G5 A5 E5 F5 D5 B4 D5 B4 D5 F5 E5 D5 C5 G5 D5 E5 C5:4 '
RD = [[(0, 3), (3, 3), (6, 4), (10, 2), (12, 4)], [(0, 3), (3, 3), (6, 2), (8, 3), (11, 3), (14, 2)], [(0, 2), (2, 2), (4, 2), (6, 4), (10, 2), (12, 2), (14, 2)]]
RF = [[(0, 1), (1, 1), (2, 1), (3, 1), (4, 2), (6, 2), (8, 1), (9, 1), (10, 1), (11, 1), (12, 2), (14, 2)], [(0, 2), (2, 1), (3, 1), (4, 2), (6, 1), (7, 1), (8, 2), (10, 1), (11, 1), (12, 1), (13, 1), (14, 2)], [(0, 3), (3, 1), (4, 2), (6, 2), (8, 3), (11, 1), (12, 1), (13, 1), (14, 1), (15, 1)]]
HX = dict(a=RB, b=RD, c=RC); HF = dict(a=RD, b=RC, c=RF)
HD = [{'hat': EIGHT}, {'kick': F4, 'ohat': OFF}, {'kick': F4, 'clap': [4, 12], 'ohat': OFF}, {'kick': F4, 'clap': [4, 12], 'ohat': OFF, 'hat': list(range(16))}]
HB = [[2, 6, 10, 14], [2, 6, 10, 14], [2, 3, 6, 7, 10, 11, 14, 15]]
HFORM = [('i', 'b', 4, 1), ('b', 'a', 4, 2), ('d', 'c', 8, 3), ('k', 'b', 4, 1), ('b', 'a', 4, 2), ('d', 'c', 16, 3)]
OD_1 = 'E5:2 E5:2 F5:2 G5:2 G5:2 F5:2 E5:2 D5:2 C5:2 C5:2 D5:2 E5:2 '
OD_B = 'D5:2 D5:2 E5:2 C5:2 D5:2 E5 F5 E5:2 C5:2 D5:2 E5 F5 E5:2 D5:2 C5:2 D5:2 G4:4 '
OD_T = OD_1 + 'E5:3 D5 D5:4 ' + OD_1 + 'D5:3 C5 C5:4 ' + OD_B + OD_1 + 'D5:3 C5 C5:4 '
OV_1 = 'E5 C5 E5 C5 F5 D5 G5 E5 G5 E5 F5 D5 E5 C5 D5 B4 C5 E5 C5 E5 D5 F5 E5 G5 '
OD_V = OV_1 + 'E5 C5 E5 D5 D5 B4 G4 B4 ' + OV_1 + 'D5 F5 D5 C5 C5 G4 C5:2 ' + 'D5 B4 D5 B4 E5 C5 C5 G4 D5 B4 E5 F5 E5 C5 C5 G4 D5 B4 E5 F5 E5 C5 D5 B4 C5 G4 D5 B4 G4 A4 B4 G4 ' + OV_1 + 'D5 F5 D5 C5 C5 G4 C5:2 '
OD_C = 'C G C G C G C C G C G G C G C C'
MN_1 = 'D5:2 G4 A4 B4 C5 D5:2 G4:2 G4:2 E5:2 C5 D5 E5 F#5 G5:2 G4:2 G4:2 C5:2 D5 C5 B4 A4 B4:2 C5 B4 A4 G4 '
MN_A = MN_1 + 'F#4:2 G4 A4 B4 G4 A4:6 ' + MN_1 + 'A4:2 B4 A4 G4 F#4 G4:6 '
MN_B = 'B5:2 G5 A5 B5 G5 A5:2 D5 E5 F#5 D5 G5:2 E5 F#5 G5 D5 C#5:2 B4 C#5 A4:2 A4 B4 C#5 D5 E5 F#5 G5:2 F#5:2 E5:2 F#5:2 A4:2 C#5:2 D5:6 D5:2 G4 F#4 G4:2 E5:2 G4 F#4 G4:2 D5:2 C5:2 B4:2 A4 G4 F#4 G4 A4:2 D4 E4 F#4 G4 A4 B4 C5:2 B4:2 A4:2 B4 D5 G4:2 F#4:2 G4:6 '
up = lambda s: ' '.join(k if k[0] == 'r' else k.replace(k.split(':')[0][-1], str(int(k.split(':')[0][-1]) + 1), 1) for k in s.split()) + ' '
KA_1 = 'D5:2 B4 C5 D5:2 B4 C5 D5:2 C5 B4 A4:2 E5:2 '
KA_A = KA_1 * 3 + 'D5:2 B4 C5 D5:2 B4 C5 D5:2 C5 B4 A4:4 '
KA_B = 'C5:2 E5 E5 D5:2 C5 B4 C5:2 A4:2 A4:4 F5:2 A5 A5 G5:2 F5 E5 F5:2 D5:2 D5:4 E5:2 D5 C5 B4:2 E5:2 C5:2 B4 A4 G#4:4 A4:2 B4 C5 D5 C5 B4 D5 C5 B4 A4 G#4 A4:4 '  # own interlude, not part of the folk song
WT_A = 'G4:2 G4 G4 G4:2 G4 G4 C5:2 D5:2 E5:2 G4 G4 G4:2 G4 G4 C5:2 E5 E5 D5:2 B4:2 G4:2 G4 G4 G4:2 G4 G4 G4:2 G4 G4 C5:2 D5:2 E5:2 C5 E5 G5:4 F5 E5 D5 C5 E5:2 C5:2 C5:2 G4 G4 '
WT_B = 'A4:2 A4 A4 A4:2 A4 A4 C5:2 B4:2 A4:2 E5 E5 E5:2 E5 E5 E5:2 E5 E5 A5:2 G5:2 E5:2 E5 E5 F5:2 F5 F5 F5:2 D5 D5 E5:2 E5 E5 E5:2 C5 C5 D5:2 D5 D5 D5:2 B4 B4 C5:2 B4:2 G4:2 G4 G4 '
FT_I = 'r E4 E4 E4 C4:8 r D4 D4 D4 B3:8 '
FT_A = 'r E4 E4 E4 C4 F4 F4 F4 E4 C5 C5 C5 A4:4 r E4 E4 E4 B3 F4 F4 F4 E4 D5 D5 D5 B4:4 r E5 E5 D5 C5 E5 E5 D5 C5 E5 E5 D5 C5:2 A4:2 r E5 E5 D5 C5 E5 E5 D5 C5 A4 B4 C5 B4:2 E4:2 '
FT_S = 'r G4 G4 G4 C5:4 D5:4 G4:4 G4:2 C5:2 B4:2 C5:2 D5:2 A4:2 A4:2 G4:2 '
CN_1 = 'E5:8 D5:8 C5:8 B4:8 A4:8 G4:8 A4:8 B4:8 '
CN_2 = 'C5:2 E5:2 G5:2 E5:2 B4:2 D5:2 G5:2 D5:2 A4:2 C5:2 E5:2 C5:2 G4:2 B4:2 E5:2 B4:2 F4:2 A4:2 C5:2 A4:2 E4:2 G4:2 C5:2 G4:2 F4:2 A4:2 C5:2 A4:2 G4:2 B4:2 D5:2 B4:2 '
CN_3 = 'G5:2 E5 F5 G5:2 E5 F5 G5 G4 A4 B4 C5 D5 E5 F5 E5:2 C5 D5 E5:2 E4 F4 G4 A4 G4 F4 G4 C5 B4 C5 A4:2 C5 B4 A4:2 G4 F4 G4 F4 E4 F4 G4 A4 B4 C5 A4:2 C5 B4 C5:2 B4 C5 B4 A4 B4 C5 D5 E5 F5 G5 '
CN_C = 'C G A e F C F G'
SW_A = 'E5:4 A4 B4 C5 D5 E5:3 C5 E5:3 C5 E5:3 A4 C5 A4 F4 C5 A4:5 D5 C5 B4 E5:4 A4 B4 C5 D5 E5:3 C5 E5:3 C5 E5:3 A4 C5 A4 F4 C5 A4:8 '
SW_B = 'B4:2 C5:2 D5:2 C5 B4 C5:2 D5:2 E5:2 D5 C5 D5:2 E5:2 F5:2 E5 D5 E5:4 B4:4 '
JB_K = 'E5:2 E5:2 E5:4 E5:2 E5:2 E5:4 E5:2 G5:2 C5:3 D5 E5:8 F5:2 F5:2 F5:3 F5 F5:2 E5:2 E5:2 E5 E5 '
JB_C = JB_K + 'E5:2 D5:2 D5:2 E5:2 D5:4 G5:4 ' + JB_K + 'G5:2 G5:2 F5:2 D5:2 C5:8 '
JB_V = 'G4:2 E5:2 D5:2 C5:2 G4:6 G4 G4 G4:2 E5:2 D5:2 C5:2 A4:8 A4:2 F5:2 E5:2 D5:2 B4:8 G5:2 G5:2 F5:2 D5:2 E5:8 G4:2 E5:2 D5:2 C5:2 G4:8 G4:2 E5:2 D5:2 C5:2 A4:6 A4:2 A4:2 F5:2 E5:2 D5:2 G5:2 G5:2 G5:2 G5:2 A5:2 G5:2 F5:2 D5:2 C5:4 G5:4 '
S40_A = 'F4 E4 E4:2 F4 E4 E4:2 F4 E4 E4:2 C5:4 C5 B4 A4:2 A4 G4 F4:2 F4 E4 D4:2 D4:4 E4 D4 D4:2 E4 D4 D4:2 E4 D4 D4:2 B4:4 B4 A4 G#4:2 G#4 F4 E4:2 E4 D4 C4:2 C4:4 '
S40_B = 'C6 B5 C6 A5 E5:2 C5:2 B5 A5 B5 G5 E5:2 B4:2 A5 G5 A5 F5 C5:2 A4:2 G#5 F5 E5 D5 C5:2 B4:2 '
DEM = {'kick': F4, 'snare': [3, 6, 11, 14]}; SAIDI = {'dum': [0, 6, 8], 'tek': [2, 12, 14]}; QRQ = [0, 3, 4, 7, 8, 11, 12, 15]
SP_A = 'G5 E5 G5:2 F#5:2 D#5:2 E5:2 D5 D5 D5:2 C#5 C#5 C#5:2 C5 C5 C5:2 B4 E5 C5 E5 B4:6 '
SP_B = 'E5 G5 B5:2 A5 G5 F#5:2 A5 F#5 G5:2 E5:2 C5:2 E5 G5 F#5:2 D#5 F#5 E5:4 B4:2 E5:2 r:2 '  # own answer to the famous phrase
VS_1 = 'C5:2 E5:2 E5:2 E5:2 D5 C5 G5:6 G5 F5 E5:2 E5:2 E5:2 D5 C5 G5:6 G5 F5 E5:2 F5 G5 F5:2 E5:2 D5:2 B4:2 G4:2 '
VS_B = 'G4 A4 B4 C5 D5 E5 F5 D5 E5 C5 E5 G5 C6 G5 E5 C5 A4 B4 C5 D5 E5 F5 G5 E5 F5 D5 B4 G4 C5:4 C5 G4 E4 G4 C5 E5 G5 E5 D5 B4 G4 B4 D5 F5 E5 D5 E5 C5 D5 B4 C5 A4 B4 G4 C5:2 E5:2 C5:4 '  # birds: own interlude
AL_V = 'G4:2 C5:3 C5 C5:2 E5:2 D5:3 C5 D5:2 E5:2 C5:3 C5 E5:2 G5:2 A5:6 A5:2 G5:3 E5 E5:2 C5:2 D5:3 C5 D5:2 E5:2 C5:3 A4 A4:2 G4:2 C5:6 '
AL_C = 'A5:2 G5:3 E5 E5:2 C5:2 D5:3 C5 D5:2 A5:2 G5:3 E5 E5:2 G5:2 A5:6 C6:2 G5:3 E5 E5:2 C5:2 D5:3 C5 D5:2 E5:2 C5:3 A4 A4:2 G4:2 C5:6 '
GS_1 = 'A4:2 C5:4 D5:2 E5:3 F5 E5:2 D5:4 B4:2 G4:3 A4 B4:2 C5:4 A4:2 A4:3 G#4 A4:2 '
GS_A = GS_1 + 'B4:4 G#4:2 E4:4 ' + GS_1.replace('A4:3 G#4 A4:2 ', '') + 'B4:3 A4 G#4:2 F#4:3 '
GS_V = 'A4:2 C5:4 D5:2 E5:3 F5 E5:2 D5:4 B4:2 G4:3 A4 B4:2 C5:4 A4:2 A4:3 G#4 A4:2 B4:4 G#4:2 E4:4 A4:2 C5:4 D5:2 E5:3 F5 E5:2 D5:4 B4:2 G4:3 A4 B4:2 C5:3 B4 A4:2 G#4:3 F#4 G#4:2 A4:6 A4:4 '
GS_C = 'r:2 G5:6 G5:3 F#5 E5:2 D5:4 B4:2 G4:3 A4 B4:2 C5:4 A4:2 A4:3 G#4 A4:2 B4:4 G#4:2 E4:6 G5:6 G5:3 F#5 E5:2 D5:4 B4:2 G4:3 A4 B4:2 C5:3 B4 A4:2 G#4:3 F#4 G#4:2 A4:6 A4:4 '
SK_1 = 'A4:2 B4:2 C5:2 B4:2 A4:2 B4 A4 F4:4 E4:2 C4:2 E4:2 F4:2 E4:2 E4 C4 B3:4 '
SK_A = 'A4:2 A4:2 B4:4 A4:2 A4:2 B4:4 ' + SK_1 * 2 + 'A4:2 A4:2 B4:4 A4:2 A4:2 B4:4 E4:2 F4:2 B4 A4 F4:2 E4:8 '
CU_1 = 'G4 G4 G4 C5:3 E5:2 G4 G4 G4 C5:3 E5:2 '
CU_2 = 'G4 G4 G4 B4:3 D5:2 G4 G4 G4 B4:3 D5:2 '
CU_A = CU_1 + 'r:3 C5:2 C5 B4 B4 A4 A4:2 G4:5 ' + CU_2 + 'r:3 G5:2 A5 G5 F5 E5 D5:2 C5:5 '
CU_B = 'G4 G4 G4 C5:2 C5:2 E5 E5 E5 E5 G5:4 r G5 A5 G5 F5:2 E5:2 F5 E5 D5 C5 D5:4 r G4 G4 G4 B4:2 B4:2 D5 D5 D5 D5 F5:4 r G5 A5 G5 F5:2 E5:2 D5:2 B4:2 C5:4 r '  # own middle part
EN_1 = 'E5 C6:2 E5 C6:2 E5 C6:6 '
EN_A = 'D5 D#5 ' + EN_1 + 'C6 D6 D#6 E6 C6 D6 E6:2 B5 D6:2 C6:6 D5 D#5 ' + EN_1 + 'r A5 G5 F#5 A5 C6 E6:2 D6 C6 A5 D6:6 D5 D#5 ' + EN_1 + 'C6 D6 D#6 E6 C6 D6 E6:2 B5 D6:2 C6:6 C6 D6 E6 C6 D6 E6:2 C6 D6 C6 E6 C6 D6 E6:2 C6 D6 C6 E6 C6 D6 E6:2 B5 D6:2 C6:4 r:2 '
EN_B = 'G5 G5 A5:2 G5 E5:2 C5:3 F5 A5 C6:2 A5 F5:2 A5 G5 E5 C5:2 E5 G5:2 E5 D5 F5 G5:2 F5 D5:2 B4 A5:2 G5 E5:2 C5:3 F5 A5 C6:2 A5 F5:2 A5 G5 B5 D6:2 B5 G5:2 B5 C6:4 r:2 '  # own answer
CB_1 = 'C5:2 B4 C5 A4:2 '
CB_B = 'E5:2 E5 E5 D5 C5 B4:2 D5 D5 C5 B4 A4:2 C5 C5 B4 A4 G4:2 B4 B4 A4 G4 ' * 2  # own middle part
CB_C = 'E4 F#4 G#4 A4 B4 C5 D5:2 C5 B4 A4:2 ' * 2 + up(CB_1) * 4
DS_V = 'A4:2 A4 A4 A4:2 A4 A4 A4:2 D4:2 F4:2 A4:2 G4:2 G4 G4 G4:2 G4 G4 G4:2 C4:2 E4:2 G4:2 A4:2 A4 A4 A4:2 A4 A4 A4:2 B4:2 C5:2 D5:2 C5:2 A4:2 G4:2 E4:2 D4:4 D4:4 '
DS_C = 'A4:4 A4:4 A4:2 D4:2 F4:2 A4:2 G4:4 G4:4 G4:2 C4:2 E4:2 G4:2 A4:4 A4:4 A4:2 B4:2 C5:2 D5:2 C5:2 A4:2 G4:2 E4:2 D4:4 D4:4 '
SM_P = 'C4:2 E4:2 F4:2 '
SM_A = SM_P + 'G4:8 r:2 ' + SM_P + 'G4:8 r:2 ' + SM_P + 'G4:4 E4:4 C4:4 E4:4 D4:8 r:2 E4:2 E4:2 D4:2 C4:6 C4:2 E4:4 G4:4 G4:2 F4:6 r:4 E4:2 F4:2 G4:4 E4:4 C4:4 D4:4 C4:8 r:2 '
TW_1 = 'C5:2 C5:2 G5:2 G5:2 A5:2 A5:2 G5:4 F5:2 F5:2 E5:2 E5:2 D5:2 D5:2 C5:4 '
TW_A = TW_1 + 'G5:2 G5:2 F5:2 F5:2 E5:2 E5:2 D5:4 ' * 2 + TW_1
TW_2 = 'C5 E5 G5 E5 C5 E5 G5 E5 F5 A5 C6 A5 G5 E5 C5 E5 F5 A5 F5 D5 E5 G5 E5 C5 D5 F5 B4 D5 C5:4 '
TW_V = TW_2 + 'G5 E5 C5 E5 F5 D5 B4 D5 E5 C5 G4 C5 D5 B4 G4 B4 ' * 2 + TW_2  # own variation
TW_H = 'C C F C F C G C C G C G C G C G C C F C F C G C'
TF_T = 'A5 G5 A5:6 G5 F5 E5 D5 C#5:4 D5:8 A4 G4 A4:6 E4:2 F4:2 C#4:2 D4:10 A4 B4 C#5 D5 E5 F5 G5 A5:8 r '
TF_S = 'A4 G4 A4 F4 A4 E4 A4 D4 A4 C#4 A4 D4 A4 E4 A4 F4 D5 A4 F5 A4 E5 A4 D5 A4 C#5 A4 D5 A4 E5 A4 C#5 A4 F4 C5 A4 C5 F5 C5 A4 C5 E5 C5 G4 C5 E5 G5 E5 C5 A5 F5 D5 F5 A5 F5 D5 F5 G5 E5 C#5 E5 A4 C#5 E5 G5 '  # after the fugue's first bar this is our own
SF_A = 'D4:4 D4:2 A4:2 A4:2 A4:2 E4:3 F4 E4:2 D4:6 r:2 A4:2 C5:2 D5:4 C5:2 A4:2 B4:2 G4:2 A4:4 D5:2 D5:2 D5:2 D5:2 C5:4 A4:2 A4:2 G4:2 F4:2 E4:2 C4:4 D4:4 A4:2 G4:4 F4:2 E4:2 D4:2 C4:2 D4:6 '
MR = {'dum': [0, 7, 10], 'tek': [3, 4, 12, 14]}; DNB = {'kick': [0, 10], 'snare': [4, 12]}
CF = lambda **k: dict(hype=1, unit=k.pop('u'), bar=k.pop('bar', 8), beat=k.get('pulse', 2), lh='oom', genre=k.pop('genre', 'hype'), **k)
SONGS = dict(
 night_pulse=dict(seed=11, bpm=128, root=57, scale='minor', prog=[0, 5, 2, 6], rhythms=RH, form=FORM, voice='pluck', bassline=BS, drums=ED, genre='electro', cover=0),
 atlas_winds=dict(seed=5, bpm=96, root=50, scale='hijaz', prog=[0, 0, 1, 0, 3, 3, 1, 0], rhythms=RH, form=[('i', 'a', 2, 0), ('v', 'a', 8, 1), ('b', 'b', 8, 2), ('d', 'c', 8, 3)], voice='oud', bassline=BS[:2], drums=MAQ, genre='oriental', cover=1),
 fur_elise=dict(unit=.205, bar=6, beat=2, lh='arp', voice='piano', order=['A', 'E1', 'R', 'E2', 'B', 'R', 'E2', 'B', 'R', 'E1', 'R', 'END'], parts=dict(A=(EL_A, '- A E A - A E', 2), E1=('A4:4 E5 D#5 ', 'A', 0), R=(EL_R, '- A E A - A E', 0), E2=('A4:2 r B4 C5 D5 ', 'A', 0), B=(EL_B, 'C G A E - -', 0), END=('A4:6 ', 'A', 0)), genre='classical', cover=2),
 rain_strings=dict(seed=23, bpm=84, root=60, scale='major', prog=[0, 4, 5, 3], rhythms=RS, form=[('i', 'a', 4, 0), ('v', 'b', 8, 1), ('d', 'c', 8, 2), ('o', 'a', 4, 1)], voice='piano', bassline=BS[:2], drums=SOFT, genre='piano', cover=3),
 desert_train=dict(seed=8, bpm=140, root=52, scale='phrygian', prog=[0, 0, 1, 1, 0, 0, 6, 1], rhythms=RH, form=FORM + [('o', 'b', 4, 2)], voice='oud', bassline=BS, drums=[MAQ[1], MAQ[2], ED[2], {**ED[3], 'tek': [2, 5, 10, 13]}], genre='rhythm', cover=4),
 turkish_march=dict(unit=.118, bar=8, beat=4, lh='oom', voice='piano', drums_from=6, order=['A', 'A', 'B', 'C', 'B', 'C', 'A', 'A', 'B', 'C', 'B', 'C'], parts=dict(A=(TK_A, 'A A A A E E B E', 4), B=(TK_B, 'C G C G A E A E', 4), C=(TK_C, 'A A A F E A D A', 4)), genre='classical', cover=5),
 neon_casbah=dict(seed=31, bpm=112, root=55, scale='hijaz', prog=[0, 3, 1, 0], rhythms=RH, form=[('i', 'b', 4, 1), ('v', 'a', 8, 2), ('d', 'c', 8, 3), ('k', 'b', 4, 1), ('d', 'c', 8, 3)], voice='pluck', bassline=BS, drums=[{}, {'dum': [0, 8], 'tek': [6, 12]}, {**ED[2], 'tek': [3, 6, 11]}, {**ED[3], 'tek': [3, 6, 11, 14]}], genre='oriental', cover=6),
 moon_letters=dict(seed=42, bpm=104, root=57, scale='dorian', prog=[0, 3, 6, 4], rhythms=RS, form=[('i', 'a', 4, 1), ('v', 'b', 8, 2), ('k', 'a', 4, 1), ('d', 'b', 8, 3), ('o', 'a', 4, 1)], voice='bell', bassline=BS, drums=SOFT, genre='electro', cover=7),
 oran_dance=dict(seed=57, bpm=118, root=57, scale='hijaz', prog=[0, 1, 0, 6, 0, 3, 1, 0], rhythms=RH, form=[('i', 'a', 4, 0), ('v', 'b', 8, 2), ('d', 'c', 8, 3), ('k', 'a', 4, 1), ('d', 'c', 8, 3), ('o', 'b', 4, 2)], voice='pluck', bassline=BS, drums=[MAQ[0], MAQ[1], {**ED[2], 'tek': [3, 6, 10, 14]}, {**ED[3], 'dum': [0, 6, 8], 'tek': [3, 6, 10, 13, 14]}], genre='oriental', cover=8),
 ney_dawn=dict(seed=64, bpm=88, root=62, scale='minor', prog=[0, 0, 5, 6, 3, 3, 6, 0], rhythms=RS, form=[('i', 'a', 4, 0), ('v', 'a', 8, 1), ('d', 'b', 8, 2), ('o', 'a', 4, 1)], voice='ney', bassline=BS[:2], drums=MAQ[:3], genre='oriental', cover=9),
 drum_market=dict(seed=73, bpm=124, root=57, scale='minor', prog=[0, 6, 0, 5], rhythms=RH, form=FORM, voice='marimba', bassline=BS, drums=[{'dum': [0, 6, 10], 'tek': [3, 12]}, {'dum': [0, 6, 10], 'tek': [3, 4, 12, 14], 'hat': EIGHT}, {'dum': [0, 3, 6, 10], 'kick': [0, 8], 'tek': [2, 4, 12, 14, 15], 'hat': EIGHT}, {'kick': F4, 'dum': [3, 6, 10, 11], 'tek': [2, 4, 7, 12, 14, 15], 'ohat': OFF}], genre='rhythm', cover=10),
 skyline=dict(seed=88, bpm=132, root=60, scale='major', prog=[5, 3, 0, 4], rhythms=RH, form=FORM + [('o', 'a', 4, 1)], voice='pluck', bassline=BS, drums=ED, genre='electro', cover=11),
 music_box=dict(seed=95, bpm=108, root=65, scale='major', prog=[0, 5, 3, 4], hold=1, rhythms=RS, form=[('i', 'a', 4, 0), ('v', 'b', 8, 1), ('d', 'c', 8, 2), ('k', 'a', 4, 0), ('d', 'b', 8, 2)], voice='bell', bassline=BS[:2], drums=SOFT, genre='piano', cover=12),
 storm_keys=dict(seed=106, bpm=146, root=57, scale='minor', prog=[0, 3, 5, 4], rhythms=RH, form=FORM + [('b', 'b', 4, 2), ('d', 'c', 4, 3)], voice='piano', bassline=BS, drums=[{}, {'hat': EIGHT}, {'kick': [0, 6, 8], 'snare': [4, 12], 'hat': EIGHT}, {'kick': [0, 6, 8, 14], 'snare': [4, 12], 'hat': list(range(16))}], genre='piano', cover=13),
 ode_to_joy=dict(unit=.205, bar=8, beat=2, lh='oom', voice='piano', drums_from=1, order=['T', 'V', 'V'], parts=dict(T=(OD_T, OD_C, 0), V=(OD_V, OD_C, 0)), genre='classical', cover=14),
 minuet=dict(unit=.212, bar=6, beat=2, lh='oom', voice='piano', order=['A', 'A', 'B', 'B'], parts=dict(A=(MN_A, 'G G C G A G d d G G C G A G d G', 0), B=(MN_B, 'G d e a a a a d G C G d d A d G', 0)), genre='classical', cover=15),
 stadium=dict(hype=1, seed=128, bpm=128, root=60, scale='major', prog=[5, 3, 0, 4], rhythms=HX, form=HFORM, voice='lead', bassline=HB, drums=HD, genre='hype', cover=16),
 fire_rai=dict(hype=1, seed=213, bpm=126, root=57, scale='hijaz', prog=[0, 1, 0, 6], rhythms=HX, form=HFORM, voice='brass', bassline=HB, stab=(0, 3, 6, 10, 12), drums=[MAQ[1], {'kick': F4, 'dum': [0, 6, 8], 'tek': [3, 10, 14]}, {**HD[2], 'tek': [3, 6, 11, 14]}, {**HD[3], 'dum': [0, 6, 8], 'tek': [3, 6, 11, 13, 14]}], genre='hype', cover=17),
 can_can=dict(hype=1, switch=1, unit=.17, bar=8, beat=2, lh='oom', voice='piano', voice2='lead', order=['A', 'A', 'B', 'A', 'B', 'A', 'B'], parts=dict(A=(CC_1, 'C C G C C C G C', 0), B=(CC_2, 'C C G C C C G C', 0)), genre='hype', cover=18),
 turbo=dict(hype=1, seed=305, bpm=150, root=57, scale='minor', prog=[0, 5, 2, 6], rhythms=HF, form=HFORM[:5] + [('d', 'c', 16, 3), ('o', 'b', 4, 2)], voice='lead', bassline=HB, stab=(0, 4, 8, 12), drums=HD, genre='hype', cover=19),
 sahara_rave=dict(hype=1, seed=417, bpm=138, root=52, scale='hijaz', prog=[0, 0, 1, 0, 3, 1, 6, 0], rhythms=HX, form=HFORM, voice='lead', bassline=HB, stab=(0, 3, 6, 8, 11, 14), drums=[MAQ[2], {**HD[1], 'tek': [3, 6, 11]}, {**HD[2], 'dum': [0, 6], 'tek': [3, 6, 11, 14]}, {**HD[3], 'dum': [0, 6, 8], 'tek': [2, 3, 6, 11, 14, 15]}], genre='hype', cover=20),
 mountain_king=dict(hype=1, switch=4, unit=.19, bar=8, beat=2, lh='oom', voice='piano', voice2='brass', order=['A', 'A', 'B', 'A', 'C', 'C', 'D', 'C', 'A', 'B', 'C', 'D', 'C'], parts=dict(A=(MK_A, 'b f b b', 0), B=(MK_B, 'f f f f', 0), C=(up(MK_A), 'b f b b', 0), D=(up(MK_B), 'f f f f', 0)), genre='hype', cover=21),
 night_race=dict(hype=1, seed=523, bpm=142, root=61, scale='phrygian', prog=[0, 0, 1, 0, 5, 1, 0, 0], rhythms=HX, form=HFORM, voice='cow', bassline=[[0, 6, 8, 14], [0, 3, 6, 8, 11, 14], [0, 3, 6, 8, 11, 14]], bassv='reese', stab=(0, 8), drums=[{'hat': EIGHT}, {'kick': [0, 6, 10], 'clap': [4, 12], 'hat': EIGHT}, {'kick': [0, 3, 6, 10], 'clap': [4, 12], 'hat': EIGHT}, {'kick': [0, 3, 6, 10, 14], 'clap': [4, 12], 'hat': list(range(16)), 'ohat': [2, 10]}], genre='hype', cover=22),
 bass_storm=dict(hype=1, seed=619, bpm=172, root=54, scale='minor', prog=[0, 0, 5, 6], rhythms=HX, form=HFORM + [('o', 'b', 8, 3)], voice='lead', bassline=[[0, 8], [0, 6, 10], [0, 3, 6, 10, 13]], bassv='reese', stab=(0, 6, 12), drums=[{'hat': EIGHT}, {'kick': [0, 10], 'snare': [4, 12], 'hat': EIGHT}, {'kick': [0, 10], 'snare': [4, 12], 'hat': EIGHT}, {'kick': [0, 10], 'snare': [4, 12], 'hat': list(range(16)), 'ohat': [6, 14]}], genre='hype', cover=23),
 kalinka=CF(u=.2, switch=1, voice='oud', voice2='lead', order=['A', 'B', 'A', 'C', 'B', 'C', 'C'], parts=dict(A=(KA_A, 'E A E A E A E A', 0), B=(KA_B, 'A A D D E A D A', 0), C=(up(KA_A), 'E A E A E A E A', 0)), cover=24),
 pixel_quest=dict(hype=1, seed=711, bpm=152, root=60, scale='major', prog=[0, 4, 5, 3], rhythms=HF, form=HFORM[:5] + [('d', 'c', 16, 3), ('o', 'b', 4, 2)], voice='chip', bassline=HB, stab=(0, 6, 12), drums=[{'hat': EIGHT}, {'kick': F4, 'hat': EIGHT}, {'kick': F4, 'snare': [4, 12], 'hat': EIGHT}, {'kick': F4 + [10], 'snare': [4, 12], 'hat': list(range(16))}], genre='electro', cover=25),
 jingle_bells=CF(u=.17, switch=1, voice='bell', voice2='lead', order=['V', 'K', 'V', 'K'], parts=dict(V=(JB_V, 'C C C F F G G C C C C F F G G C', 0), K=(JB_C, 'C C C C F C d G C C C C F C G C', 0)), cover=26),
 beach_party=dict(hype=1, seed=742, bpm=104, root=57, scale='minor', prog=[5, 6, 0, 0], rhythms=HX, form=[('i', 'b', 4, 1), ('b', 'a', 4, 2), ('d', 'c', 8, 3), ('k', 'b', 4, 1), ('d', 'c', 12, 3)], voice='marimba', bassline=[[0, 6, 8, 14], [0, 3, 8, 11], [0, 3, 6, 8, 11, 14]], stab=(3, 6, 11, 14), drums=[{'hat': EIGHT}, {**DEM}, {**DEM, 'hat': EIGHT}, {**DEM, 'hat': EIGHT, 'tek': [2, 7, 10, 15], 'ohat': OFF}], genre='hype', cover=27),
 fate=CF(u=.2, bar=4, switch=2, voice='piano', voice2='brass', order=['I', 'A', 'A', 'S', 'A', 'S', 'B'], parts=dict(I=(FT_I, '- A A - E E', 0), A=(FT_A, 'A A A A E E E E A A A A A A D E', 0), S=(FT_S + up(FT_S), 'G C G G C C D G G C G G C C D G', 0), B=(up(FT_A), 'A A A A E E E E A A A A A A D E', 0)), cover=28),
 dabke_fire=dict(hype=1, seed=768, bpm=132, root=57, scale='hijaz', prog=[0, 0, 6, 0, 3, 1, 0, 0], rhythms=HX, form=HFORM, voice='mizmar', bassline=HB, stab=(0, 6, 8, 12), drums=[SAIDI, {**SAIDI, 'kick': F4}, {**SAIDI, 'kick': F4, 'clap': [4, 12]}, {'dum': [0, 6, 8], 'tek': [2, 3, 5, 11, 12, 14, 15], 'kick': F4, 'clap': [4, 12], 'ohat': OFF}], genre='oriental', cover=29),
 canon=CF(u=.13, pulse=4, switch=2, voice='bell', voice2='lead', order=['1', '2', '3', '3', '2', '1', '3', '2', '3', '3'], parts={'1': (CN_1, CN_C, 0), '2': (CN_2, CN_C, 0), '3': (CN_3, CN_C, 0)}, cover=30),
 laser_show=dict(hype=1, seed=803, bpm=140, root=57, scale='minor', prog=[0, 5, 3, 4], rhythms=dict(a=RD, b=RD, c=RC), form=HFORM + [('o', 'b', 4, 2)], voice='lead', bassline=[[2, 6, 10, 14], [2, 3, 6, 7, 10, 11, 14, 15], [2, 3, 6, 7, 10, 11, 14, 15]], stab=(0, 3, 6, 9, 12), drums=HD, genre='hype', cover=31),
 synth_88=dict(seed=821, bpm=116, root=57, scale='minor', prog=[0, 5, 2, 6], rhythms=RH, form=FORM, voice='pluck', bassline=[EIGHT, EIGHT, EIGHT], drums=[{'hat': F4}, {'kick': F4, 'hat': OFF}, {'kick': F4, 'snare': [4, 12], 'hat': EIGHT}, {'kick': F4, 'snare': [4, 12], 'hat': list(range(16)), 'ohat': [14]}], genre='electro', cover=32),
 william_tell=CF(u=.105, pulse=4, switch=2, voice='piano', voice2='brass', order=['A', 'A', 'A', 'B', 'A', 'C', 'B', 'A', 'C', 'B', 'A', 'C'], parts=dict(A=(WT_A, 'C C C G C C C C', 0), B=(WT_B, 'A A A A D C G G', 0), C=(up(WT_A), 'C C C G C C C C', 0)), cover=33),
 gnawa_night=dict(seed=846, bpm=112, root=50, scale='dorian', prog=[0, 0, 6, 0, 3, 0, 6, 0], rhythms=RH, form=[('i', 'a', 4, 0), ('v', 'b', 8, 1), ('b', 'b', 4, 2), ('d', 'c', 8, 3), ('k', 'a', 4, 1), ('d', 'c', 8, 3)], voice='oud', bassline=[[0, 6, 10], [0, 3, 6, 10, 14], [0, 3, 6, 10, 14]], drums=[{'tek': QRQ}, {'tek': QRQ, 'dum': [0, 10]}, {'tek': QRQ, 'dum': [0, 6, 10], 'kick': [0, 8]}, {'tek': QRQ, 'dum': [0, 6, 10], 'kick': F4, 'clap': [4, 12]}], genre='rhythm', cover=34),
 swan_lake=CF(u=.22, switch=2, voice='bell', voice2='lead', order=['A', 'B', 'A', 'B', 'C', 'A'], parts=dict(A=(SW_A, 'A A F A A A F A', 0), B=(SW_B, 'E A D E', 0), C=(up(SW_B), 'E A D E', 0)), cover=35),
 ama_sunset=dict(hype=1, seed=872, bpm=113, root=57, scale='dorian', prog=[0, 3, 0, 4], rhythms=HX, form=[('i', 'b', 4, 1), ('b', 'a', 4, 2), ('d', 'c', 8, 3), ('k', 'b', 4, 1), ('d', 'c', 14, 3)], voice='piano', bassline=[[0, 7, 10], [3, 6, 10, 14], [0, 3, 6, 7, 10, 13, 14]], bassv='log', stab=(4, 11), drums=[{'hat': EIGHT}, {'hat': list(range(16)), 'kick': [0, 8]}, {'hat': list(range(16)), 'kick': F4, 'tek': [6, 14]}, {'hat': list(range(16)), 'kick': F4, 'clap': [4, 12], 'tek': [3, 6, 11, 14]}], genre='rhythm', cover=36),
 thunder_drop=dict(hype=1, seed=899, bpm=146, root=52, scale='phrygian', prog=[0, 0, 1, 0], rhythms=HX, form=HFORM, voice='cow', bassline=[[0, 8], [0, 8], [0, 4, 6, 10, 12]], bassv='growl', stab=(0, 10), drums=[{'hat': EIGHT}, {'kick': [0, 10], 'hat': EIGHT}, {'kick': [0, 10], 'clap': [8], 'hat': EIGHT}, {'kick': [0, 3, 10], 'clap': [8], 'snare': [8], 'hat': list(range(16)), 'ohat': [6]}], genre='hype', cover=37),
 symphony_40=CF(u=.16, switch=2, voice='piano', voice2='lead', order=['A', 'C', 'B', 'C', 'C', 'B', 'B', 'A', 'C'], parts=dict(A=(S40_A, 'A A D D E E E A', 2), B=(S40_B, 'A e F E', 2), C=(up(S40_A), 'A A D D E E E A', 2)), cover=38),
 auld_lang_syne=CF(u=.22, switch=1, voice='piano', voice2='lead', order=['V', 'C', 'V', 'C', 'K'], parts=dict(V=(AL_V, 'C G C F C G F C', 2), C=(AL_C, 'C G C F C G F C', 2), K=(up(AL_V), 'C G C F C G F C', 2)), cover=39),
 night_drift=dict(hype=1, seed=905, bpm=132, root=54, scale='phrygian', prog=[0, 0, 5, 1], rhythms=HX, form=HFORM, voice='cow', bassline=[[0, 6, 8, 14], [0, 3, 6, 8, 11, 14], [0, 3, 6, 8, 11, 14]], bassv='reese', stab=(0, 6, 12), drums=[{'hat': EIGHT}, {'kick': [0, 6, 10], 'hat': EIGHT}, {'kick': [0, 6, 10], 'clap': [4, 12], 'hat': EIGHT}, {'kick': F4 + [6, 14], 'clap': [4, 12], 'hat': list(range(16)), 'ohat': [2, 10]}], genre='hype', cover=40),
 iron_strings=dict(hype=1, seed=918, bpm=150, root=52, scale='minor', prog=[0, 5, 2, 6], rhythms=HF, form=HFORM[:5] + [('d', 'c', 16, 3), ('o', 'b', 4, 2)], voice='guitar', bassline=[EIGHT, EIGHT, list(range(16))], bassv='reese', stab=(0, 8), drums=[{'hat': F4}, {'kick': [0, 8], 'snare': [4, 12], 'hat': EIGHT}, {'kick': [0, 2, 8, 10], 'snare': [4, 12], 'hat': EIGHT}, {'kick': EIGHT, 'snare': [4, 12], 'ohat': F4, 'hat': EIGHT}], genre='hype', cover=41),
 wahran_nights=dict(hype=1, seed=931, bpm=112, root=57, scale='hijaz', prog=[0, 3, 1, 0], rhythms=HX, form=[('i', 'b', 4, 1), ('b', 'a', 4, 2), ('d', 'c', 8, 3), ('k', 'b', 4, 1), ('d', 'c', 14, 3)], voice='accordion', bassline=[[0, 6, 10], [0, 3, 6, 10, 14], [0, 3, 6, 8, 11, 14]], stab=(3, 6, 11, 14), drums=[MR, {**MR, 'kick': [0, 8]}, {**MR, 'kick': F4}, {'dum': [0, 7, 10], 'tek': [2, 3, 4, 6, 11, 12, 14, 15], 'kick': F4, 'clap': [4, 12], 'ohat': OFF}], genre='oriental', cover=42),
 sugar_plum=CF(u=.115, pulse=4, switch=2, voice='bell', voice2='cow', order=['A', 'A', 'B', 'A', 'A', 'B', 'B', 'A', 'A', 'B', 'A', 'A', 'B', 'B', 'A', 'A'], parts=dict(A=(SP_A, 'e E A e', 2), B=(SP_B, 'e D C e', 2)), cover=43),
 island_steel=dict(hype=1, seed=944, bpm=122, root=60, scale='major', prog=[0, 3, 4, 0], rhythms=HX, form=HFORM, voice='steel', bassline=[[0, 6, 8, 14], [0, 3, 6, 8, 11, 14], [0, 3, 6, 8, 11, 14]], stab=(2, 6, 10, 14), drums=[{'hat': EIGHT}, {'kick': F4, 'hat': EIGHT}, {'kick': F4, 'snare': [3, 6, 11, 14], 'hat': EIGHT}, {'kick': F4, 'snare': [3, 6, 11, 14], 'hat': list(range(16)), 'ohat': OFF, 'tek': [5, 13]}], genre='rhythm', cover=44),
 spring=CF(u=.2, switch=1, voice='pluck', voice2='vox', genre='classical', order=['A', 'A', 'B', 'A', 'B', 'A', 'B', 'C'], parts=dict(A=(VS_1, 'C C C C C G', 2), B=(VS_B, 'C C F G C G G C', 0), C=(up(VS_1), 'C C C C C G', 2)), cover=45),
 sky_high=dict(hype=1, seed=957, bpm=148, root=58, scale='major', prog=[3, 4, 5, 0], rhythms=HX, form=HFORM + [('o', 'b', 4, 2)], voice='vox', bassline=[[0, 8], [0, 6, 8, 14], [0, 3, 6, 10, 12]], bassv='growl', stab=(0, 3, 6, 10, 12), drums=[{'hat': EIGHT}, {'kick': [0, 10], 'hat': EIGHT}, {'kick': [0, 10], 'clap': [8], 'hat': EIGHT}, {'kick': [0, 6, 10], 'clap': [8], 'snare': [8], 'hat': list(range(16))}], genre='electro', cover=46),
 sakura=CF(u=.2, switch=1, voice='oud', voice2='pluck', genre='oriental', order=['A', 'B', 'A', 'B'], parts=dict(A=(SK_A, 'A A A F C E A F C E A A F E', 0), B=(up(SK_A), 'A A A F C E A F C E A A F E', 0)), cover=47),
 hyper_rush=dict(hype=1, seed=970, bpm=172, root=57, scale='minor', prog=[0, 5, 6, 3], rhythms=dict(a=RB, b=RA, c=RD), form=[('i', 'b', 8, 1), ('b', 'a', 4, 2), ('d', 'c', 16, 3), ('k', 'b', 4, 1), ('b', 'a', 4, 2), ('d', 'c', 16, 3)], voice='lead', bassline=[[0, 8], [0, 3, 6, 10], [0, 3, 6, 10, 12]], bassv='reese', stab=(0, 6), drums=[{'hat': EIGHT}, {**DNB, 'hat': EIGHT}, {**DNB, 'hat': EIGHT}, {**DNB, 'hat': list(range(16)), 'ohat': [6]}], genre='electro', cover=48),
 greensleeves=CF(u=.17, bar=6, pulse=3, switch=1, voice='oud', voice2='mizmar', genre='classical', order=['V', 'C', 'V', 'C', 'C'], parts=dict(V=(GS_V, 'A A G G A F E E A A G G A E A A', 2), C=(GS_C, 'C C G G A F E E C C G G A E A A', 2)), cover=49),
 pop_star=dict(hype=1, seed=983, bpm=124, root=57, scale='minor', prog=[5, 6, 0, 2], rhythms=HX, form=HFORM, voice='vox', bassline=[[0, 4, 8, 12], HB[1], [0, 2, 6, 8, 10, 14]], stab=(0, 3, 6, 10), drums=HD, genre='hype', cover=50),
 la_cucaracha=CF(u=.18, switch=1, voice='marimba', voice2='brass', genre='rhythm', order=['A', 'A', 'B', 'A', 'B', 'A', 'B', 'A', 'A'], parts=dict(A=(CU_A, 'C C C G G G G C', 3), B=(CU_B, 'C C F G G G G C', 3)), cover=51),
 dune_drums=dict(hype=1, seed=996, bpm=126, root=55, scale='hijaz', prog=[0, 0, 1, 6], rhythms=HF, form=HFORM, voice='ney', bassline=[[0, 8], [0, 6, 8, 14], [0, 3, 6, 8, 11, 14]], bassv='log', stab=(0, 6, 10), drums=[SAIDI, {**SAIDI, 'kick': [0, 8]}, {**SAIDI, 'kick': F4, 'hat': EIGHT}, {'dum': [0, 3, 6, 8, 11], 'tek': [2, 4, 5, 10, 12, 13, 14, 15], 'kick': F4, 'clap': [4, 12]}], genre='rhythm', cover=52),
 entertainer=CF(u=.15, pulse=4, switch=1, voice='piano', voice2='sax', genre='piano', order=['A', 'B', 'A', 'B', 'A'], parts=dict(A=(EN_A, 'C F C C C F d G C F C C C F G C', 2), B=(EN_B, 'C F C G C F G C', 2)), cover=53),
 sax_nights=dict(hype=1, seed=1010, bpm=122, root=57, scale='dorian', prog=[0, 3, 0, 4], rhythms=HX, form=HFORM, voice='sax', bassline=[[2, 6, 10, 14], [0, 3, 6, 10, 13], [0, 3, 6, 8, 11, 14]], stab=(2, 5, 10, 13), drums=HD, genre='hype', cover=54),
 carol_bells=CF(u=.15, bar=6, pulse=2, switch=2, voice='bell', voice2='strings', order=['A', 'A', 'B', 'C', 'A', 'B', 'B', 'C', 'A'], parts=dict(A=(CB_1 * 8, 'A A G G F F e e', 0), B=(CB_B, 'A G F e A G F e', 0), C=(CB_C, 'E A E A A A F F', 0)), cover=55),
 disco_light=dict(hype=1, seed=1023, bpm=118, root=57, scale='minor', prog=[0, 3, 6, 5], rhythms=HX, form=HFORM, voice='strings', bassline=[EIGHT, [0, 2, 4, 6, 8, 10, 12, 14], [0, 2, 3, 6, 8, 10, 11, 14]], stab=(2, 6, 7, 10, 14), drums=[{'hat': EIGHT}, {'kick': F4, 'ohat': OFF}, {'kick': F4, 'snare': [4, 12], 'ohat': OFF}, {'kick': F4, 'snare': [4, 12], 'clap': [4, 12], 'ohat': OFF, 'hat': list(range(16))}], genre='rhythm', cover=56),
 drunken_sailor=CF(u=.155, switch=1, voice='accordion', voice2='guitar', order=['V', 'C', 'V', 'C', 'K', 'C', 'K'], parts=dict(V=(DS_V, 'D D C C D D C D', 0), C=(DS_C, 'D D C C D D C D', 0), K=(up(DS_V), 'D D C C D D C D', 0)), cover=57),
 titan_march=dict(hype=1, seed=1036, bpm=140, root=50, scale='minor', prog=[0, 5, 2, 6], rhythms=HF, form=HFORM + [('o', 'b', 4, 2)], voice='strings', bassline=[[0, 8], [0, 3, 6, 8, 11, 14], EIGHT], stab=(0, 3, 6, 8, 11, 14), drums=[{'dum': [0, 8]}, {'kick': [0, 8], 'dum': [3, 6, 11, 14]}, {'kick': [0, 6, 8, 14], 'dum': [3, 11], 'snare': [4, 12]}, {'kick': F4, 'dum': [3, 6, 11, 14], 'snare': [4, 12]}], genre='hype', cover=58),
 kalimba_rain=dict(seed=1049, bpm=92, root=60, scale='major', prog=[0, 5, 3, 4], rhythms=RS, form=[('i', 'a', 4, 0), ('v', 'b', 8, 1), ('b', 'b', 8, 2), ('d', 'c', 8, 3)], voice='kalimba', bassline=BS, drums=SOFT, genre='piano', cover=59),
 twinkle=CF(u=.2, bar=4, switch=1, voice='kalimba', voice2='piano', genre='piano', order=['T', 'V', 'T', 'V', 'V'], parts=dict(T=(TW_A, TW_H, 0), V=(TW_V, TW_H, 0)), cover=60),
 algiers_sun=dict(hype=1, seed=1062, bpm=116, root=57, scale='hijaz', prog=[0, 3, 0, 1], rhythms=HF, form=HFORM, voice='mandole', bassline=[[0, 6, 10], [0, 3, 6, 10, 14], [0, 3, 6, 8, 11, 14]], stab=(3, 6, 11, 14), drums=[MAQ[1], {**MAQ[2], 'kick': [0, 8]}, {**MAQ[2], 'kick': F4}, {**MAQ[3], 'kick': F4, 'clap': [4, 12], 'ohat': OFF}], genre='oriental', cover=61),
 toccata=CF(u=.115, pulse=4, switch=1, voice='organ', voice2='lead', genre='classical', order=['T', 'S', 'S', 'S', 'T', 'S', 'S', 'S', 'S'], parts=dict(T=(TF_T, 'D a D D a D a a', 0), S=(TF_S, 'D a D a F C D a', 0)), cover=62),
 aures_fire=dict(hype=1, seed=1075, bpm=128, root=57, scale='phrygian', prog=[0, 0, 1, 0], rhythms=HF, form=HFORM, voice='gasba', bassline=[[0, 8], [0, 6, 8, 14], [0, 3, 6, 8, 11, 14]], bassv='log', stab=(0, 6, 8, 14), drums=[{'dum': [0, 3, 8], 'tek': [6, 12]}, {'dum': [0, 3, 8], 'tek': [6, 12, 14], 'kick': [0, 8]}, {'dum': [0, 3, 8, 11], 'tek': [6, 12, 14], 'kick': F4}, {'dum': [0, 3, 8, 11], 'tek': [2, 5, 6, 10, 12, 13, 14], 'kick': F4, 'clap': [4, 12]}], genre='oriental', cover=63),
 first_light=dict(hype=1, seed=1088, bpm=138, root=54, scale='minor', prog=[0, 5, 2, 6], rhythms=dict(a=RA, b=RD, c=RB), form=[('i', 'a', 4, 1), ('b', 'b', 8, 2), ('d', 'c', 16, 3), ('k', 'a', 4, 1), ('b', 'b', 4, 2), ('d', 'c', 16, 3)], voice='organ', bassline=[OFF, OFF, [2, 3, 6, 7, 10, 11, 14, 15]], stab=(0, 3, 6, 9, 12), drums=HD, genre='electro', cover=64),
 when_saints=CF(u=.165, switch=1, voice='brass', voice2='sax', genre='rhythm', order=['A', 'B', 'A', 'B', 'B'], parts=dict(A=(SM_A, 'C C C C C C G G C C F F C G C C', 6), B=(up(SM_A), 'C C C C C C G G C C F F C G C C', 6)), cover=65),
 robot_dance=dict(hype=1, seed=1101, bpm=126, root=57, scale='minor', prog=[0, 0, 5, 6], rhythms=HF, form=HFORM, voice='chip', bassline=[[0, 3, 6, 10], [0, 3, 6, 8, 11, 14], [0, 2, 3, 6, 8, 10, 11, 14]], bassv='growl', stab=(0, 3, 8, 11), drums=[{'tek': EIGHT}, {'kick': F4, 'tek': OFF}, {'kick': F4, 'clap': [4, 12], 'tek': OFF}, {'kick': [0, 4, 7, 8, 12], 'clap': [4, 12], 'tek': [2, 6, 10, 14, 15], 'hat': list(range(16))}], genre='electro', cover=66),
 scarborough=CF(u=.21, bar=6, pulse=2, switch=1, voice='gasba', voice2='strings', genre='classical', order=['A', 'B', 'A', 'B'], parts=dict(A=(SF_A, 'D D C D F D G D D F F C D C C D', 0), B=(up(SF_A), 'D D C D F D G D D F F C D C C D', 0)), cover=67),
 dust_devil=dict(hype=1, seed=1114, bpm=146, root=52, scale='hijaz', prog=[0, 1, 0, 6], rhythms=HF, form=HFORM + [('o', 'b', 4, 2)], voice='guitar', bassline=[EIGHT, EIGHT, list(range(16))], bassv='reese', stab=(0, 6, 8), drums=[{'dum': [0, 6, 8], 'tek': [3, 10, 14]}, {'kick': [0, 8], 'snare': [4, 12], 'tek': [3, 11]}, {'kick': [0, 6, 8], 'snare': [4, 12], 'hat': EIGHT}, {'kick': [0, 2, 6, 8, 10], 'snare': [4, 12], 'ohat': F4, 'tek': [3, 7, 11, 15]}], genre='hype', cover=68),
)

PAIR = dict(beginner=0, medium=4, advanced=2, expert=1)  # one strong beat in n is a double tile; 0 = never
DIFF = dict(beginner=(.56, 0), medium=(.36, 0), advanced=(.225, 0), expert=(.15, 1))
def chart(mel, beat, name, seed):
    """Keep the strongest melody notes that leave the hand time to move, then assign lanes by contour."""
    gap, dbl = DIFF[name]; r = np.random.RandomState(seed); keep = []
    for n in sorted(mel, key=lambda n: (-n[4], n[0])):
        if all(abs(n[0] - k[0]) >= gap - 1e-6 for k in keep): keep.append(n)
    keep.sort(); out = []; prev = -1; pm = None; hist = []; busy = [0.] * 4; strong = 0; every = PAIR[name]
    for i, (t, d, m, v, st) in enumerate(keep):
        nx = keep[i + 1][0] if i + 1 < len(keep) else 1e9
        hist = (hist + [m])[-12:]; lo, hi = min(hist), max(hist); want = 1.5 if hi == lo else (m - lo) / (hi - lo) * 3
        fast = t - (keep[i - 1][0] if i else -9) < .3
        cand = [l for l in range(4) if busy[l] <= t + 1e-6 and not (l == prev and (fast or m != pm))] or [l for l in range(4) if busy[l] <= t + 1e-6]
        lane = min(cand, key=lambda l: abs(l - want) + r.rand() * .3)
        hold = d if d >= max(.62, beat * 1.4) else 0
        hold = min(hold, nx - t - .14) if hold else 0; hold = round(hold, 3) if hold >= .45 else 0
        out.append([round(t, 4), lane, hold]); busy[lane] = t + hold + .22
        strong += st == 2
        if every and st == 2 and strong % every == 0 and nx - t >= (.14 if name == 'expert' else .2) and (not hold or name in ('advanced', 'expert')):
            o = [l for l in range(4) if abs(l - lane) >= 2 and busy[l] <= t] or [l for l in range(4) if l != lane and busy[l] <= t]
            if o: out.append([round(t, 4), o[0], hold]); busy[o[0]] = t + hold + .22
        prev, pm = lane, m
    return out

lead_v = lead
def build(sid, sound=True):
    c = SONGS[sid]; np.random.seed(1); mel, other, drums, end, beat = (original if 'seed' in c else classical)(c)
    mel.sort()
    if not sound:  # same notes, new tiles: the finished audio stays as it is
        p = f'{ROOT}/data/charts/{sid}.json'; old = json.load(open(p)); old['charts'] = {k: chart(mel, beat, k, 100 + i) for i, k in enumerate(DIFF)}
        json.dump(old, open(p, 'w'), separators=(',', ':')); return sid, {k: len(v) for k, v in old['charts'].items()}
    mx = Mix(end); play = VOICE[c['voice']]; hype = c.get('hype'); r = np.random.RandomState(3)
    for t, d, m, v, _ in mel:
        if t >= c.get('at', 1e9) - 1e-6: play = VOICE[c['voice2']]
        mx.add('lead', t, play(m, d, v), .08)
        if hype and play in (lead_v, VOICE['brass']): mx.add('lead', t, play(m - 12, d, v * .5), -.1)
        if c['voice'] == 'pluck' and d > .3: mx.add('lead', t, play(m + 12, d, v * .35), -.2)
    for k, t, d, m, v in other:
        if k == 'pad': mx.add('pad', t, pad(m, d, v), (m % 5 - 2) * .25)
        elif k == 'bass': mx.add('bass', t, (dict(reese=reese, log=logdrum, growl=growl)[c['bassv']] if c.get('bassv') else bass)(m, d, v))
        elif k == 'rise': mx.add('drum', t, riser(d))
        elif k == 'acc' and hype: mx.add('acc', t, pluck(m, d, v), .5 if m % 2 else -.5)
        elif k == 'acc': mx.add('acc', t, (piano if c['voice'] == 'piano' else pluck)(m, d, v), .4 if m % 2 else -.4)
        else: mx.add('acc', t, piano(m, d, v * 1.5), -.15)
    K = dict(clap=(clap(), .8), crash=(crash(), .6), kick=(punch(), .95) if hype else (kick(), 1.), snare=(snare(), .62), hat=(hat(), .5), ohat=(hat(True), .55), dum=(dum(), .95), tek=(tek(), .5))
    for ins, t in drums: mx.add('drum', t, K[ins][0] * K[ins][1] * r.uniform(.9, 1), dict(hat=.25, ohat=-.2, tek=.2).get(ins, 0))
    y = mx.render([t for i, t in drums if i == 'kick']); y = y[:int((end + 1.5) * SR)]; f = int(1.4 * SR); y[-f:] *= np.linspace(1, 0, f)[:, None]
    with tempfile.NamedTemporaryFile(suffix='.wav') as w:
        wavfile.write(w.name, SR, (y * 32767).astype(np.int16))
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', w.name, '-c:a', 'libvorbis', '-q:a', '3', f'{ROOT}/audio/songs/{sid}.ogg'], check=True)
    ch = {k: chart(mel, beat, k, 100 + i) for i, k in enumerate(DIFF)}
    bpm = c.get('bpm') or round(60 / beat)
    json.dump(dict(song=sid, version=1, bpm=bpm, length=round(len(y) / SR, 3), charts=ch), open(f'{ROOT}/data/charts/{sid}.json', 'w'), separators=(',', ':'))
    return sid, dict(bpm=bpm, length=round(len(y) / SR, 1), notes={k: len(v) for k, v in ch.items()})

def sfx():
    t = np.arange(int(.09 * SR)) / SR; w = lambda n, y: wavfile.write(f'{ROOT}/audio/sfx/{n}.wav', SR, (np.clip(y, -1, 1) * 32767).astype(np.int16))
    w('tap', np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 70) * .35)
    t = np.arange(int(.25 * SR)) / SR; w('miss', np.sin(2 * np.pi * (150 * t - 120 * t * t)) * np.exp(-t * 16) * .6)
    t = np.arange(int(.08 * SR)) / SR; w('click', np.sin(2 * np.pi * 900 * t) * np.exp(-t * 60) * .3)
    y = np.zeros(int(1.1 * SR))
    for i, m in enumerate((69, 73, 76, 81)): b = bell(m + 12, .5, .7); k = int(i * .09 * SR); b = b[:len(y) - k]; y[k:k + len(b)] += b
    w('win', y * .6)
    y = np.zeros(int(.6 * 40 * SR)); c = np.sin(2 * np.pi * 1100 * t) * np.exp(-t * 60) * .6
    for i in range(40): k = int(round(i * .6 * SR)); y[k:k + len(c)] += c[:len(y) - k]
    w('metronome', y)
if __name__ == '__main__':
    only = '--charts' in sys.argv; ids = [a for a in sys.argv[1:] if a[0] != '-'] or list(SONGS)
    if not sys.argv[1:]: sfx()
    with ProcessPoolExecutor(4) as ex:
        for sid, info in ex.map(build, ids, [not only] * len(ids)): print(sid, info)
