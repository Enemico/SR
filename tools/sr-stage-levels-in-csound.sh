#!/bin/sh
# Used to show how high each of the six signals goes before they are added, and the sum, for the four sudden sounds of
# sr-sudden-in-csound.sh (5 kHz and 10 kHz tone, quiet then loud; 808 and 909 style kick). The highest absolute sample of each
# is printed in dBFS: main signal, high 1, low 1, high 2, low 2, high 3, and the sum. The values are taken before the sum.
# (The code has no limiters on the six signals now; an old csd that has them gives the values after the limiters.)
# Usage: sr-stage-levels-in-csound.sh file.csd        (the csd is only read; try it on the repo csd and on git HEAD's)
set -eu
csd=$1
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
if grep -q aSkewedLate "$csd"; then main=aSkewedLate; late=Late; else main=askewed; late=; fi
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "$csd" | awk '/^instr 1 /{exit} {print}' |
  sed "s/^  xout acombined + aLow2$late + aHigh3/  gkP0 = max(gkP0, abs(k($main)))\n  gkP1 = max(gkP1, abs(k(aHigh1)))\n  gkP2 = max(gkP2, abs(k(aLow1)))\n  gkP3 = max(gkP3, abs(k(aHigh2)))\n  gkP4 = max(gkP4, abs(k(aLow2)))\n  gkP5 = max(gkP5, abs(k(aHigh3)))\n  xout acombined + aLow2$late + aHigh3/" > "$work/o.orc"
sed -i '0,/^giRef/s//gkP0 init 0\ngkP1 init 0\ngkP2 init 0\ngkP3 init 0\ngkP4 init 0\ngkP5 init 0\ngkS init 0\ngiRef/' "$work/o.orc"
cat >> "$work/o.orc" <<'EOT'
instr 1                                     ; p4 = tone Hz: quiet 0.5 s, then loud
  kt timeinsts
  ain = oscili(giRef * ampdb(kt < 0.5 ? -60 : 0), p4)
  aout Record ain
  gkS = max(gkS, abs(k(aout)))
endin
instr 2                                     ; 808 style kick
  kf expseg 170, 0.06, 48, p3, 48
  kenv expseg 0.001, 0.002, 1, 0.9, 0.001, 1, 0.001
  aout Record oscili(0.5 * kenv, kf)
  gkS = max(gkS, abs(k(aout)))
endin
instr 3                                     ; 909 style kick
  kf expseg 250, 0.04, 55, p3, 55
  kenv expseg 0.001, 0.001, 1, 0.3, 0.001, 1, 0.001
  asine oscili kenv, kf
  aclip = tanh(2.5 * asine) / tanh(2.5)
  anoise rand 1
  aclick butterhp anoise, 2000
  kclick expseg 1, 0.003, 0.001, p3, 0.001
  aout Record 0.5 * (aclip + 0.25 * aclick * kclick)
  gkS = max(gkS, abs(k(aout)))
endin
instr 9
  printks "levels %.1f %.1f %.1f %.1f %.1f %.1f %.1f\n", 0, 20*log10(max(gkP0,1e-9)), 20*log10(max(gkP1,1e-9)), 20*log10(max(gkP2,1e-9)), 20*log10(max(gkP3,1e-9)), 20*log10(max(gkP4,1e-9)), 20*log10(max(gkP5,1e-9)), 20*log10(max(gkS,1e-9))
endin
EOT
run() {   # name, score line, time to print
  printf '%s\ni9 %s 0.01\ne\n' "$2" "$3" > "$work/s.sco"
  timeout 120 csound -d -n -r 44100 -k 44100 "$work/o.orc" "$work/s.sco" > "$work/out.txt" 2>&1 || true
  printf '%-14s ' "$1"
  grep -a -o 'levels .*' "$work/out.txt" | tail -n 1 | sed 's/levels //' | grep . || echo "no result"
}
echo "sound          main   high1  low1   high2  low2   high3  sum"
run "5 kHz sudden" "i1 0 0.8 5000" 0.85
run "10 kHz sudden" "i1 0 0.8 10000" 0.85
run "808 kick" "i2 0 1.4" 1.5
run "909 kick" "i3 0 1.0" 1.1
