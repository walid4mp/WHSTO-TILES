#!/usr/bin/env python3
"""Measures the finished .ogg files: is there really a sound where each expert tile sits?"""
import json, os, subprocess, sys
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); SR = 22050; bad = 0
for s in json.load(open(f'{ROOT}/data/songs.json')):
    x = np.frombuffer(subprocess.run(['ffmpeg', '-loglevel', 'error', '-i', f"{ROOT}/audio/songs/{s['id']}.ogg", '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True).stdout, np.float32)
    H, N = 64, 512; f = np.lib.stride_tricks.sliding_window_view(np.pad(x, (N // 2, N)), N)[::H] * np.hanning(N); m = np.log1p(30 * np.abs(np.fft.rfft(f, axis=1)))
    flux = np.r_[0, np.maximum(0, np.diff(m, axis=0)).sum(1)]; flux = np.convolve(flux, np.ones(5) / 5, 'same'); err = []
    for t, _, _ in json.load(open(f"{ROOT}/data/charts/{s['id']}.json"))['charts']['expert']:
        i = int(t * SR / H); w = int(.05 * SR / H); seg = flux[i - w:i + w + 1]; err.append((int(seg.argmax()) - w) * H / SR * 1000)
    err = np.array(err); med, near = np.median(err), np.mean(np.abs(err - np.median(err)) < 20); okay = abs(med) < 15 and near > .8; bad += not okay
    print(f"{'ok  ' if okay else 'FAIL'} {s['id']:14s} median offset {med:+5.1f} ms, {near:.0%} of tiles within 20 ms of a sound")
sys.exit(1 if bad else 0)
