#!/bin/sh
# Used to check that Csound can also do the measuring: it plays one tone through the Record opcode of sr-record.csd
# and prints how many dB were added, with no python and no ffmpeg. The tone plays 1 s, the last 0.4 s are measured by
# multiplying the output with a sine and a cosine of the tone's frequency and averaging (the same idea as the Goertzel
# sums of sr-record-check.py). The repo file is only read.
# Usage: sr-gain-in-csound.sh frequency level_in_dB_against_reference [frequency_that_plays_1s_before]
# (the reference level is giRef of the csd, now -14 dBFS). SR_CSD=file tries another csd (default: the repo one).
set -eu
f=${1:-1000} l=${2:-0} before=${3:-0}   # before: a tone of this frequency (Hz, same level) plays 1 s first, in the same run; 0 = none
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "${SR_CSD:-$(dirname "$0")/../sr-record.csd}" | awk '/^instr 1 /{exit} {print}' > "$work/o.orc"
cat >> "$work/o.orc" <<'EOT'
instr 1
  ifreq = p4
  iamp = giRef * ampdb(p5)
  ilast = p3 - 0.0001
  kf = (p6 > 0 && timeinsts() < 1) ? p6 : ifreq
  ain oscili iamp, kf
  aout Record ain
  ; hann window over the last 0.4 s of the tone, then quadrature sums of the output
  kt timeinsts
  kwin = (kt > p3 - 0.4) ? 0.5 - 0.5 * cos(2 * $M_PI * (kt - (p3 - 0.4)) / 0.4) : 0
  kc init 0
  ks init 0
  kn init 0
  aph phasor ifreq
  kc = kc + k(aout * cos(2 * $M_PI * aph)) * kwin
  ks = ks + k(aout * sin(2 * $M_PI * aph)) * kwin
  kn = kn + kwin
  if (kt >= ilast) then
    kmeasured = 4 * sqrt(kc * kc + ks * ks) / (kn * 2)
    printks "added %.1f dB\n", 0, 20 * log10(kmeasured / iamp)
  endif
endin
EOT
dur=1; [ "${before%%.*}" -gt 0 ] && dur=2
printf 'i1 0 %s %s %s %s\ne\n' "$dur" "$f" "$l" "$before" > "$work/s.sco"
[ -n "${SR_KEEP:-}" ] && cp "$work/o.orc" "$SR_KEEP"
csound -d -n -r 44100 -k 44100 "$work/o.orc" "$work/s.sco" 2>&1 | grep -a -E "added|rror|line|>>>" | cut -c1-140
