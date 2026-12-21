#!/bin/sh
# Used to run only the SR recording half (sr-record.csd) on audio files, so
# that the result can be listened to. Originals are not changed.
# The whole file runs in one piece on one core, so the filters and detectors carry
# their state from the first sample to the last.
# Usage: sr-record.sh file [more files]
#   writes file-rec.wav next to each input, at the sample rate of the input
# The input is first lowered by 8 dB, which puts the average of a loud MP3 on the
# assumed reference level of the tape (-20 dBFS). The level is put back at the end, and
# a limiter keeps the peaks from going over full scale.
set -eu
here=$(dirname "$(readlink -f "$0")")
gain=-8
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "$here/sr-record.csd" > "$work/o.orc"

for in in "$@"; do
    out="${in%.*}-rec.wav"
    [ -e "$out" ] && { echo "skipped, already exists: $out"; continue; }
    rate=$(ffprobe -v error -show_entries stream=sample_rate -of csv=p=0 "$in")
    ffmpeg -v error -y -i "$in" -af "volume=${gain}dB" -ac 2 -c:a pcm_f32le "$work/in.wav"
    secs=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$work/in.wav")
    printf 'i1 0 %s "%s"\ne\n' "$secs" "$work/in.wav" > "$work/s.sco"
    csound -d -m0 -W -f -r "$rate" -k "$rate" -o "$work/out.wav" "$work/o.orc" "$work/s.sco" > "$work/log" 2>&1 ||
        { tail -20 "$work/log"; exit 1; }
    grep -E '(INIT|PERF) ERROR|^[1-9][0-9]* errors' "$work/log" && exit 1
    # put the level back; the limiter turns down only the peaks that would go above -1 dB (0.891)
    # level=false: no automatic volume change; latency=true: no delay against the input
    ffmpeg -v error -i "$work/out.wav" -af "volume=$((0 - gain))dB,alimiter=limit=0.891:level=false:latency=true" \
        -c:a pcm_f32le "$out"
    echo "written: $out"
done
