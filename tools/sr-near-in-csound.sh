#!/bin/sh
# Used to measure in Csound (no python) how much a quiet probe tone is boosted while a loud tone plays at another
# frequency: both tones play 2 s through the Record opcode of sr-record.csd, the last 0.4 s are measured at the
# probe frequency (multiplied with a sine and a cosine, Hann window) and the added dB of the probe is printed.
# Usage: sr-near-in-csound.sh loud_freq loud_level_dB probe_freq [probe_level_dB, default -70]
# Levels are in dB against the reference level giRef of the csd. SR_CSD=file tries another csd (default: the repo one).
set -eu
fl=$1 ll=$2 fp=$3 lp=${4:--70}
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "${SR_CSD:-$(dirname "$0")/../sr-record.csd}" | awk '/^instr 1 /{exit} {print}' > "$work/o.orc"
cat >> "$work/o.orc" <<'EOT'
instr 1
  iloud = giRef * ampdb(p5)
  iprobe = giRef * ampdb(p7)
  ilast = p3 - 0.0001
  ain = oscili(iloud, p4) + oscili(iprobe, p6)
  aout Record ain
  kt timeinsts
  kwin = (kt > p3 - 0.4) ? 0.5 - 0.5 * cos(2 * $M_PI * (kt - (p3 - 0.4)) / 0.4) : 0
  kc init 0
  ks init 0
  kn init 0
  aph phasor p6
  kc = kc + k(aout * cos(2 * $M_PI * aph)) * kwin
  ks = ks + k(aout * sin(2 * $M_PI * aph)) * kwin
  kn = kn + kwin
  if (kt >= ilast) then
    kmeasured = 4 * sqrt(kc * kc + ks * ks) / (kn * 2)
    printks "probe added %.1f dB\n", 0, 20 * log10(kmeasured / iprobe)
  endif
endin
EOT
printf 'i1 0 2 %s %s %s %s\ne\n' "$fl" "$ll" "$fp" "$lp" > "$work/s.sco"
csound -d -n -r 44100 -k 44100 "$work/o.orc" "$work/s.sco" 2>&1 | grep -a -o "probe added [-0-9.]* dB\|rror[^ ]*" | head -n 1
