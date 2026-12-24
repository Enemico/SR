#!/bin/sh
# Used to compare the code before any limiter (git commit 9c404b8, or the one in BEFORE) with the code now, on real songs, with --fast.
# For each song: a 60 s piece starting at 60 s is cut out (lowered to -1 dBFS if it is louder, since lossy files can go over
# full scale), run through sr-record.sh --fast of that commit and of the working folder, and the highest sample of each
# result (left channel, dBFS) and the number of samples above full scale (counted in Csound by sr-count-over.sh) are printed.
# Usage: sr-songs-fast-test.sh song [more songs]      Nothing in the repo is changed; files go to a temporary folder.
set -eu
here=$(dirname "$(readlink -f "$0")")
repo=$here/..
work=$(mktemp -d); trap 'rm -r "$work"' EXIT
mkdir "$work/old"
git -C "$repo" show "${BEFORE:-9c404b8}:sr-record.csd" > "$work/old/sr-record.csd"
git -C "$repo" show "${BEFORE:-9c404b8}:sr-record.sh" > "$work/old/sr-record.sh"
peak() { ffmpeg -nostdin -i "$1" -af "pan=mono|c0=c0,astats" -f null - 2>&1 | grep "Peak level dB" | tail -n 1 | awk '{print $NF}'; }
for song in "$@"; do
  n=$(basename "$song"); n=${n%.*}
  ffmpeg -v error -y -ss 60 -t 60 -i "$song" -ac 2 -c:a pcm_f32le "$work/piece.wav"
  p=$(peak "$work/piece.wav")
  if awk -v p="$p" 'BEGIN { exit !(p > -1) }'; then
    ffmpeg -v error -y -i "$work/piece.wav" -af "volume=$(awk -v p="$p" 'BEGIN { print -1 - p }')dB" -c:a pcm_f32le "$work/in.wav"
  else
    cp "$work/piece.wav" "$work/in.wav"
  fi
  cp "$work/in.wav" "$work/old/in.wav"; cp "$work/in.wav" "$work/new.wav"
  sh "$work/old/sr-record.sh" --fast "$work/old/in.wav" > /dev/null
  sh "$repo/sr-record.sh" --fast "$work/new.wav" > /dev/null
  sh "$repo/sr-record.sh" --fast --no-limit "$work/new.wav" > /dev/null
  printf '%s | in %s | before %s (%s) | six limiters only %s (%s) | now %s (%s)\n' "$n" "$(peak "$work/in.wav")" \
    "$(peak "$work/old/in-rec-fast.wav")" "$(sh "$here/sr-count-over.sh" "$work/old/in-rec-fast.wav" | sed 's/.*above 1.0: \([0-9]*\),.*/\1 over/')" \
    "$(peak "$work/new-rec-fast-nolimit.wav")" "$(sh "$here/sr-count-over.sh" "$work/new-rec-fast-nolimit.wav" | sed 's/.*above 1.0: \([0-9]*\),.*/\1 over/')" \
    "$(peak "$work/new-rec-fast.wav")" "$(sh "$here/sr-count-over.sh" "$work/new-rec-fast.wav" | sed 's/.*above 1.0: \([0-9]*\),.*/\1 over/')"
  rm -f "$work/old/in-rec-fast.wav" "$work/new-rec-fast.wav" "$work/new-rec-fast-nolimit.wav"
done
