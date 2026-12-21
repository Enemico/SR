#!/bin/sh
# Used to run sr-blocks.csd on audio files (stereo). Originals are not changed.
# The whole file runs in one piece on one core, so the filters and detectors carry
# their state from the first sample to the last.
# Usage: sr-blocks.sh MODE DRIVE file [more files]
#   MODE  0 = recording only, 1 = recording + tape + playback, 2 = check (no tape),
#         3 = playback only (tape already recorded with SR)
#   DRIVE = dB harder than "average at zero" (only matters for the sound in mode 1)
#   writes file-blocksMODE+DRIVE.wav
# The sample rate of the file is not changed.
set -eu
here=$(dirname "$(readlink -f "$0")")
mode=$1; drive=$2; shift 2
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "$here/sr-blocks.csd" > "$work/o.orc"

for in in "$@"; do
    out="${in%.*}-blocks$mode+$drive.wav"
    [ -e "$out" ] && { echo "skipped, already exists: $out"; continue; }
    rate=$(ffprobe -v error -show_entries stream=sample_rate -of csv=p=0 "$in")
    # input level: -8 dB puts a loud MP3's average on the reference level, then DRIVE
    gain=$(echo "$drive - 8" | bc)
    ffmpeg -v error -y -i "$in" -af "volume=${gain}dB" -ac 2 -c:a pcm_f32le "$work/in.wav"
    secs=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$work/in.wav")
    printf 'i1 0 %s "%s" %s\ne\n' "$secs" "$work/in.wav" "$mode" > "$work/s.sco"
    csound -d -m0 -W -f -r "$rate" -k "$rate" -o "$work/out.wav" "$work/o.orc" "$work/s.sco" > "$work/log" 2>&1 ||
        { tail -20 "$work/log"; exit 1; }
    grep -E '(INIT|PERF) ERROR|^[1-9][0-9]* errors' "$work/log" && exit 1
    # output level: undo the input gain
    ffmpeg -v error -i "$work/out.wav" -af "volume=$(echo "0 - ($gain)" | bc)dB" -c:a pcm_f32le "$out"
    echo "written: $out"
done
