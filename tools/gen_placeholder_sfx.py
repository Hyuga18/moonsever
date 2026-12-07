#!/usr/bin/env python3
"""Generate deterministic placeholder combat SFX WAVs for Moonsever v0.1 (MS-35).

License: original project-generated procedural audio (CC0-1.0 equivalent).
Run from repo root: python3 tools/gen_placeholder_sfx.py
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
OUT_DIR = os.path.join("assets", "sfx")


def write_wav(filename: str, samples: list[float]) -> None:
    path = os.path.join(OUT_DIR, filename)
    os.makedirs(OUT_DIR, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.85 / peak if peak > 1e-6 else 1.0
    frames = bytearray()
    for s in samples:
        clamped = max(-1.0, min(1.0, s * scale))
        frames.extend(struct.pack("<h", int(clamped * 32767.0)))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(bytes(frames))


def gen_slash() -> list[float]:
    rng = random.Random(101)
    dur = 0.11
    n = int(SAMPLE_RATE * dur)
    out: list[float] = []
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        env = math.sin(math.pi * 0.5 * min(1.0, u / 0.35)) if u < 0.35 else (1.0 - (u - 0.35) / 0.65) ** 1.8
        noise = rng.uniform(-1.0, 1.0)
        cutoff = 0.12 + 0.52 * (1.0 - u)
        lp += cutoff * (noise - lp)
        tone = math.sin(2.0 * math.pi * (520.0 - 300.0 * u) * t) * 0.25
        out.append((lp * 0.85 + tone) * env)
    return out


def gen_impact() -> list[float]:
    rng = random.Random(202)
    dur = 0.10
    n = int(SAMPLE_RATE * dur)
    out: list[float] = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        freq = 165.0 * ((1.0 - u) ** 1.6) + 48.0
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        thud = math.sin(phase) * ((1.0 - u) ** 1.5)
        crack = rng.uniform(-1.0, 1.0) * math.exp(-t * 68.0) * 0.55
        out.append(thud + crack)
    return out


def gen_parry() -> list[float]:
    dur = 0.24
    n = int(SAMPLE_RATE * dur)
    out: list[float] = []
    partials = [(1180.0, 1.0, 13.0), (1790.0, 0.55, 16.0), (2640.0, 0.35, 22.0), (3520.0, 0.2, 28.0)]
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.002)
        val = sum(amp * math.sin(2.0 * math.pi * f * t) * math.exp(-t * dec) for f, amp, dec in partials)
        out.append(val * attack)
    return out


def gen_eclipse() -> list[float]:
    rng = random.Random(404)
    dur = 0.30
    n = int(SAMPLE_RATE * dur)
    out: list[float] = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        freq = 120.0 * ((1.0 - u) ** 1.2) + 42.0
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        boom = math.sin(phase) * math.exp(-t * 7.5)
        chime = (
            0.35 * math.sin(2.0 * math.pi * 660.0 * t)
            + 0.28 * math.sin(2.0 * math.pi * 990.0 * t)
        ) * math.exp(-t * 9.0)
        burst = rng.uniform(-1.0, 1.0) * math.exp(-t * 28.0) * 0.35
        out.append(boom + chime + burst)
    return out


def gen_resonance() -> list[float]:
    dur = 0.14
    n = int(SAMPLE_RATE * dur)
    out: list[float] = []
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.003)
        ping = (
            math.sin(2.0 * math.pi * 1568.0 * t) * math.exp(-t * 20.0)
            + 0.45 * math.sin(2.0 * math.pi * 2349.0 * t) * math.exp(-t * 24.0)
        )
        out.append(ping * attack)
    return out


def gen_wailer_windup() -> list[float]:
    dur = 0.36
    n = int(SAMPLE_RATE * dur)
    out: list[float] = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        vib = 18.0 * math.sin(2.0 * math.pi * 11.0 * t)
        freq = 360.0 + 460.0 * (u ** 1.4) + vib
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        env = math.sin(math.pi * 0.5 * min(1.0, u / 0.75)) if u < 0.75 else (1.0 - (u - 0.75) / 0.25)
        val = 0.7 * math.sin(phase) + 0.25 * math.sin(phase * 2.0)
        out.append(val * max(0.0, env))
    return out


def gen_realm_open() -> list[float]:
    dur = 0.42
    n = int(SAMPLE_RATE * dur)
    out: list[float] = []
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / dur
        freq = 110.0 - 42.0 * (u ** 0.7)
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        attack = math.sin(math.pi * 0.5 * min(1.0, t / 0.028))
        release = math.cos(math.pi * 0.5 * max(0.0, (u - 0.55) / 0.45)) if u > 0.55 else 1.0
        sub = math.sin(phase) * 0.78
        shimmer = (
            0.30 * math.sin(2.0 * math.pi * 220.0 * t)
            + 0.24 * math.sin(2.0 * math.pi * 330.0 * t)
            + 0.16 * math.sin(2.0 * math.pi * 495.0 * t)
        ) * math.exp(-t * 3.8)
        out.append((sub + shimmer) * attack * max(0.0, release))
    return out


def main() -> None:
    write_wav("slash.wav", gen_slash())
    write_wav("impact.wav", gen_impact())
    write_wav("parry.wav", gen_parry())
    write_wav("eclipse.wav", gen_eclipse())
    write_wav("resonance.wav", gen_resonance())
    write_wav("wailer_windup.wav", gen_wailer_windup())
    write_wav("realm_open.wav", gen_realm_open())
    print(f"Generated 7 placeholder WAV files in {OUT_DIR}/")


if __name__ == "__main__":
    main()
