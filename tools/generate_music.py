#!/usr/bin/env python3
"""Generate the original Art Deco theme used by the Godot game.

The composition is deliberately longer than a short chiptune loop: eight slow
bars in D minor, with a music-box lead, bass, arpeggios, pad, bells, and stereo
reverb. Run with Python 3 and NumPy to regenerate assets/art_deco_theme.wav.
"""
from pathlib import Path
import wave

import numpy as np

SR = 22050
DURATION = 32.0
N = int(SR * DURATION)
TAU = 2.0 * np.pi

# D minor, Bb major, F major, C major, G minor, A major, D minor, A major.
CHORDS = [
    [50, 57, 62, 65],
    [46, 53, 58, 62],
    [41, 48, 53, 57],
    [48, 55, 60, 64],
    [43, 50, 55, 58],
    [45, 52, 57, 61],
    [50, 57, 62, 65],
    [45, 52, 57, 61],
]

# Eight phrases, one per bar. -1 is a rest. The changing contour avoids the
# immediate repetition of a single eight-note loop.
MELODY = [
    74, -1, 77, 76, 74, -1, 69, -1,
    70, 74, 77, -1, 76, 74, 70, -1,
    72, 77, 76, 72, 69, -1, 72, -1,
    76, 79, 77, 76, 72, -1, 74, -1,
    74, 70, 67, 70, 74, -1, 77, -1,
    73, 76, 81, 79, 76, 73, -1, -1,
    74, 77, 81, 79, 77, 74, 72, 69,
    73, 76, 79, 76, 73, -1, 69, -1,
]
ARP_PATTERN = [0, 1, 2, 3, 2, 1, 0, 2, 1, 2, 3, 2, 1, 0, 2, 1]


def hz(note):
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def envelope(local, duration, kind):
    if kind == "pad":
        return np.minimum(local / 0.8, 1.0) * np.minimum((duration - local) / 0.8, 1.0)
    if kind == "bass":
        return np.minimum(local / 0.02, 1.0) * np.exp(-local * 2.5) * np.minimum((duration - local) / 0.10, 1.0)
    if kind == "arp":
        return np.minimum(local / 0.01, 1.0) * np.exp(-local * 7.0) * np.minimum((duration - local) / 0.03, 1.0)
    if kind == "bell":
        return np.minimum(local / 0.01, 1.0) * np.exp(-local * 2.2) * np.minimum((duration - local) / 0.15, 1.0)
    # Music-box lead: a soft attack and a long, gentle decay.
    return np.minimum(local / 0.015, 1.0) * np.exp(-local * 4.5) * np.minimum((duration - local) / 0.08, 1.0)


def add_note(left, right, start, duration, note, amp, pan=0.0, kind="lead"):
    first = int(start * SR)
    count = min(int(duration * SR), N - first)
    if count <= 0 or note < 0:
        return
    local = np.arange(count, dtype=np.float64) / SR
    frequency = hz(note)
    phase = TAU * frequency * local
    if kind == "pad":
        signal = np.sin(phase) + 0.22 * np.sin(phase * 2.0)
    elif kind == "bass":
        signal = np.sin(phase) + 0.18 * np.sin(phase * 2.0)
    elif kind == "bell":
        signal = np.sin(phase) + 0.32 * np.sin(phase * 2.01) + 0.12 * np.sin(phase * 3.98)
    else:
        signal = np.sin(phase) + 0.28 * np.sin(phase * 2.0) + 0.08 * np.sin(phase * 3.0)
    signal *= envelope(local, duration, kind) * amp
    # Equal-ish power panning keeps the center present without clipping.
    left_gain = 1.0 - max(pan, 0.0)
    right_gain = 1.0 + min(pan, 0.0)
    left[first:first + count] += signal * left_gain
    right[first:first + count] += signal * right_gain


def main():
    left = np.zeros(N, dtype=np.float64)
    right = np.zeros(N, dtype=np.float64)

    # Slow sustained chord bed.
    for bar, chord in enumerate(CHORDS):
        for index, note in enumerate(chord[1:]):
            add_note(left, right, bar * 4.0, 4.0, note, 0.022, (index - 1) * 0.22, "pad")

    # A restrained bass pulse, with a fifth on the second beat of each bar.
    for step in range(64):
        chord = CHORDS[(step // 8) % len(CHORDS)]
        note = chord[0] - 12 + (7 if step % 4 == 2 else 0)
        add_note(left, right, step * 0.5, 0.46, note, 0.085, 0.0, "bass")

    # A quiet, alternating arpeggio gives the theme motion without a drum beat.
    for step in range(128):
        chord = CHORDS[(step // 16) % len(CHORDS)]
        note = chord[ARP_PATTERN[step % 16]] + 12
        pan = -0.22 if step % 2 == 0 else 0.22
        add_note(left, right, step * 0.25, 0.23, note, 0.030, pan, "arp")

    # The lead is the main melodic voice.
    for step, note in enumerate(MELODY):
        if note >= 0:
            pan = 0.12 * np.sin(step * 0.7)
            add_note(left, right, step * 0.5, 0.46, note, 0.105, pan, "lead")

    # Sparse bells mark the larger sections rather than every bar.
    for bar in (0, 2, 4, 6):
        chord = CHORDS[bar]
        add_note(left, right, bar * 4.0, 1.8, chord[2] + 24, 0.045, 0.28, "bell")

    # A small stereo cross-delay creates a soft, spacious Art Deco ambience.
    dry_left = left.copy()
    dry_right = right.copy()
    for delay_seconds, gain in ((0.17, 0.16), (0.31, 0.10), (0.47, 0.06)):
        delay = int(delay_seconds * SR)
        left[delay:] += dry_right[:-delay] * gain
        right[delay:] += dry_left[:-delay] * gain

    # Short edge fades make the manual loop restart click-free.
    time = np.arange(N, dtype=np.float64) / SR
    fade = np.minimum(time / 0.08, 1.0) * np.minimum((DURATION - time) / 0.12, 1.0)
    left *= fade
    right *= fade

    peak = max(float(np.max(np.abs(left))), float(np.max(np.abs(right))))
    scale = 0.82 / peak if peak > 0.0 else 1.0
    stereo = np.stack((left * scale, right * scale), axis=1)
    pcm = (np.clip(stereo, -1.0, 1.0) * 32767.0).astype("<i2")

    output = Path(__file__).resolve().parents[1] / "assets" / "art_deco_theme.wav"
    output.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(output), "wb") as wav:
        wav.setnchannels(2)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(pcm.tobytes())
    print(f"Wrote {output} ({DURATION:.0f}s, stereo, {SR} Hz)")


if __name__ == "__main__":
    main()
