#!/usr/bin/env python3
# Used to test ONE compressor stage, built from the numbers in US 4,490,691 and the SR paper, and then
# three of them in series; then with the band split and moving filters. sr-record.csd is only read.
# An experiment, see NOTES.md. Modes: (none), bands, slide, render song.wav
# One stage: 8 dB boost, 2:1 from its threshold T, finished at T + 16 dB. The level is measured on its
# input with the paper's 15 ms and 160 ms smoothing (p. 110); a peak detector acts 10 dB higher (p. 106).
# Levels are in dB relative to the reference level (-20 dBFS). Usage: python3 sr-stage-test.py
import math, os, random, struct, subprocess, sys, tempfile
from array import array

REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
RATE, REF = 44100, -20
amp = lambda level: 10 ** ((level + REF) / 20)
db = lambda x: 20 * math.log10(max(x, 1e-12))

ORC = """sr = 44100
ksmps = 1
nchnls = 2
0dbfs = 1
opcode Gain, k, ai                           ; input, threshold at this stage's input (dBFS)
  ain, ithr xin
  aavg tone abs(ain), 1 / (2 * $M_PI * 0.015)
  kavg = k(aavg)
  kenv init 0                                ; rises with the 15 ms smoothing only, falls over 160 ms
  kenv = (kavg > kenv ? kavg : kenv + (kavg - kenv) * (1 - exp(-1 / (0.160 * sr))))
  kpeak init 0
  kpeak = max(abs(k(ain)), kpeak * exp(-1 / (0.015 * sr)))
  klevel = max(kenv * $M_PI / 2, kpeak / ampdb(10))          ; as the peak value of a sine
  kover = dbamp(klevel + 0.0000001) - ithr
  kgain = 8 - min(max(kover, 0), 16) / 2
  xout kgain                                 ; dB, 0 to 8
endop
opcode Stage, a, ai
  ain, ithr xin
  kgain Gain ain, ithr
  iclip = ampdb(ithr + 10)                   ; overshoot suppressor (p. 106): cut off the added peaks
  aadd = ain * a(ampdb(kgain) - 1)
  xout ain + limit(aadd, -iclip, iclip)
endop
instr 1
  ain, aright diskin2 p4, 1
  %s
  outs aout, aout
endin
"""
ONE = "aout Stage ain, %d" % (REF - 30)
# overall thresholds -30, -48, -62; a later stage gets sound already boosted 8 dB per earlier stage
CHAIN = "a1 Stage ain, %d\n  a2 Stage a1, %d\n  aout Stage a2, %d" % (REF - 30, REF - 48 + 8, REF - 62 + 16)

def run(body, samples):
    with tempfile.TemporaryDirectory() as w:
        raw = array("f", (v for s in samples for v in (s, s))).tobytes()
        with open(f"{w}/i.wav", "wb") as f:
            f.write(b"RIFF" + struct.pack("<I", 36 + len(raw)) + b"WAVEfmt ")
            f.write(struct.pack("<IHHIIHH", 16, 3, 2, RATE, RATE * 8, 8, 32))
            f.write(b"data" + struct.pack("<I", len(raw)) + raw)
        open(f"{w}/o.orc", "w").write(ORC % body)
        open(f"{w}/s.sco", "w").write(f'i1 0 {len(samples) / RATE} "{w}/i.wav"\ne\n')
        subprocess.run(["csound", "-d", "-m0", "-h", "-f", "-r", str(RATE), "-o", f"{w}/o.raw",
                        f"{w}/o.orc", f"{w}/s.sco"], check=True, capture_output=True)
        return array("f", open(f"{w}/o.raw", "rb").read())[0::2]

new_run = run
def repo_run(body, samples):
    """The same test signal through the code in the repo (sr-record.sh), for comparison."""
    with tempfile.TemporaryDirectory() as w:
        raw = array("f", (v * 10 ** (8 / 20) for s in samples for v in (s, s))).tobytes()
        with open(f"{w}/i.wav", "wb") as f:
            f.write(b"RIFF" + struct.pack("<I", 36 + len(raw)) + b"WAVEfmt ")
            f.write(struct.pack("<IHHIIHH", 16, 3, 2, RATE, RATE * 8, 8, 32))
            f.write(b"data" + struct.pack("<I", len(raw)) + raw)
        subprocess.run([os.path.join(REPO, "sr-record.sh"), f"{w}/i.wav"], check=True, capture_output=True)
        out = array("f", subprocess.run(["ffmpeg", "-v", "error", "-i", f"{w}/i-rec.wav", "-f", "f32le", "-"],
                                        check=True, capture_output=True).stdout)[0::2]
        return array("f", (v * 10 ** (-8 / 20) for v in out))

if os.environ.get("REPO"):                   # REPO=1 python3 sr-stage-test.py slide
    run = repo_run

def sine(freq, level, seconds):
    return [amp(level) * math.sin(2 * math.pi * freq * n / RATE) for n in range(int(seconds * RATE))]

def tone_and_rest(part, freq):
    """Level of the tone, and how far below it everything else is."""
    c = [math.cos(2 * math.pi * freq * n / RATE) for n in range(len(part))]
    s = [math.sin(2 * math.pi * freq * n / RATE) for n in range(len(part))]
    a = 2 * sum(v * x for v, x in zip(part, c)) / len(part)
    b = 2 * sum(v * x for v, x in zip(part, s)) / len(part)
    rest = math.sqrt(sum((v - a * x - b * y) ** 2 for v, x, y in zip(part, c, s)) / len(part))
    tone = math.hypot(a, b)
    return tone, db(rest) - db(tone / math.sqrt(2))

levels = (-70, -60, -50, -40, -30, -20, -10, -5, 0, 10)

# "bands": split at 800 Hz with one pole filters (paper Fig. 1): each stage now adds only its own part,
# low (LP) or high (HP). Two stages low, three high. Thresholds counted from the overall input.
ORC = ORC.replace("instr 1", """opcode Band, a, aii                         ; input, threshold, 1 = high band
  ain, ithr, ihigh xin
  apart zdf_1pole ain, 800, ihigh            ; 0 = low-pass, 1 = high-pass
  aboosted Stage apart, ithr
  xout aboosted - apart                      ; only what the stage adds
endop
instr 1""")
BANDS = """ah Band ain, %d, 1
  al Band ain, %d, 0
  a1 = ain + ah + al
  ah Band a1, %d, 1
  al Band a1, %d, 0
  a2 = a1 + ah + al
  ah Band a2, %d, 1
  aout = a2 + ah""" % (REF - 30, REF - 30, REF - 48 + 8, REF - 48 + 8, REF - 62 + 16)

# The paper's two treble and deep bass cuts, copied from the repo code: spectral skewing before the stages
# (p. 106) and antisaturation on the main path after the second stages (section 2.7).
csd = open(os.path.join(REPO, "sr-record.csd")).read()
skew = csd[csd.index("  iw = 2 * $M_PI * 12000"):csd.index("  kMC1, kMC2")].replace("askewed", "as")
antisat = csd[csd.index("  acombined = aSum1 + aHigh2\n"):csd.index("  xout acombined + aLow2 + aHigh3")]
antisat = antisat.replace("acombined", "amain").replace("aSum1", "a1").replace("aHigh2", "ah2")
lines = BANDS.replace("Band ain,", "Band as,").replace("a1 = ain +", "a1 = as +").split("\n")
lines = [l.replace("  ah Band a1", "  ah2 Band a1").replace("  al Band a1", "  al2 Band a1") for l in lines]
i = next(n for n, l in enumerate(lines) if l.startswith("  a2 ="))
BANDS = "\n".join([skew, *lines[:i], antisat, "  a2 = a1 + ah2 + al2", "  ah3 Band a2," + lines[i + 1].split(",", 1)[1],
                   "  aout = amain + al2 + ah3"])

# "slide": each stage also has a moving filter, combined with the fixed part as in Eq. 1 (p. 102):
# F1 + F2 - F1 F2. k = the share of the 8 dB boost the curve allows. Fixed and moving part each take
# 1 - sqrt(1 - k), so that together they give exactly k at the loud tone. The moving filter's corner is
# pushed until it lets through as little as the fixed part does, but not below 0.15 (about 1 dB, p. 115).
SLIDE = """opcode Slide, a, aii                        ; input, threshold, 1 = high band
  ain, ithr, ihigh xin
  iboost = ampdb(8) - 1
  ax zdf_1pole ain, 800, ihigh
  kgain Gain ax, ithr                        ; the gain the curve allows, taken without further delay
  aenv tone abs(ax), 1 / (2 * $M_PI * 0.015)
  kk = (ampdb(kgain) - 1) / iboost
  k1 = 1 - sqrt(1 - kk)
  koct init 0                                ; how far the corner has moved, in octaves
  kfc = (ihigh == 1 ? min(400 * 2 ^ koct, 0.45 * sr) : max(1600 / 2 ^ koct, 20))
  alow zdf_1pole ax, kfc
  if ihigh == 1 then
    aw = ax - alow * (1 - 400 / kfc)         ; 1 at rest, lets less through as the corner rises
  else
    aw = ax - (ax - alow) * (1 - kfc / 1600) ; the same, downwards
  endif
  alet tone abs(aw), 1 / (2 * $M_PI * 0.015)
  kerr = dbamp(k(alet) + 0.000000001) - dbamp(max(k1, 0.15) * k(aenv) + 0.000000001)
  koct = min(max(koct + kerr / 6 / (0.080 * sr), 0), 6)
  ; overshoot suppressor (p. 106): more than 10 dB too high, on single peaks, moves the corner at once
  kin init 0
  kout init 0
  kin = max(abs(k(ax)), kin * exp(-1 / (0.015 * sr)))
  kout = max(abs(k(aw)), kout * exp(-1 / (0.015 * sr)))
  kover = dbamp(kout + 0.000000001) - dbamp(max(k1, 0.15) * kin + 0.000000001) - 10
  koct = min(koct + max(kover, 0) / 6, 6)
  ; never cut what the moving filter lets through on purpose at high levels (about 1 dB, p. 115)
  kclip = max(ampdb(ithr + 10), 1.2 * k(aenv))
  ; if moving the corner is not enough (noise: loud at all pitches), turn the moving part down to the target
  k2 = min(max(k1, 0.15) * k(aenv) / (k(alet) + 0.000000001), 1)
  a2 tone a(k2), 2                           ; 80 ms, so that it does not follow each wave
  aadd = (ax * k1 + aw * a2 * (1 - k1)) * iboost
  aadd limit aadd, -kclip, kclip
  xout aadd
endop
"""
if sys.argv[1:2] == ["render"]:              # python3 sr-stage-test.py render song.wav -> song-new.wav
    song = sys.argv[2]
    out = os.path.splitext(song)[0] + "-new.wav"
    if os.path.exists(out):
        raise SystemExit(f"already exists: {out}")
    chain = "opcode Record, a, a\n  ain xin\n  %s\n  xout aout\nendop\n" % BANDS.replace(" Band ", " Slide ")
    orc = ORC[:ORC.index("instr 1")].replace("instr 1", "") + SLIDE + chain + """instr 1
  aL, aR diskin2 p4, 1
  aoutL Record aL
  aoutR Record aR
  outs aoutL * ampdb(8), aoutR * ampdb(8)    ; put back the 8 dB taken off before processing
endin
"""
    probe = lambda what, f: subprocess.run(["ffprobe", "-v", "error", "-show_entries", what, "-of", "csv=p=0", f],
                                           check=True, capture_output=True, text=True).stdout.strip()
    with tempfile.TemporaryDirectory() as w:
        rate = probe("stream=sample_rate", song)
        subprocess.run(["ffmpeg", "-v", "error", "-i", song, "-af", "volume=-8dB", "-ac", "2", "-c:a",
                        "pcm_f32le", f"{w}/i.wav"], check=True)
        open(f"{w}/o.orc", "w").write(orc.replace("sr = 44100", f"sr = {rate}"))
        open(f"{w}/s.sco", "w").write(f'i1 0 {probe("format=duration", song)} "{w}/i.wav"\ne\n')
        subprocess.run(["csound", "-d", "-m0", "-W", "-f", "-o", out, f"{w}/o.orc", f"{w}/s.sco"],
                       check=True, capture_output=True)
    print("written:", out)
    raise SystemExit
if sys.argv[1:] == ["slide"]:
    ORC = ORC.replace("instr 1", SLIDE + "instr 1")
    if os.environ.get("SHOW"): open("/dev/stderr", "w").write(ORC % BANDS.replace(" Band ", " Slide "))
    BANDS = BANDS.replace(" Band ", " Slide ")
    sys.argv[1:] = ["bands"]
    print("with moving filters")
if sys.argv[1:] == ["bands"]:
    probes = (50, 100, 200, 400, 800, 1500, 3000, 5000, 10000, 15000)
    loud = [None] + [(f, l) for f in (100, 800, 3000) for l in (-40, -20, 0)]
    signal = []
    for tone in loud:
        for p in probes:                     # one quiet test tone (-70) at a time (p. 116)
            a = sine(p, -70, 1)
            if tone:
                a = [x + y for x, y in zip(a, sine(tone[0], tone[1], 1))]
            signal += a
    out = run(BANDS, signal)
    print("boost in dB of one quiet test tone at (Hz)")
    print(f"{'loud tone':16s}" + "".join(f"{p:>7d}" for p in probes))
    for i, tone in enumerate(loud):
        row = []
        for j, p in enumerate(probes):
            end = (i * len(probes) + j + 1) * RATE
            row.append(db(tone_and_rest(out[end - RATE // 10:end], p)[0]) - db(amp(-70)))
        print(f"{(f'{tone[0]} Hz at {tone[1]}' if tone else 'none'):16s}" + "".join(f"{v:7.1f}" for v in row))
    print("\ndB added to a single tone" + "".join(f"{l:6d}" for l in levels))
    for freq in (100, 1000, 10000):
        out = run(BANDS, [v for l in levels for v in sine(freq, l, 2)])
        row = [db(tone_and_rest(out[(i + 1) * 2 * RATE - RATE // 10:(i + 1) * 2 * RATE], freq)[0]) - db(amp(l))
               for i, l in enumerate(levels)]
        print(f"  {freq:6d} Hz             " + "".join(f"{v:6.1f}" for v in row))
    print("\nsteady tone: everything else below it, dB; jump from -60: peak above settled, and for how long")
    for freq in (50, 100, 1000, 5000, 10000):
        for level in (-20, 0):
            out = run(BANDS, sine(freq, -60, 0.5) + sine(freq, level, 2))
            _, rest = tone_and_rest(out[-RATE // 10:], freq)
            settled = max(map(abs, out[-RATE // 5:]))
            after = out[RATE // 2:RATE]
            over = [n for n, v in enumerate(after) if abs(v) > settled * 10 ** (1 / 20)]
            print(f"  {freq:6d} Hz to {level:3d}   rest {rest:6.1f}   jump {db(max(map(abs, after)) / settled):+5.1f} dB "
                  f"for {1000 * (over[-1] if over else 0) / RATE:4.0f} ms")
    size = lambda x, i: math.sqrt(sum(v * v for v in x[(i * 2 + 1) * RATE:(i + 1) * 2 * RATE]) / RATE)
    print("\ndB added to noise        " + "".join(f"{l:6d}" for l in levels))
    for name in ("white", "pink"):
        random.seed(1)
        noise, b = [], [0.0] * 3
        for l in levels:
            x = []
            for _ in range(2 * RATE):
                w = random.gauss(0, 1)
                if name == "pink":           # P. Kellet's filter
                    b[0] = 0.99765 * b[0] + w * 0.0990460
                    b[1] = 0.96300 * b[1] + w * 0.2965164
                    b[2] = 0.57000 * b[2] + w * 1.0526913
                    w = b[0] + b[1] + b[2] + w * 0.1848
                x.append(w)
            scale = amp(l) / math.sqrt(sum(v * v for v in x) / len(x))
            noise += [v * scale for v in x]
        out = run(BANDS, noise)
        print(f"  {name:23s}" + "".join(f"{db(size(out, i) / size(noise, i)):6.1f}" for i in range(len(levels))))
    raise SystemExit
signal = [v for l in levels for v in sine(1000, l, 2)]
random.seed(1)
print("dB added, 1 kHz       " + "".join(f"{l:6d}" for l in levels))
for name, body in (("one stage at -30", ONE), ("three in series", CHAIN)):
    out = run(body, signal)
    row = []
    for i, l in enumerate(levels):
        end = (i + 1) * 2 * RATE
        row.append(db(tone_and_rest(out[end - RATE // 10:end], 1000)[0]) - db(amp(l)))
    print(f"{name:22s}" + "".join(f"{v:6.1f}" for v in row))

def pink(level, seconds):
    """Pink noise (P. Kellet's filter) at this level (RMS)."""
    b = [0.0] * 3
    x = []
    for _ in range(int(seconds * RATE)):
        w = random.gauss(0, 1)
        b[0] = 0.99765 * b[0] + w * 0.0990460
        b[1] = 0.96300 * b[1] + w * 0.2965164
        b[2] = 0.57000 * b[2] + w * 1.0526913
        x.append(b[0] + b[1] + b[2] + w * 0.1848)
    scale = amp(level) / math.sqrt(sum(v * v for v in x) / len(x))
    return [v * scale for v in x]

power = lambda part: math.sqrt(sum(v * v for v in part) / len(part))
noise = [pink(l, 2) for l in levels]
out = run(CHAIN, [v for part in noise for v in part])
print("\ndB added, pink noise  " + "".join(f"{l:6d}" for l in levels))
print(f"{'three in series':22s}" + "".join(
    f"{db(power(out[(i + 1) * 2 * RATE - RATE:(i + 1) * 2 * RATE]) / power(noise[i][-RATE:])):6.1f}"
    for i in range(len(levels))))

out = run(CHAIN, sine(1000, -10, 1) + sine(1000, -60, 2))
boost = [db(max(map(abs, out[RATE + n * RATE // 100:RATE + (n + 1) * RATE // 100])) / amp(-60)) for n in range(200)]
full = next((n * 10 for n in range(200) if boost[n] > boost[-1] - 1), None)
print(f"\nafter a loud tone stops, the full boost is back (within 1 dB) after {full} ms")

print("\nwhere the stages are working (a stage does nothing above its finishing point)")
print("steady tone: everything else, in dB below the tone (more negative is cleaner)")
print("jump from -60: how far above the settled peak, and how long more than 1 dB above")
for name, body in (("one stage", ONE), ("three in series", CHAIN)):
    for freq in (50, 100, 1000, 5000, 10000):
        for level in (-20, -10):
            out = run(body, sine(freq, -60, 0.5) + sine(freq, level, 2))
            _, rest = tone_and_rest(out[-RATE // 10:], freq)
            settled = max(map(abs, out[-RATE // 5:]))
            after = out[RATE // 2:RATE]
            over = [n for n, v in enumerate(after) if abs(v) > settled * 10 ** (1 / 20)]
            print(f"  {name:16s}{freq:6d} Hz to {level}   rest {rest:6.1f}   "
                  f"jump {db(max(map(abs, after)) / settled):+5.1f} dB for {1000 * (over[-1] if over else 0) / RATE:5.0f} ms")
