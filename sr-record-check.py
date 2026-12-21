#!/usr/bin/env python3
# Used to compare sr-record.csd with the graphs in Dolby's 1987 SR paper (Figs. 12-16, pp. 114-116).
# It plays test tones through the file and measures how much each one is boosted.
# The target values were read by eye from the graphs, so expect 1 to 2 dB of reading error.
# Nothing is changed. Usage: python3 sr-record-check.py
import math, os, struct, subprocess, tempfile
from array import array

here = os.path.dirname(os.path.realpath(__file__))
RATE = 44100
REF = -20               # dBFS of the tape reference level, as in the .csd
SEG, WIN = 1.0, 0.4     # each test lasts SEG seconds; the last WIN seconds are measured
PROBE = -70             # level of the quiet probe tones

# Every test: (name, loud tone or None, {probe frequency: wanted gain in dB})
# Levels are in dB relative to the reference level.
TESTS = [
    # Fig. 13, p. 115
    ("fig13 very quiet", None, {25: 7, 50: 14.5, 100: 16, 200: 17, 500: 20, 800: 21.5,
                                2000: 23.5, 5000: 24, 10000: 23, 18000: 17}),
]
# Fig. 12, p. 114: one tone near 600 Hz at rising levels
for level, gain in [(-60, 21), (-50, 20), (-40, 16.5), (-30, 12), (-20, 7.5),
                    (-10, 3.5), (0, 1), (10, 0)]:
    TESTS.append((f"fig12 600 Hz at {level}", (600, level), {600: gain}))
# section 4.1, p. 115: overload protection for loud tones
for freq, gain in [(5000, -2), (10000, -6), (15000, -10), (25, -10)]:
    TESTS.append((f"loud {freq} Hz", (freq, 10), {freq: gain}))
# Fig. 14, p. 115, and Figs. 15 and 16, p. 116: quiet probe tones while one loud tone plays
TESTS += [
    ("fig14 200 Hz at -20", (200, -20), {60: 8.5, 100: 6.5, 500: 11.5, 2000: 21}),
    ("fig14 200 Hz at 0",   (200, 0),   {60: 2,   500: 5,    1000: 12,  2000: 18}),
    ("fig15 800 Hz at -40", (800, -40), {200: 15, 400: 15,   2000: 19,  5000: 22}),
    ("fig15 800 Hz at -20", (800, -20), {100: 13.5, 200: 11.5, 400: 8, 2000: 13, 5000: 20, 10000: 21}),
    ("fig15 800 Hz at 0",   (800, 0),   {100: 10, 200: 6,    400: 1.5,  2000: 5,  5000: 16.5, 10000: 18}),
    ("fig16 3 kHz at -20",  (3000, -20), {200: 14.5, 1200: 10.5, 10000: 10}),
    ("fig16 3 kHz at 0",    (3000, 0),  {200: 13.5, 1000: 6, 10000: 3}),
]

def amp(db_ref):
    return 10 ** ((db_ref + REF) / 20)

def write_test_file(path):
    """One stereo float file holding all tests one after the other."""
    data = array("f")
    for _, loud, probes in TESTS:
        tones = []
        if loud:
            tones.append((loud[0], amp(loud[1])))
        # single tone tests measure the loud tone itself, so no extra probe
        tones += [(f, amp(PROBE)) for f in probes if not (loud and f == loud[0])]
        for n in range(int(SEG * RATE)):
            v = sum(a * math.sin(2 * math.pi * f * n / RATE) for f, a in tones)
            data.append(v)
            data.append(v)
    raw = data.tobytes()
    with open(path, "wb") as out:
        out.write(b"RIFF" + struct.pack("<I", 36 + len(raw)) + b"WAVEfmt ")
        out.write(struct.pack("<IHHIIHH", 16, 3, 2, RATE, RATE * 8, 8, 32))
        out.write(b"data" + struct.pack("<I", len(raw)) + raw)

WINDOW = [0.5 - 0.5 * math.cos(2 * math.pi * i / int(WIN * RATE)) for i in range(int(WIN * RATE))]

def level_at(samples, freq):
    """Amplitude of one frequency in a block of samples (Goertzel method)."""
    c = 2 * math.cos(2 * math.pi * freq / RATE)
    s1 = s2 = 0.0
    for v, w in zip(samples, WINDOW):
        s1, s2 = v * w + c * s1 - s2, s1
    return 4 * math.sqrt(max(s1 * s1 + s2 * s2 - c * s1 * s2, 0)) / len(samples)

with tempfile.TemporaryDirectory() as work:
    write_test_file(f"{work}/tests.wav")
    text = open(f"{here}/sr-record.csd").read()
    with open(f"{work}/o.orc", "w") as f:
        f.write(text.split("<CsInstruments>\n")[1].split("</CsInstruments>")[0])
    with open(f"{work}/s.sco", "w") as f:
        f.write(f'i1 0 {len(TESTS) * SEG} "{work}/tests.wav"\ne\n')
    subprocess.run(["csound", "-d", "-m0", "-h", "-f", "-r", str(RATE), "-k", str(RATE),
                    "-o", f"{work}/out.raw", f"{work}/o.orc", f"{work}/s.sco"],
                   check=True, capture_output=True)
    out = array("f", open(f"{work}/out.raw", "rb").read())[0::2]   # left channel

diffs = []
for i, (name, loud, probes) in enumerate(TESTS):
    end = int((i + 1) * SEG * RATE)
    block = out[end - int(WIN * RATE):end]
    for f, wanted in probes.items():
        inp = amp(loud[1]) if loud and f == loud[0] else amp(PROBE)
        got = 20 * math.log10(max(level_at(block, f), 1e-12) / inp)
        diffs.append(abs(got - wanted))
        print(f"{name:24s} {f:6d} Hz  Dolby {wanted:6.1f}  mine {got:6.1f}  diff {got - wanted:+5.1f}")
average = math.sqrt(sum(d * d for d in diffs) / len(diffs))
diffs.sort()
print(f"points {len(diffs)}, average error {average:.2f} dB, half are within "
      f"{diffs[len(diffs) // 2]:.1f} dB, worst {diffs[-1]:.1f} dB")
