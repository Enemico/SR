#!/bin/sh
# Used to count, in Csound, how many samples of the left channel of an audio file are above 1.0 and above 2.0 (full scale
# is 1.0) and to find the highest one. It replaces a python check. The file is only read.
# Usage: sr-count-over.sh file.wav [more files]       (mono or stereo files)
set -eu
for f in "$@"; do
  work=$(mktemp -d)
  cat > "$work/o.orc" <<'EOT'
sr = 44100
ksmps = 1
nchnls = 1
0dbfs = 1
gkover1 init 0
gkover2 init 0
gkhigh init 0
opcode Count, 0, a                          ; counts one sample at a time, prints on the last one
  aL xin
  k1 = abs(k(aL))
  gkover1 = gkover1 + (k1 > 1 ? 1 : 0)
  gkover2 = gkover2 + (k1 > 2 ? 1 : 0)
  gkhigh = max(gkhigh, k1)
  ilast = p3 - 0.0001
  kt timeinsts
  if (kt >= ilast) then
    printks "RESULT above 1.0: %d, above 2.0: %d, highest %.2f\n", 0, gkover1, gkover2, gkhigh
  endif
endop
instr 1                                     ; mono file
  aL diskin2 p4, 1
  Count aL
endin
instr 2                                     ; stereo file: only the left channel
  aL, aR diskin2 p4, 1
  Count aL
endin
EOT
  secs=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f")
  ch=$(ffprobe -v error -show_entries stream=channels -of csv=p=0 "$f")
  printf 'i%s 0 %s "%s"\ne\n' "$ch" "$secs" "$f" > "$work/s.sco"
  printf '%-40s ' "$(basename "$f")"
  csound -d -n "$work/o.orc" "$work/s.sco" 2>&1 | grep -a RESULT | tail -1 | sed 's/.*RESULT //'
  rm -r "$work"
done
