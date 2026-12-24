#!/bin/sh
# Used to find how high the added part of each stage goes in steady state, to set a knee for a limiter on it.
# For each point of sr-check-points.txt (the same 52 as the paper check), the tone (or loud tone plus -70 dB probe)
# plays 2 s through the Record opcode of sr-record.csd, and the highest absolute value of each of the 5 stage outputs
# (high 1, low 1, high 2, low 2, high 3: the part each stage adds, with its boost) is taken over the last 0.4 s.
# Levels are printed in dB against giRef. At the end: the highest value per stage and the point that made it.
# Usage: sr-stage-peaks-in-csound.sh        SR_CSD=file tries another csd instead of the repo one.
set -eu
dir=$(dirname "$0")
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "${SR_CSD:-$dir/../sr-record.csd}" | awk '/^instr 1 /{exit} {print}' |
  sed 's/^  xout acombined + aLow2 + aHigh3/  gkP1 = max(gkP1, abs(k(aHigh1)) * gkWin)\n  gkP2 = max(gkP2, abs(k(aLow1)) * gkWin)\n  gkP3 = max(gkP3, abs(k(aHigh2)) * gkWin)\n  gkP4 = max(gkP4, abs(k(aLow2)) * gkWin)\n  gkP5 = max(gkP5, abs(k(aHigh3)) * gkWin)\n  xout acombined + aLow2 + aHigh3/' > "$work/o.orc"
# the global variables must be declared before the opcodes; put them after the header lines
sed -i '0,/^giRef/s//gkWin init 0\ngkP1 init 0\ngkP2 init 0\ngkP3 init 0\ngkP4 init 0\ngkP5 init 0\ngiRef/' "$work/o.orc"
cat >> "$work/o.orc" <<'EOT'
instr 1
  iloud = giRef * ampdb(p5)
  iprobe = giRef * ampdb(p7)
  ilast = p3 - 0.0001
  ain = oscili(iloud, p4) + oscili(iprobe, p6) * p8
  kt timeinsts
  gkWin = (kt > p3 - 0.4) ? 1 : 0
  aout Record ain
  if (kt >= ilast) then
    printks "peaks %.1f %.1f %.1f %.1f %.1f\n", 0, 20 * log10(max(gkP1, 1e-9) / giRef), 20 * log10(max(gkP2, 1e-9) / giRef), 20 * log10(max(gkP3, 1e-9) / giRef), 20 * log10(max(gkP4, 1e-9) / giRef), 20 * log10(max(gkP5, 1e-9) / giRef)
  endif
endin
EOT
grep -v '^#' "$dir/sr-check-points.txt" | while read -r loudhz loudlevel probehz paper name; do
  if [ "$probehz" = "$loudhz" ]; then probeon=0; else probeon=1; fi
  printf 'i1 0 2 %s %s %s -70 %s\ne\n' "$loudhz" "$loudlevel" "$probehz" "$probeon" > "$work/s.sco"
  result=$(csound -d -n -r 44100 -k 44100 "$work/o.orc" "$work/s.sco" 2>&1 | grep -a -o 'peaks .*\|rror.*' | head -n 1)
  echo "$loudhz $loudlevel $probehz $result"
done | awk '
  { printf "loud %5d Hz %4d dB probe %5d Hz  stage peaks dB re Dolby level: %s %s %s %s %s\n", $1, $2, $3, $5, $6, $7, $8, $9
    for (s = 1; s <= 5; s++) if (!(s in best) || $(4 + s) > best[s]) { best[s] = $(4 + s); at[s] = $1 " Hz " $2 " dB, probe " $3 " Hz" } }
  END { split("high1 low1 high2 low2 high3", n, " ")
        for (s = 1; s <= 5; s++) printf "highest %s: %.1f dB, at loud %s\n", n[s], best[s], at[s] }'
