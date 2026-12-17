"""Makes the sounds of the app out of nothing: python scripts/look/sounds.py (needs numpy)."""
import wave
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).parents[2] / "App/Looks/Open/sounds"


def note(freq, seconds, *, to=None, decay=9.0, attack=0.004, bright=0.25, at=0.0):
    """A soft bell. `to` slides it to another note."""
    t = np.arange(int(seconds * RATE)) / RATE
    f = np.full_like(t, freq) if to is None else freq * (to / freq) ** np.minimum(t / (seconds * 0.5), 1)
    phase = 2 * np.pi * np.cumsum(f) / RATE
    body = np.sin(phase) + bright * np.sin(2 * phase) * np.exp(-t * decay * 1.6) + bright * 0.5 * np.sin(3.01 * phase) * np.exp(-t * decay * 2.5)
    sound = body * np.exp(-t * decay) * np.minimum(t / attack, 1) * np.minimum((seconds - t) / 0.01, 1)
    return np.concatenate([np.zeros(int(at * RATE)), sound])


def click(seconds=0.03, *, tone=2300, at=0.0):
    rng = np.random.default_rng(7)
    t = np.arange(int(seconds * RATE)) / RATE
    hiss = np.convolve(rng.standard_normal(t.size), np.ones(5) / 5, "same")
    sound = (0.5 * hiss + np.sin(2 * np.pi * tone * t)) * np.exp(-t * 190) * np.minimum(t / 0.0008, 1)
    return np.concatenate([np.zeros(int(at * RATE)), sound])


def mix(*parts):
    out = np.zeros(max(p.size for p in parts))
    for p in parts:
        out[: p.size] += p
    return out


def room(sound, seconds=0.35, amount=0.22):
    """A little echo, so that it does not end cold."""
    rng = np.random.default_rng(3)
    t = np.arange(int(seconds * RATE)) / RATE
    tail = rng.standard_normal(t.size) * np.exp(-t * 14)
    tail /= np.sqrt(np.sum(tail**2))
    size = sound.size + tail.size
    wet = np.fft.irfft(np.fft.rfft(sound, size) * np.fft.rfft(tail, size), size)
    return np.concatenate([sound, np.zeros(tail.size)]) + amount * wet


C5, D5, E5, G5, A5, B5, C6, E6, G6 = 523.25, 587.33, 659.25, 783.99, 880.0, 987.77, 1046.5, 1318.5, 1567.98
SOUNDS = {  # the sound and how loud it peaks
    "tab": (mix(click(), click(tone=3100, at=0.028)), 0.30),
    "select": (mix(click(0.02), note(A5, 0.11, to=E6, decay=32, bright=0.1)), 0.34),
    "back": (mix(click(0.02, tone=1700), note(E5, 0.13, to=B5 / 2, decay=28, bright=0.1)), 0.34),
    "mark": (room(mix(note(G5 / 2, 0.10, to=G5, decay=26), note(C6, 0.22, decay=18, at=0.07)), 0.2), 0.42),
    "destination": (room(mix(note(E5, 0.22, decay=13), note(B5, 0.5, decay=8, at=0.09))), 0.5),
    "start": (room(mix(note(C5, 0.2, decay=12), note(G5, 0.22, decay=11, at=0.1), note(C6, 0.55, decay=7, at=0.2))), 0.55),
    "turn": (room(mix(note(A5, 0.16, decay=15), note(E6, 0.34, decay=10, at=0.12)), 0.2, 0.15), 0.55),
    "reroute": (room(mix(note(E5, 0.16, to=D5, decay=14), note(A5, 0.3, decay=11, at=0.15)), 0.2, 0.15), 0.45),
    "arrive": (room(mix(*(note(f, 0.9 if f == G6 else 0.45, decay=5 if f == G6 else 8, at=0.11 * i) for i, f in enumerate((C5, E5, G5, C6, G6)))), 0.5), 0.6),
}

OUT.mkdir(parents=True, exist_ok=True)
for name, (sound, peak) in SOUNDS.items():
    sound = sound * peak / np.max(np.abs(sound))
    with wave.open(str(OUT / f"{name}.wav"), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())
    print(f"{name:12} {sound.size / RATE:.2f} s")
