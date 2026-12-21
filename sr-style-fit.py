#!/usr/bin/env python3
# NOTE for this repository: sr-blocks-check.py only imports the test tones and the
# target values from this file. The fitting part (--fit, and the numbers it writes)
# belongs to sr-style-encode.csd, an earlier experiment that is not in this repository.
# Used to adjust the unpublished numbers in sr-style-encode.csd until its curves
# come close to the graphs in Dolby's 1987 SR paper (figures 12 to 16).
# Usage: sr-style-fit.py          show how far the current numbers are from the graphs
#        sr-style-fit.py --fit    search for better numbers and write them into the .csd
# The target values were read by eye from the graphs, so expect 1 to 2 dB of reading error.
import math, os, re, struct, subprocess, sys, tempfile
from array import array
from concurrent.futures import ProcessPoolExecutor
from functools import partial

CSD = os.path.join(os.path.dirname(os.path.realpath(__file__)), "sr-style-encode.csd")
RATE = 44100          # same as the MP3 files
REF = -20             # dBFS of tape reference level, as in the .csd
SEG, WIN = 1.0, 0.4   # each test lasts SEG seconds; the last WIN seconds are measured

# Every test: (name, loud tone or None, {probe frequency: wanted gain in dB})
# Levels are in dB relative to the reference level.
TESTS = [
    ("fig13 very quiet", None, {25: 7, 50: 14.5, 100: 16, 200: 17, 500: 20, 800: 21.5,
                                2000: 23.5, 5000: 24, 10000: 23, 18000: 17}),
]
# figure 12: one tone near 600 Hz at rising levels
for level, gain in [(-60, 21), (-50, 20), (-40, 16.5), (-30, 12), (-20, 7.5),
                    (-10, 3.5), (0, 1), (10, 0)]:
    TESTS.append((f"fig12 600 Hz at {level}", (600, level), {600: gain}))
# text under figure 12: overload protection for loud tones
for freq, gain in [(5000, -2), (10000, -6), (15000, -10), (25, -10)]:
    TESTS.append((f"loud {freq} Hz", (freq, 10), {freq: gain}))
# figures 14 to 16: quiet probe tones while one loud tone plays
TESTS += [
    ("fig14 200 Hz at -20", (200, -20), {60: 8.5, 100: 6.5, 500: 11.5, 2000: 21}),
    ("fig14 200 Hz at 0",   (200, 0),   {60: 2,   500: 5,    1000: 12,  2000: 18}),
    ("fig15 800 Hz at -40", (800, -40), {200: 15, 400: 15,   2000: 19,  5000: 22}),
    ("fig15 800 Hz at -20", (800, -20), {100: 13.5, 200: 11.5, 400: 8, 2000: 13, 5000: 20, 10000: 21}),
    ("fig15 800 Hz at 0",   (800, 0),   {100: 10, 200: 6,    400: 1.5,  2000: 5,  5000: 16.5, 10000: 18}),
    ("fig16 3 kHz at -20",  (3000, -20), {200: 14.5, 1200: 10.5, 10000: 10}),
    ("fig16 3 kHz at 0",    (3000, 0),  {200: 13.5, 1000: 6, 10000: 3}),
]
PROBE = -70           # level of the quiet probe tones

# name: (lowest, highest, first search step, True = step is a factor)
LIMITS = {
    "giStageDb": (6, 10, 0.5, False), "giThr": (-15, 15, 4, False),
    "giSthrHF": (-50, 20, 6, False),  "giSthrLF": (-50, 20, 6, False),
    "giSwHF": (400, 12000, 1.6, True), "giSwLF": (40, 1600, 1.6, True),
    "giSlopeHF": (0.3, 6, 1.4, True), "giSlopeLF": (0.3, 6, 1.4, True),
    "giCap": (-6, 30, 4, False),
    "giMcF": (0, 1.5, 0.2, False),    "giMcS": (0, 1.5, 0.2, False),
    "giSkHFf": (8000, 20000, 1.2, True), "giSkHFdb": (-35, 0, 4, False),
    "giSkLFf": (20, 80, 1.3, True),   "giSkLFdb": (-25, 0, 4, False),
    "giAsHFf": (4000, 16000, 1.3, True), "giAsHFdb": (-15, 0, 2, False),
    "giAsLFf": (25, 150, 1.3, True),  "giAsLFdb": (-15, 0, 2, False),
}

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
            data.append(v); data.append(v)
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

def orchestra(values):
    text = open(CSD).read()
    orc = text.split("<CsInstruments>\n")[1].split("</CsInstruments>")[0]
    for name, v in values.items():
        orc = re.sub(rf"^({name} = )\S+", rf"\g<1>{v:.4g}", orc, flags=re.M)
    return orc.replace("aoutR Encode aR", "aoutR = aoutL")

def measure(values, testfile, work):
    """Run the encoder with these numbers; return (test, freq, wanted, got)."""
    d = tempfile.mkdtemp(dir=work)
    open(f"{d}/o.orc", "w").write(orchestra(values))
    open(f"{d}/s.sco", "w").write(f'i1 0 {len(TESTS) * SEG} "{testfile}"\ne\n')
    subprocess.run(["csound", "-d", "-m0", "-h", "-f", "-r", str(RATE), "-k", str(RATE),
                    "-o", f"{d}/out.raw", f"{d}/o.orc", f"{d}/s.sco"],
                   check=True, capture_output=True)
    out = array("f", open(f"{d}/out.raw", "rb").read())[0::2]   # left channel
    os.remove(f"{d}/out.raw")
    rows = []
    for i, (name, loud, probes) in enumerate(TESTS):
        end = int((i + 1) * SEG * RATE)
        block = out[end - int(WIN * RATE):end]
        for f, wanted in probes.items():
            inp = amp(loud[1]) if loud and f == loud[0] else amp(PROBE)
            got = 20 * math.log10(max(level_at(block, f), 1e-12) / inp)
            rows.append((name, f, wanted, got))
    return rows

def error(rows):
    return math.sqrt(sum((g - w) ** 2 for _, _, w, g in rows) / len(rows))

def score_of(values, testfile, work):
    """What the search tries to make small. Loud tones count 4 times: errors there
    are the easiest to hear."""
    rows = measure(values, testfile, work)
    weighted = rows + 3 * [r for r in rows if r[0].startswith("loud")]
    return error(weighted)

def current_values():
    text = open(CSD).read()
    return {n: float(re.search(rf"^{n} = (\S+)", text, re.M).group(1)) for n in LIMITS}

def moved(values, name, step, direction):
    low, high, _, is_factor = LIMITS[name]
    v = values[name] * step ** direction if is_factor else values[name] + step * direction
    return dict(values, **{name: min(max(v, low), high)})

def fit(values, testfile, work):
    """Change one number at a time; keep the change if the error gets smaller."""
    steps = {n: LIMITS[n][2] for n in LIMITS}
    best = score_of(values, testfile, work)
    with ProcessPoolExecutor(os.cpu_count()) as pool:
        for round_nr in range(60):
            names = list(LIMITS)
            for i in range(0, len(names), 4):          # 4 numbers up and down = 8 runs
                tries = [moved(values, n, steps[n], d) for n in names[i:i + 4] for d in (1, -1)]
                score = partial(score_of, testfile=testfile, work=work)
                e, trial = min(zip(pool.map(score, tries), tries), key=lambda x: x[0])
                if e < best - 0.005:
                    best, values = e, trial
            print(f"round {round_nr + 1}: score {best:.2f}", flush=True)
            steps = {n: (1 + (s - 1) * 0.9 if LIMITS[n][3] else s * 0.9)
                     for n, s in steps.items()}
            if steps["giThr"] < 0.2:
                break
    return values

if __name__ == "__main__":
  with tempfile.TemporaryDirectory() as work:
    testfile = f"{work}/tests.wav"
    write_test_file(testfile)
    values = current_values()
    if "--fit" in sys.argv:
        values = fit(values, testfile, work)
        text = open(CSD).read()
        for name, v in values.items():
            text = re.sub(rf"^({name} = )\S+", rf"\g<1>{v:.4g}", text, flags=re.M)
        open(CSD, "w").write(text)
    rows = measure(values, testfile, work)
    for name, f, w, g in rows:
        print(f"{name:24s} {f:6d} Hz  Dolby {w:6.1f}  mine {g:6.1f}  diff {g - w:+5.1f}")
    diffs = sorted(abs(g - w) for _, _, w, g in rows)
    print(f"points {len(diffs)}, average error {error(rows):.2f} dB, half are within "
          f"{diffs[len(diffs) // 2]:.1f} dB, worst {diffs[-1]:.1f} dB")
