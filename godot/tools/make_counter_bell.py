"""Synthesize the counter bell a customer rings at the delivery hatch (Python standard library).

    python godot/tools/make_counter_bell.py

Writes godot/assets/sounds/counter_bell.wav: a brass service bell struck once, made of
inharmonic partials that ring down at different rates plus a short strike transient. It is
original synthesis, so it needs no attribution beyond ASSET_CREDITS.md noting this script.
"""
import math
import random
import struct
import wave
from pathlib import Path

OUTPUT = Path(__file__).resolve().parents[1] / 'assets/sounds/counter_bell.wav'
RATE = 44100
LENGTH = 1.7
FUNDAMENTAL = 1720.0
# (frequency ratio, level, seconds to fall by 60 dB): a bright hum, the strike tone and bell partials.
PARTIALS = [(0.5, 0.12, 1.6), (1.0, 1.0, 1.5), (1.006, 0.45, 1.4), (2.32, 0.42, 0.75), (2.76, 0.3, 0.6),
            (4.07, 0.16, 0.35), (5.4, 0.1, 0.22)]


def main():
    random.seed(7)
    count = int(RATE * LENGTH)
    samples = []
    for n in range(count):
        t = n / RATE
        value = 0.0
        for ratio, level, decay in PARTIALS:
            value += level * math.exp(-6.9 * t / decay) * math.sin(math.tau * FUNDAMENTAL * ratio * t)
        # The clapper's tick: a few milliseconds of filtered noise.
        if t < 0.006:
            value += (random.random() * 2 - 1) * 0.6 * (1 - t / 0.006)
        # A soft 2 ms attack avoids a click; a short fade ends cleanly.
        value *= min(1.0, t / 0.002) * min(1.0, (LENGTH - t) / 0.05)
        samples.append(value)
    peak = max(abs(s) for s in samples)
    scale = 0.7 * 32767 / peak
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUTPUT), 'wb') as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(b''.join(struct.pack('<h', round(s * scale)) for s in samples))
    print('Wrote', OUTPUT)


if __name__ == '__main__':
    main()
