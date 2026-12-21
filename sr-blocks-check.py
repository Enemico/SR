#!/usr/bin/env python3
# Used to compare the recording side of sr-blocks.csd with the graphs in Dolby's
# SR paper. It uses the same test tones and target values as sr-style-fit.py.
# Nothing is changed. Takes several minutes.
import importlib.util, math, os, subprocess, tempfile
from array import array

here = os.path.dirname(os.path.realpath(__file__))
spec = importlib.util.spec_from_file_location("fit", f"{here}/sr-style-fit.py")
fit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fit)

with tempfile.TemporaryDirectory() as work:
    fit.write_test_file(f"{work}/tests.wav")
    text = open(f"{here}/sr-blocks.csd").read()
    open(f"{work}/o.orc", "w").write(
        text.split("<CsInstruments>\n")[1].split("</CsInstruments>")[0])
    open(f"{work}/s.sco", "w").write(
        f'i1 0 {len(fit.TESTS) * fit.SEG} "{work}/tests.wav" 0\ne\n')
    subprocess.run(["csound", "-d", "-m0", "-h", "-f", "-r", str(fit.RATE), "-k", str(fit.RATE), "-o", f"{work}/out.raw",
                    f"{work}/o.orc", f"{work}/s.sco"], check=True, capture_output=True)
    out = array("f", open(f"{work}/out.raw", "rb").read())[0::2]

rows = []
for i, (name, loud, probes) in enumerate(fit.TESTS):
    end = int((i + 1) * fit.SEG * fit.RATE)
    block = out[end - int(fit.WIN * fit.RATE):end]
    for f, wanted in probes.items():
        inp = fit.amp(loud[1]) if loud and f == loud[0] else fit.amp(fit.PROBE)
        got = 20 * math.log10(max(fit.level_at(block, f), 1e-12) / inp)
        rows.append((name, f, wanted, got))
for name, f, w, g in rows:
    print(f"{name:24s} {f:6d} Hz  Dolby {w:6.1f}  mine {g:6.1f}  diff {g - w:+5.1f}")
diffs = sorted(abs(g - w) for _, _, w, g in rows)
print(f"points {len(diffs)}, average error {fit.error(rows):.2f} dB, half are within "
      f"{diffs[len(diffs) // 2]:.1f} dB, worst {diffs[-1]:.1f} dB")
