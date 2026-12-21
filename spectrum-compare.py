#!/usr/bin/env python3
# Used to compare the average spectrum of processed audio files with the original,
# in third-octave bands. All files are first set to the same overall loudness.
# Usage: spectrum-compare.py original.mp3 other.wav [more]
import cmath, math, os, subprocess, sys
from array import array

SIZE, RATE = 8192, 44100
CENTRES = [1000 * 2 ** (n / 3) for n in range(-15, 13)]     # about 31 Hz to 16 kHz

def fft(x):
    """Fast Fourier transform; len(x) must be a power of two."""
    n = len(x)
    if n == 1:
        return x
    even, odd = fft(x[0::2]), fft(x[1::2])
    t = [cmath.exp(-2j * math.pi * k / n) * odd[k] for k in range(n // 2)]
    return [e + o for e, o in zip(even, t)] + [e - o for e, o in zip(even, t)]

def bands(path):
    """Average power in each band, for left and right added together."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ar", str(RATE), "-ac", "2",
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    data = array("f", raw)
    window = [0.5 - 0.5 * math.cos(2 * math.pi * i / SIZE) for i in range(SIZE)]
    power = [0.0] * (SIZE // 2)
    for ch in (0, 1):
        samples = data[ch::2]
        for start in range(0, len(samples) - SIZE, 4 * SIZE):   # every 4th block
            spec = fft([samples[start + i] * window[i] for i in range(SIZE)])
            for k in range(SIZE // 2):
                power[k] += abs(spec[k]) ** 2
    out = []
    for c in CENTRES:
        low, high = c / 2 ** (1 / 6), c * 2 ** (1 / 6)
        out.append(sum(p for k, p in enumerate(power) if low <= k * RATE / SIZE < high))
    return out, sum(power)

original, total = bands(sys.argv[1])
results = []
for path in sys.argv[2:]:
    b, t = bands(path)
    results.append([10 * math.log10((x / t) / (o / total)) for x, o in zip(b, original)])

print("band Hz  original(dB of total)  " + "  ".join(os.path.basename(p) for p in sys.argv[2:]))
for i, c in enumerate(CENTRES):
    print(f"{c:7.0f}  {10 * math.log10(original[i] / total):8.1f}   " +
          "  ".join(f"{r[i]:+6.1f}" for r in results))
