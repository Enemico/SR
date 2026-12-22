#!/usr/bin/env python3
# Used to run the code of ../sr-record.csd as one Csound program that stays on, change its values
# while it runs (over Csound's network port) and read the boost at ten pitches at once. No sound comes out.
# The repo file is only read.
#   python3 sr-live.py start                      (run this one in the background)
#   python3 sr-live.py                            boost with the current values, no loud tone
#   python3 sr-live.py loud=800:0 giM=0.4         loud tone at 800 Hz, 0 dB; change a value (it stays)
#   values: giStage giG giV giM giOver giOverLF giSecond giCharge, thresholds giT1 giT2 giT3 (high) giL1 giL2 (low)
#   python3 sr-live.py stop
import os, re, socket, subprocess, sys, tempfile, time

PORT, LOG = 7077, os.path.join(tempfile.gettempdir(), "sr-live.log")
CTL = os.path.join(tempfile.gettempdir(), "sr-live-ctl.txt")
PROBES = (50, 100, 200, 400, 800, 1500, 3000, 5000, 10000, 15000)

def start():
    csd = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sr-record.csd")).read()
    orc = csd[csd.index("<CsInstruments>") + 15:csd.index("</CsInstruments>")]
    orc = orc[:orc.index("instr 1 ")]
    for stage, name, value in (("High", "giT1", -30), ("High", "giT2", -48), ("High", "giT3", -62),
                               ("Low", "giL1", -30), ("Low", "giL2", -48)):   # giL = low band stages
        orc = re.sub(rf"({stage}Stage [^\n]*?), {value}\b", rf"\1, {name}", orc)
        orc = orc.replace("giRef = ", f"{name} = {value}\ngiRef = ", 1)
    # two switches for the low band stages: giPulse = 0 removes the bass pulse, giSmooth stretches the fast smoothing
    low = orc[orc.index("opcode LowStage"):]
    low = low[:low.index("endop")]
    new = low
    for old, repl in (("* ifixedlimit / (0.02 * kr)", "* ifixedlimit / (0.02 * kr) * giPulse"),
                      ("giFixedFast", "(giFixedFast * giSmooth)"),
                      ("giLowSlideFast", "(giLowSlideFast * giSmooth)")):
        assert old in new, old
        new = new.replace(old, repl)
    # record the middle low stage: its two control values and the two modulation control signals it gets
    new = new.replace("  xout aout * giStage", "  if ithreshold == giL2 then\n    gkcf = kFixedControl / ifixedlimit\n    gkcs = kSlideControl / islidelimit\n    gkm4 = kMC4 / islidelimit\n    gkm6 = kMC6 / ifixedlimit\n  endif\n  xout aout * giStage")
    orc = orc.replace(low, new)
    orc = orc.replace("giRef = ", "giPulse = 1\ngiSmooth = 1\ngiRef = ", 1)
    orc = "gkcf init 0\ngkcs init 0\ngkm4 init 0\ngkm6 init 0\ngiDump = 0\n" + orc if False else orc.replace("giRef = ", "gkcf init 0\ngkcs init 0\ngkm4 init 0\ngkm6 init 0\ngiDump = 0\ngiRef = ", 1)
    # the paper's phase shifter on modulation control 4 (p. 107), missing in the repo; giAP = its frequency, 0 = off
    old = "  aMC4 = abs(aLow200)\n"
    assert old in orc, old
    orc = orc.replace(old, "  if giAP > 0 then\n    alp zdf_1pole aLow200, giAP\n    aLow200 = 2 * alp - aLow200\n  endif\n" + old)
    orc = orc.replace("giRef = ", "giAP = 0\ngiRef = ", 1)
    # stretch the two slow times of the low stages: giSlide = the 150 ms (sliding band), giFixed = the 300 ms (fixed)
    low = orc[orc.index("opcode LowStage"):]
    low = low[:low.index("endop")]
    assert "giLowSlideSlow" in low and "giLowFixedSlow" in low
    orc = orc.replace(low, low.replace("giLowSlideSlow", "(giLowSlideSlow * giSlide)").replace("giLowFixedSlow", "(giLowFixedSlow * giFixed)"))
    orc = orc.replace("giRef = ", "giSlide = 1\ngiFixed = 1\ngiRef = ", 1)
    add = lambda form: "\n".join(form.format(n=n, f=f) for n, f in enumerate(PROBES))
    orc += f"""
giLoudF = 0
giLoudL = -200
giProbe = 1                                   ; 0 = no quiet test tones, to see what else is there
instr 1                                       ; one try: 3 s, measured over the last second
  atime line 0, 1, 1
  ain = 0
{add("  asin{n} oscili 1, {f}, -1")}
{add("  acos{n} oscili 1, {f}, -1, 0.25")}
{add("  ain += asin{n} * ampdbfs(-100) * giProbe        ; quiet test tone, 80 dB below the reference")}
  ain += oscili(ampdbfs(giLoudL - 20), giLoudF > 0 ? giLoudF + 7 : 0)   ; 7 Hz off, so it is not counted
  aout Record ain
  kt = k(atime)
  kn init 0
{add("  ks{n} init 0")}
{add("  kc{n} init 0")}
  if kt >= 2 && kt < 3 then
{add("    ks{n} += k(aout) * k(asin{n})")}
{add("    kc{n} += k(aout) * k(acos{n})")}
    kn += 1
    if giDump == 1 then
      fprintks "{CTL}", "%f %f %f %f\\n", gkcf, gkcs, gkm4, gkm6
    endif
  endif
  if release() == 1 then
{add('    printks2 "", 0')}
    printks "BOOST {" ".join(["%.1f"] * len(PROBES))}\\n", 0, {", ".join(f"dbamp(2 * sqrt(ks{n}^2 + kc{n}^2) / kn + 1e-12) + 100" for n in range(len(PROBES)))}
  endif
endin
"""
    orc = orc.replace('    printks2 "", 0\n', "")
    work = tempfile.mkdtemp()
    open(f"{work}/l.orc", "w").write(orc)
    open(f"{work}/l.sco", "w").write("f0 z\n")
    os.execvp("sh", ["sh", "-c", f"exec csound -d -m0 --port={PORT} -+rtaudio=pulse -odac -b 512 -B 4096 "
                                 f"{work}/l.orc {work}/l.sco > {LOG} 2>&1"])

def send(text):
    socket.socket(socket.AF_INET, socket.SOCK_DGRAM).sendto(text.encode(), ("127.0.0.1", PORT))

if sys.argv[1:] == ["start"]:
    start()
if sys.argv[1:] == ["stop"]:
    send("##close##")
    raise SystemExit
loud, level, code = 0, -200, []
for word in sys.argv[1:]:
    name, value = word.split("=")
    if name == "loud":
        loud, level = value.split(":")
    else:
        code.append(f"{name} = {float(value)}")
before = open(LOG).read().count("BOOST")
send("\n".join(code + [f"giLoudF = {loud}", f"giLoudL = {level}", 'schedule 1, 0, 3.01']))
for _ in range(100):
    time.sleep(0.1)
    lines = [l for l in open(LOG).read().splitlines() if "BOOST " in l]
    if len(lines) > before:
        break
else:
    raise SystemExit(f"no answer, see {LOG}")
print("Hz   " + "".join(f"{f:7d}" for f in PROBES))
print("dB   " + "".join(f"{v:>7s}" for v in lines[-1].split("BOOST ")[1].split()))
