#!/usr/bin/env python3
"""Generate the original RM match-cue score (mono PCM, no inputs/downloads)."""

from __future__ import annotations

import argparse
import io
import math
import struct
import wave
from dataclasses import dataclass
from pathlib import Path

RATE = 32000


@dataclass(frozen=True)
class Voice:
    onset: float
    duration: float
    frequency: float
    bend_semitones: float
    amplitude: float
    warmth: float = 0.18


# Offset, duration, note, final glide in semitones, relative level. Downward
# steps mean leaving the zone, never a loss; the match close is team-neutral.
SCORE = {
    "match_start": (
        0.50, 0.55,
        (Voice(0, .19, 293.66, 0, .82), Voice(.105, .22, 440., .05, .67),
         Voice(.222, .25, 587.33, -.06, .78)),
    ),
    "zone_enter": (
        0.23, 0.39,
        (Voice(0, .13, 493.88, .06, .65), Voice(.063, .15, 659.25, .10, .73)),
    ),
    "zone_exit": (
        0.22, 0.32,
        (Voice(0, .14, 466.16, -.12, .69), Voice(.065, .135, 349.23, -.12, .64)),
    ),
    "match_result": (
        0.63, 0.54,
        (Voice(0, .26, 392., -.06, .75), Voice(.126, .32, 523.25, 0, .73),
         Voice(.225, .36, 659.25, 0, .65), Voice(.226, .34, 261.63, 0, .34)),
    ),
    "preview": (
        0.39, 0.48,
        (Voice(0, .21, 440., 0, .78), Voice(.106, .25, 587.33, .04, .67)),
    ),
}


def smooth(value: float) -> float:
    t = max(0.0, min(1.0, value))
    return t * t * (3.0 - 2.0 * t)


def sample(voice: Voice, t: float) -> float:
    age = t - voice.onset
    if not 0 <= age < voice.duration:
        return 0.0
    share = age / voice.duration
    attack = smooth(age / .023)
    release = smooth((voice.duration - age) / min(.11, voice.duration * .62))
    # Continuous phase and rounded partials: differentiated pitches without
    # a hard transient, broadband noise or a piercing high beep.
    delta = voice.frequency * (2 ** (voice.bend_semitones / 12.0) - 1.0)
    phase = math.tau * (voice.frequency * age + 0.5 * delta * age * share)
    body = math.sin(phase)
    air = voice.warmth * math.exp(-5.7 * share) * (
        .64 * math.sin(2 * phase + .12) + .27 * math.sin(3 * phase) + .09 * math.sin(4 * phase)
    )
    return (body + air) * attack * release * math.exp(-1.7 * share) * voice.amplitude


def render(duration: float, peak: float, voices: tuple[Voice, ...]) -> bytes:
    values = [sum(sample(voice, i / RATE) for voice in voices) for i in range(round(duration * RATE))]
    factor = 32767 * peak / max(abs(value) for value in values)
    pcm = struct.pack(f"<{len(values)}h", *(round(value * factor) for value in values))
    data = io.BytesIO()
    with wave.open(data, "wb") as target:
        target.setparams((1, 2, RATE, len(values), "NONE", "not compressed"))
        target.writeframes(pcm)
    return data.getvalue()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parents[1] / "godot/audio")
    parser.add_argument("--check", action="store_true", help="Check shipped files against this original score.")
    args = parser.parse_args()
    if not args.check:
        args.out.mkdir(parents=True, exist_ok=True)
    mismatches = []
    for name, spec in SCORE.items():
        path = args.out / f"{name}.wav"
        rendered = render(*spec)
        if args.check:
            if not path.is_file() or path.read_bytes() != rendered:
                mismatches.append(name)
        else:
            path.write_bytes(rendered)
    if mismatches:
        raise SystemExit("Stale cue assets: " + ", ".join(mismatches))


if __name__ == "__main__":
    main()
