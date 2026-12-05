"""Render three synchronized parts from the «Ребром» score.

Requires numpy, soundfile, pyloudnorm for authoring. Use --preview PATH to
also write a stereo example of finding the parts in order.
"""

import argparse
from pathlib import Path

import numpy as np
import pyloudnorm as pyln
import soundfile as sf

RATE = 24_000
LENGTH = 16.4
TAU = np.pi * 2
ASSETS = Path(__file__).parent / "assets" / "audio" / "receiver"

# Delay in seconds, gain, share sent to the opposite channel.
ROOM = (
    (.044, .111, .70), (.072, .102, .29), (.113, .089, .52), (.162, .064, .75),
    (.234, .043, .38), (.302, .036, .74), (.396, .025, .48), (.509, .021, .59),
    (.647, .014, .61), (.802, .010, .72), (.992, .007, .52), (1.145, .004, .51),
)

# Entry, MIDI pitch, length, attack, release, weight.
PEDAL = (
    (.38, 43, 6.56, 1.29, 1.55, .28),
    (2.12, 50, 4.65, 1.48, 1.27, .053),
    (7.30, 39, 3.80, 1.18, 1.31, .19),
    (8.01, 46, 3.45, 1.16, 1.39, .061),
    (10.91, 43, 4.22, 1.08, 1.95, .22),
    (12.07, 50, 2.92, 1.24, 1.23, .052),
)
ANSWER = (
    (3.47, 75, 1.39, .57, .70, .071),
    (5.62, 70, 1.04, .38, .56, .099),
    (9.67, 75, 2.15, .55, .79, .159),
    (12.32, 70, 2.48, .95, .92, .075),
)
UPPER = (
    (1.80, 74, 3.02, .91, 1.32, .195),
    (4.38, 72, 1.78, .54, .77, .163),
    (7.91, 77, 2.81, .80, 1.09, .174),
    (11.00, 74, 3.87, .82, 1.60, .166),
)


def time_for(duration):
    return np.arange(round(duration * RATE)) / RATE


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def swell(t, attack, release):
    length = t.size / RATE
    envelope = np.minimum(np.minimum(t / attack, (length - t) / release), 1.0)
    return np.sin(np.pi * envelope / 2) ** 2


def pipe(t, phase, attack, release):
    harmonics = ((.5, .08), (1, .66), (2, .22), (3, .075), (4, .024))
    flute = sum(gain * np.sin(ratio * phase + .34 * ratio) for ratio, gain in harmonics)
    return swell(t, .56 * attack, .77 * release) * flute


def fm(t, phase, attack, release):
    mod = (.51 + 1.65 * np.exp(-t / .22)) * np.sin(2 * phase)
    force = .70 + .30 * np.exp(-t / .63)
    return swell(t, .04 + .15 * attack, .72 * release) * force * np.sin(phase + mod)


def lead_fm(t, phase, attack, release):
    # A different ratio keeps the sustained lead distinct from the FM reply.
    modulator = (.24 + 1.17 * np.exp(-t / .56)) * np.sin(phase)
    breath = .95 + .05 * np.sin(TAU * .48 * t)
    return swell(t, .62 * attack, .81 * release) * breath * np.sin(phase + modulator)


def theme(notes, patch):
    score = np.zeros(round(LENGTH * RATE))
    for start, pitch, duration, attack, release, gain in notes:
        t = time_for(duration)
        begin = round(start * RATE)
        score[begin:begin + len(t)] += gain * patch(t, TAU * hz(pitch) * t, attack, release)
    return score


def stereo_room(dry, rate, direct=None):
    room = dry.copy() if direct is None else direct
    for seconds, gain, cross in ROOM:
        lag = round(seconds * rate)
        room[lag:] += gain * (dry[:-lag, ::-1] * cross + dry[:-lag] * (1 - cross))
    return room


def loop_phase(t, note):
    return TAU * round(hz(note) * LENGTH) * t / LENGTH


def instruments(t):
    cycle = TAU * t / LENGTH
    organ_phase = loop_phase(t, 55)
    fm_phase = loop_phase(t, 58)
    upper_phase = loop_phase(t, 74)
    # Whole numbers of cycles keep the quiet finding cues continuous at the seam.
    organ = (.043 + .012 * np.cos(3 * cycle)) * (np.sin(organ_phase) + .18 * np.sin(2 * organ_phase))
    fm_pulse = .40 + .60 * (.5 + .5 * np.cos(12 * cycle)) ** 4
    answer = .057 * fm_pulse * np.sin(fm_phase + .72 * np.sin(2 * fm_phase))
    upper_swirl = .57 + .43 * (.5 + .5 * np.cos(7 * cycle + 1)) ** 2
    upper = .043 * upper_swirl * (np.sin(upper_phase) + .17 * np.sin(2 * upper_phase + cycle))
    meter = pyln.Meter(RATE)
    for name, notes, patch, signal, target in (
        ("pedal", PEDAL, pipe, organ, -24.0),
        ("answer", ANSWER, fm, answer, -24.0),
        ("upper", UPPER, lead_fm, upper, -25.0),
    ):
        music = theme(notes, patch)
        gain = 10 ** ((target - meter.integrated_loudness(music + signal)) / 20)
        parts = []
        for side in range(2):
            dry = np.zeros((len(t), 2))
            dry[:, side] = music * gain
            direct = dry.copy()
            direct[:, side] += signal * gain
            # Keep the direction cue dry. Only the music has cross-ear reflections.
            parts.append(stereo_room(dry, RATE, direct))
        yield name, parts


def write_ogg(path, channels):
    with sf.SoundFile(path, "w", RATE, 2, format="OGG", subtype="VORBIS", compression_level=.42) as target:
        for index in range(0, len(channels), 8192):
            target.write(np.ascontiguousarray(channels[index:index + 8192], dtype=np.float32))


def preview(path, t, voices):
    mix = np.zeros((len(t), 2))
    for parts, levels, pans in zip(voices, (
        ((0.0, .28), (1.08, .68), (1.70, 1.0)),
        ((0.0, 0), (2.55, 0), (3.47, .77), (5.30, 1.0)),
        ((0.0, 0), (6.29, 0), (7.91, .81), (8.97, 1.0)),
    ), (
        ((0.0, .74), (1.70, -.21)),
        ((0.0, -.77), (5.30, .23)),
        ((0.0, .84), (8.97, .06)),
    )):
        level = np.interp(t, *zip(*levels))
        pan = np.interp(t, *zip(*pans))
        for part, sign in zip(parts, (-1, 1)):
            mix += part * (level * np.sqrt((1 + sign * pan) / 2))[:, None]
    mix *= swell(t, .24, .70)[:, None]
    assert np.max(np.abs(mix)) < .85
    sf.write(path, mix, RATE, subtype="PCM_16")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    t = time_for(LENGTH)
    voices = list(instruments(t))
    ASSETS.mkdir(parents=True, exist_ok=True)
    for name, parts in voices:
        for ear, part in zip(("l", "r"), parts):
            write_ogg(ASSETS / f"{name}-{ear}.ogg", part)
    if args.preview:
        preview(args.preview, t, [parts for _, parts in voices])


if __name__ == "__main__":
    main()
