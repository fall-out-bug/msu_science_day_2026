"""Render «Ребром» with the Sound Blaster-style patch and the original room.

Requires numpy, soundfile, pyloudnorm for authoring.
"""

from pathlib import Path

import numpy as np
import pyloudnorm as pyln
import soundfile as sf

from render_receiver import ANSWER, LENGTH, PEDAL, UPPER, hz, stereo_room

RATE = 32_000
TAU = np.pi * 2
OUTPUT = Path(__file__).parent / "assets" / "audio" / "ngc5023-edge-on-fm-room.wav"


def voice(time, phase, duration, attack, release, upper):
    if upper:
        modulator = (.42 + 1.68 * np.exp(-time / .27)) * np.sin(2 * phase)
        strength = .72 + .28 * np.exp(-time / .68)
    else:
        modulator = (.33 + .74 * np.exp(-time / .41)) * np.sin(phase)
        strength = .84 + .16 * np.exp(-time / 1.17)
    key = np.minimum(np.minimum(time / (.042 + .15 * attack), (duration - time) / (.70 * release)), 1.0)
    return np.sin(np.pi * key / 2) ** 2 * strength * np.sin(phase + modulator)


def render():
    dry = np.zeros((round(LENGTH * RATE), 2))
    for upper, part, panning in (
        (False, PEDAL, (-.13, .22, -.15, .12, -.09, .18)),
        (True, ANSWER, (-.26, .03, .08, -.26)),
        (True, UPPER, (.21, .13, .18, .13)),
    ):
        for (start, pitch, duration, attack, release, level), pan in zip(part, panning):
            time = np.arange(round(duration * RATE)) / RATE
            note = voice(time, TAU * hz(pitch) * time, duration, attack, release, upper)
            gains = np.sqrt([(1 - pan) / 2, (1 + pan) / 2])
            begin = round(start * RATE)
            dry[begin:begin + len(time)] += level * note[:, None] * gains

    room = stereo_room(dry, RATE)
    time = np.arange(len(room)) / RATE
    room *= np.clip((LENGTH - time) / .22, 0, 1)[:, None]
    meter = pyln.Meter(RATE)
    room *= 10 ** ((-22.0 - meter.integrated_loudness(room)) / 20)
    assert np.max(np.abs(room)) < .85
    sf.write(OUTPUT, room, RATE, subtype="PCM_16")


if __name__ == "__main__":
    render()
