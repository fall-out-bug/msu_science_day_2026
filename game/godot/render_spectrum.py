"""Render IC 5332 as the game's arrangement or as a literal octave shift."""

import argparse
import json
import math
import sys
import wave
from array import array
from pathlib import Path

ASSETS = Path(__file__).parent / "assets" / "audio"
RATE = 32_000
FIRST_NOTE = 0.36
NOTE_SPACING = 0.70
NOTE_LENGTH = 0.60
CHORD_LENGTH = 3.60
ARRANGEMENT_LENGTH = 15.30


def voice(track, start, duration, frequency, level, release, phase=0.0):
    offset = round(start * RATE)
    for index in range(round(duration * RATE)):
        time = index / RATE
        envelope = min(time / 0.040, (duration - time) / release, 1.0)
        envelope = math.sin(math.pi / 2 * envelope) ** 2
        angle = math.tau * frequency * time + phase
        overtones = 0.17 * math.sin(2 * angle) + 0.04 * math.sin(3 * angle)
        sample = 0.79 * math.sin(angle) + overtones * math.exp(-3.2 * time)
        track[offset + index] += level * envelope * sample * math.exp(-0.2 * time)


def literal_version(notes):
    chord_start = FIRST_NOTE + len(notes) * NOTE_SPACING + 0.44
    track = [0.0] * round((chord_start + CHORD_LENGTH + 0.24) * RATE)
    for index, (frequency, level) in enumerate(notes):
        voice(track, FIRST_NOTE + index * NOTE_SPACING, NOTE_LENGTH, frequency, level, 0.18)
        voice(track, chord_start, CHORD_LENGTH, frequency, level * 0.36, 0.60, index * 2.4)
    return track


def soft_note(track, start, duration, frequency, level, pan, attack, release):
    offset = round(start * RATE)
    left_gain = level * math.sqrt((1 - pan) / 2)
    right_gain = level * math.sqrt((1 + pan) / 2)
    for index in range(round(duration * RATE)):
        time = index / RATE
        envelope = min(time / attack, (duration - time) / release, 1)
        contour = (0.91 + 0.09 * math.cos(math.tau * 0.46 * time)) * math.exp(-0.15 * time)
        amplitude = math.sin(math.pi / 2 * envelope) ** 2 * contour
        angle = math.tau * frequency * time
        harmonics = 0.19 * math.sin(2 * angle) + 0.09 * math.sin(3 * angle)
        sound = amplitude * (0.76 * math.sin(angle) + harmonics * math.exp(-1.3 * time))
        track[2 * (offset + index)] += sound * left_gain
        track[2 * (offset + index) + 1] += sound * right_gain


def nocturne(notes, hydrogen_alpha):
    track = [0.0] * (2 * round(ARRANGEMENT_LENGTH * RATE))
    # Keep Hα as the tonic, preserving wavelength order while voicing A♭6/9.
    pitches = (14, 7, 0, -3, -5, -8)
    entrances = (0.66, 1.94, 3.55, 4.93, 6.09, 7.30)
    lengths = (1.80, 1.67, 1.92, 1.56, 1.64, 1.70)
    pans = (-0.21, 0.16, -0.07, 0.23, -0.28, 0.10)
    chord_entrances = (10.02, 9.79, 9.24, 9.70, 9.51, 9.39)
    for index, (_, level) in enumerate(notes):
        pitch = hydrogen_alpha * 2 ** (pitches[index] / 12)
        pan = pans[index]
        soft_note(track, entrances[index], lengths[index], pitch, level, pan, 0.19, 0.63)
        start = chord_entrances[index]
        soft_note(track, start, 14.23 - start, pitch, level * 0.36, pan, 0.72, 1.30)

    pedal = hydrogen_alpha / 4
    soft_note(track, 2.44, 3.34, pedal, 0.17, -0.09, 0.88, 1.21)
    soft_note(track, 8.67, 5.54, pedal, 0.40, 0.04, 0.83, 1.67)

    # Short, quieter reflections carry the ending into a wide stereo tail.
    dry = track.copy()
    for delay, gain, cross in (
        (0.047, 0.13, True), (0.084, 0.09, False), (0.133, 0.074, True),
        (0.216, 0.049, True), (0.329, 0.028, False), (0.478, 0.02, True),
        (0.677, 0.012, False), (0.891, 0.005, True),
    ):
        offset = 2 * round(delay * RATE)
        for index in range(len(track) - offset):
            source = index ^ 1 if cross else index
            track[offset + index] += dry[source] * gain
    return track


def write_wave(path, track, channels):
    scale = 32767 * 0.27 / max(abs(sample) for sample in track)
    pcm = array("h", (round(scale * sample) for sample in track))
    if sys.byteorder == "big":
        pcm.byteswap()
    with wave.open(str(path), "wb") as file:
        file.setparams((channels, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(pcm.tobytes())


def light_shift(wavelength_angstrom):
    return 299_792_458 / (wavelength_angstrom * 1e-10) / 2**40


def render():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--exact", type=Path, metavar="WAV", help="write the literal octave-shift version")
    args = parser.parse_args()
    spectrum = json.loads((ASSETS / "ic5332-id38-spectrum.json").read_text(encoding="utf-8"))
    lines = sorted(spectrum["lines"], key=lambda line: line["wavelength_air_angstrom"])
    maximum_flux = max(line["flux"] for line in lines)
    notes = [
        (light_shift(line["wavelength_air_angstrom"]), (line["flux"] / maximum_flux) ** 0.35)
        for line in lines
    ]
    if args.exact is not None:
        write_wave(args.exact, literal_version(notes), 1)
        return
    hydrogen_alpha = next(note[0] for line, note in zip(lines, notes) if line["field"] == "FHa6562")
    write_wave(ASSETS / "ic5332-id38-nocturne.wav", nocturne(notes, hydrogen_alpha), 2)


if __name__ == "__main__":
    render()
