#!/usr/bin/env python3
# Used to see whether the control values of the middle low stage swing while the input tone is steady.
# Needs sr-live.py start running. Prints lowest, average, highest and the strongest swing frequency.
import math, os, subprocess, sys, tempfile, time

CTL = os.path.join(tempfile.gettempdir(), "sr-live-ctl.txt")
names = ("fixed band control", "sliding band control", "modulation control 4", "modulation control 6")

LOUD = int(sys.argv[1]) if sys.argv[1:] else 800    # the tone played is 7 Hz above this
for gim in (0.2, 0.8):
    subprocess.run(["python3", os.path.join(os.path.dirname(os.path.abspath(__file__)), "sr-live.py"), f"loud={LOUD}:0", "giProbe=0",
                    f"giM={gim}", "giDump=1", *sys.argv[2:]], check=True, capture_output=True)
    time.sleep(1)
    rows = [l.split() for l in open(CTL).read().splitlines()[-44100:]]
    print(f"\ngiM {gim}, loud {LOUD + 7} Hz tone at 0 dB (values in units of the stage's own threshold)")
    for i, name in enumerate(names):
        x = [float(r[i]) for r in rows]
        mean = sum(x) / len(x)
        def size(f):
            c = sum((v - mean) * math.cos(2 * math.pi * f * n / 44100) for n, v in enumerate(x))
            s = sum((v - mean) * math.sin(2 * math.pi * f * n / 44100) for n, v in enumerate(x))
            return math.hypot(c, s) * 2 / len(x)
        swing = max((size(f), f) for f in list(range(1, 60)) + list(range(60, 1000, 10)) + [LOUD + 7, 2 * (LOUD + 7)])
        print(f"  {name:22s} lowest {min(x):9.3f}  average {mean:9.3f}  highest {max(x):9.3f}"
              f"  strongest swing {swing[1]:5d} Hz, size {swing[0]:.3f}")
