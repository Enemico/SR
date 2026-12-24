#!/bin/sh
# Used to measure the highest sample of sr-record.sh output for the files given.
# It prints: file, input peak, output peak (both in dBFS, left channel), and the number of samples above
# full scale in the output (counted in Csound by sr-count-over.sh).
# Usage: sr-peaks-run.sh file.wav [more files]     (the files are copied to a temporary folder; nothing is changed)
set -eu
here=$(dirname "$0")
repo=$here/..
peak() { ffmpeg -nostdin -i "$1" -af "pan=mono|c0=c0,astats" -f null - 2>&1 | grep "Peak level dB" | tail -n 1 | awk '{print $NF}'; }
for f in "$@"; do
  w=$(mktemp -d); n=$(basename "$f" .wav); cp "$f" "$w/$n.wav"
  sh "$repo/sr-record.sh" "$w/$n.wav" >/dev/null 2>&1
  over=$(sh "$here/sr-count-over.sh" "$w/$n-rec.wav" | tr '\n' ' ')
  printf "%s | in %s | out %s | %s\n" "$n" "$(peak "$w/$n.wav")" "$(peak "$w/$n-rec.wav")" "$over"
  rm -rf "$w"
done
