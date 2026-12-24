#!/bin/sh
# Used to find the highest output sample of sr-record.csd for sudden loud sounds, in Csound only: a 5 kHz and a 10 kHz
# tone that is quiet (-60 dB against the Dolby level) for 0.5 s and then loud (0 dB) for 0.3 s, and two synthetic kicks
# (808 and 909 style, the same as gen-kicks.csd, peak -6 dBFS). Prints the highest output sample in dBFS and the highest
# input sample, for each sound. The csd file is only read.
# Usage: sr-sudden-in-csound.sh        SR_CSD=file tries another csd instead of the repo one.
set -eu
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "${SR_CSD:-$(dirname "$0")/../sr-record.csd}" | awk '/^instr 1 /{exit} {print}' > "$work/o.orc"
cat >> "$work/o.orc" <<'EOT'
gkin init 0
gkout init 0
gkoutm init 0
instr 1                                     ; p4 = tone Hz: quiet 0.5 s, then loud
  kt timeinsts
  ain = oscili(giRef * ampdb(kt < 0.5 ? -60 : 0), p4)
  aout Record ain
  gkin = max(gkin, abs(k(ain)))
  gkout = max(gkout, abs(k(aout)))
  aml, amr MasterLimit aout, aout
  gkoutm = max(gkoutm, abs(k(aml)))
endin
instr 2                                     ; 808 style kick
  kf expseg 170, 0.06, 48, p3, 48
  kenv expseg 0.001, 0.002, 1, 0.9, 0.001, 1, 0.001
  ain = oscili(0.5 * kenv, kf)
  aout Record ain
  gkin = max(gkin, abs(k(ain)))
  gkout = max(gkout, abs(k(aout)))
  aml, amr MasterLimit aout, aout
  gkoutm = max(gkoutm, abs(k(aml)))
endin
instr 3                                     ; 909 style kick
  kf expseg 250, 0.04, 55, p3, 55
  kenv expseg 0.001, 0.001, 1, 0.3, 0.001, 1, 0.001
  asine oscili kenv, kf
  aclip = tanh(2.5 * asine) / tanh(2.5)
  anoise rand 1
  aclick butterhp anoise, 2000
  kclick expseg 1, 0.003, 0.001, p3, 0.001
  ain = 0.5 * (aclip + 0.25 * aclick * kclick)
  aout Record ain
  gkin = max(gkin, abs(k(ain)))
  gkout = max(gkout, abs(k(aout)))
  aml, amr MasterLimit aout, aout
  gkoutm = max(gkoutm, abs(k(aml)))
endin
instr 9                                     ; prints the result
  printks "in %.1f dBFS, out %.1f dBFS, out with master limiter %.1f dBFS\n", 0, 20 * log10(max(gkin, 1e-9)), 20 * log10(max(gkout, 1e-9)), 20 * log10(max(gkoutm, 1e-9))
endin
EOT
run() {   # name, score line
  printf '%s\ni9 %s 0.01\ne\n' "$2" "$3" > "$work/s.sco"
  printf '%-14s ' "$1"
  timeout 120 csound -d -n -r 44100 -k 44100 "$work/o.orc" "$work/s.sco" > "$work/out.txt" 2>&1 || true   # to a file: closing a pipe early made Csound hang
  grep -a -o 'in [-0-9.]* dBFS, out [-0-9.]* dBFS, out with master limiter [-0-9.]* dBFS' "$work/out.txt" | tail -n 1 | grep . || echo "no result"
}
run "5 kHz sudden" "i1 0 0.8 5000" 0.85
run "10 kHz sudden" "i1 0 0.8 10000" 0.85
run "808 kick" "i2 0 1.4" 1.5
run "909 kick" "i3 0 1.0" 1.1
