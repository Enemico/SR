#!/bin/sh
# Used to compare sr-record.csd with the 52 values read from the graphs of the SR paper, measured in Csound only
# (no python). Each point of sr-check-points.txt is one short Csound run, made by sr-gain-in-csound.sh (one tone)
# or sr-near-in-csound.sh (a quiet probe next to a loud tone). The probe plays alone, as in the paper's sweeps.
# Prints one line per point and, at the end, the average and the worst difference from the paper.
# Usage: sr-check-in-csound.sh        SR_CSD=file tries another csd instead of the repo one.
dir=$(dirname "$0")
number() { grep -a -o -m 1 -E -- '-?[0-9]+\.[0-9]' | head -n 1; }
grep -v '^#' "$dir/sr-check-points.txt" | while read -r loudhz loudlevel probehz paper name; do
  if [ "$probehz" = "$loudhz" ]; then
    mine=$(sh "$dir/sr-gain-in-csound.sh" "$probehz" "$loudlevel" | number)
  else
    mine=$(sh "$dir/sr-near-in-csound.sh" "$loudhz" "$loudlevel" "$probehz" | number)
  fi
  echo "$name $probehz $paper $mine"
done | awk '
  { diff = $4 - $3; size = diff < 0 ? -diff : diff
    printf "%-28s %6d Hz  paper %5.1f  mine %5.1f  difference %+5.1f\n", $1, $2, $3, $4, diff
    total += size; count++; if (size > worst) worst = size }
  END { printf "points %d, average difference %.2f dB, worst %.1f dB\n", count, total / count, worst }'
