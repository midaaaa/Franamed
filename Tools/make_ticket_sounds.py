#!/usr/bin/env python3
"""Synthesises the ticket sounds into Franamed/Resources/Sounds.

All sounds are generated here from noise and sine partials, so they carry no licence or attribution.
Swap any file for a recording with the same name (.caf or .wav) and the app picks it up.

- ticket_tooth_N   one perforation tooth on thick glossy card stock giving way: a hard bright snap,
                   a short fibre crackle, and a soft low knock of the card in the hand.
- ticket_flight    the ticket thrown off the screen: a band of air that sweeps up and fades.
- ticket_flip      the PvP ticket turning over: a softer, lower flap with a faint rustle.

Run: python3 Tools/make_ticket_sounds.py   (needs numpy, scipy; uses macOS afconvert)
"""

import os
import subprocess
import tempfile

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

RATE = 48_000
OUT = os.path.join(os.path.dirname(__file__), "..", "Franamed", "Resources", "Sounds")


def bandpass(x, low, high, order=2):
    return sosfilt(butter(order, [low, high], btype="band", fs=RATE, output="sos"), x)


def highpass(x, cutoff, order=2):
    return sosfilt(butter(order, cutoff, btype="high", fs=RATE, output="sos"), x)


def lowpass(x, cutoff, order=2):
    return sosfilt(butter(order, cutoff, btype="low", fs=RATE, output="sos"), x)


def seconds(n):
    return int(n * RATE)


def envelope(length, attack, decay):
    t = np.arange(length) / RATE
    rise = np.clip(t / max(attack, 1e-5), 0, 1)
    return rise * np.exp(-np.maximum(t - attack, 0) / decay)


def fade_tail(x, ms=4):
    n = min(len(x), seconds(ms / 1000))
    x[-n:] *= np.linspace(1, 0, n)
    return x


def normalise(x, peak):
    return x / max(np.max(np.abs(x)), 1e-9) * peak


def tooth(rng):
    length = seconds(0.075)
    out = np.zeros(length)

    # The snap: a very short, bright burst — glossy coating cracking.
    snap = bandpass(rng.standard_normal(length), 2200 + rng.uniform(-300, 300), 7800)
    out += snap * envelope(length, 0.0004, 0.0035 + rng.uniform(0, 0.0012)) * 1.0

    # Fibres letting go just after: a few tiny impulses, high-passed so they read as paper, not static.
    crackle = np.zeros(length)
    start = seconds(0.003)
    for _ in range(rng.integers(4, 8)):
        at = start + seconds(rng.uniform(0, 0.022))
        width = seconds(rng.uniform(0.0003, 0.0009))
        crackle[at:at + width] += rng.standard_normal(width) * rng.uniform(0.3, 0.8)
    out += highpass(crackle, 3000) * envelope(length, 0.001, 0.012) * 0.55

    # Context: the card's body and the hand holding it — a short, low, damped knock.
    t = np.arange(length) / RATE
    pitch = 190 + rng.uniform(-25, 35)
    body = np.sin(2 * np.pi * pitch * t) + 0.35 * np.sin(2 * np.pi * pitch * 2.7 * t)
    out += body * envelope(length, 0.0008, 0.009) * 0.32

    # A little low-mid "paper" thickness under the snap.
    mid = bandpass(rng.standard_normal(length), 500, 1600)
    out += mid * envelope(length, 0.0005, 0.006) * 0.35

    return fade_tail(normalise(out, 0.92))


def pink(rng, length):
    """Pink-ish noise: softer than white, closer to moving air."""
    white = rng.standard_normal(length)
    spectrum = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(length, 1 / RATE)
    spectrum[1:] /= np.sqrt(freqs[1:])
    spectrum[0] = 0
    return np.fft.irfft(spectrum, length)


def swept(noise, centres, q):
    """A state-variable band-pass whose centre moves sample by sample — a smooth sweep, no grain."""
    out = np.zeros_like(noise)
    low = band = 0.0
    damping = 1.0 / q
    for i, x in enumerate(noise):
        f = 2 * np.sin(np.pi * min(centres[i], RATE / 6) / RATE)
        low += f * band
        high = x - low - damping * band
        band += f * high
        out[i] = band
    return out


def flight(rng):
    """Air rushing past a card thrown off the screen: rises, peaks as it passes, falls away (doppler)."""
    duration = 0.34
    length = seconds(duration)
    t = np.arange(length) / RATE
    p = t / duration
    noise = pink(rng, length)

    centre = 380 + 1500 * np.exp(-((p - 0.38) / 0.2) ** 2) + 260 * (1 - p)
    air = swept(noise, centre, 1.6)
    body = swept(noise, centre * 0.45, 0.9) * 0.6

    rise = np.clip(p / 0.38, 0, 1) ** 2
    fall = np.clip((1 - p) / 0.62, 0, 1) ** 1.6
    shape = np.minimum(rise, 1) * fall
    out = (air + body) * shape
    return fade_tail(normalise(out, 0.5), ms=25)


def flip(rng):
    """The card turning over: one soft flap of air with a faint paper rustle."""
    duration = 0.26
    length = seconds(duration)
    t = np.arange(length) / RATE
    p = t / duration
    noise = pink(rng, length)

    centre = 520 + 650 * np.sin(np.pi * np.clip(p / 0.75, 0, 1))
    flap = swept(noise, centre, 1.2) * np.sin(np.pi * np.clip(p / 0.75, 0, 1)) ** 2

    # A few dry fibre ticks while it turns, then the landing.
    rustle = np.zeros(length)
    for _ in range(5):
        at = seconds(rng.uniform(0.04, 0.16))
        width = seconds(0.0008)
        rustle[at:at + width] += rng.standard_normal(width) * rng.uniform(0.2, 0.45)
    rustle = bandpass(rustle, 2500, 7000)

    out = flap + rustle * 0.25
    return fade_tail(normalise(out, 0.5), ms=12)


def write(name, samples):
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        wav = os.path.join(folder, name + ".wav")
        wavfile.write(wav, RATE, (np.clip(samples, -1, 1) * 32767).astype(np.int16))
        caf = os.path.join(OUT, name + ".caf")
        subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16@48000", "-c", "1", wav, caf], check=True)
        print("wrote", os.path.relpath(caf))


def main():
    rng = np.random.default_rng(20261122)
    for index in range(1, 5):
        write(f"ticket_tooth_{index}", tooth(rng))
    write("ticket_flight", flight(rng))
    write("ticket_flip", flip(rng))


if __name__ == "__main__":
    main()
