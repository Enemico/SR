#!/bin/sh
# Used to run only the SR recording half (sr-record.csd) on audio files, so
# that the result can be listened to. Originals are not changed.
# The whole file runs in one piece on one core, so the filters and detectors carry
# their state from the first sample to the last.
# Usage: sr-record.sh [--fast] [--limit] [--giM 0.1 to 0.6] file [more files]
#   writes file-rec.wav next to each input, at the sample rate of the input.
#   If that file exists, the new one is called file-rec-v2.wav, then -v3 and so on.
#   The options used are added to the name, for example file-rec-fast-limit-giM0.4.wav
#   --fast:  10 samples per block instead of 1. Much faster, sounds different.
#   --limit: a limiter on the output turns down the peaks above 0 dBFS (8:1). Not part of SR.
#   --giM:   strength of the modulation control signals, in steps of 0.1 from 0.1 to 0.6.
#            Default 0.2. A higher value keeps more boost next to loud sounds, and
#            makes more sound that is not in the input (see NOTES.md).
# The input level is not changed: Dolby level is taken as +4 dBu (0 VU), which is
# -14 dBFS with the European alignment of 0 dBu = -18 dBFS (EBU R68).
# Without --limit the peaks can then be over full scale; the float WAV keeps them.
set -eu
here=$(dirname "$(readlink -f "$0")")
gain=0
block=1 limit=0
fast_name= limit_name= gim_name=
gim=0.2
while [ $# -gt 0 ]; do
    case $1 in
        --fast)  block=10; fast_name=-fast ;;
        --limit) limit=1; limit_name=-limit ;;
        --giM)
            case ${2:-} in
                0.1|0.2|0.3|0.4|0.5|0.6) gim=$2; gim_name=-giM$2; shift ;;
                *) echo "--giM must be 0.1, 0.2, 0.3, 0.4, 0.5 or 0.6" >&2; exit 1 ;;
            esac ;;
        -*) echo "unknown option: $1" >&2; exit 1 ;;
        *) break ;;
    esac
    shift
done
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
sed -n '/^<CsInstruments>/,/^<\/CsInstruments>/{/CsInstruments>/!p}' "$here/sr-record.csd" |
    sed -e "s/^ksmps = 1 /ksmps = $block /" -e "s/^giOut = 1 /giOut = ampdb($((0 - gain))) /" -e "s/^giLimit = 0 /giLimit = $limit /" -e "s/^giM = 0.2 /giM = $gim /" > "$work/o.orc"

for in in "$@"; do
    out="${in%.*}-rec$fast_name$limit_name$gim_name.wav"
    # a file with this name exists: add a version number (-v2, -v3, ...), never overwrite it
    version=1
    while [ -e "$out" ]; do
        version=$((version + 1))
        out="${in%.*}-rec$fast_name$limit_name$gim_name-v$version.wav"
    done
    rate=$(ffprobe -v error -show_entries stream=sample_rate -of csv=p=0 "$in")
    ffmpeg -v error -y -i "$in" -af "volume=${gain}dB" -ac 2 -c:a pcm_f32le "$work/in.wav"
    secs=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$work/in.wav")
    # the limiter delays the sound by 5 ms: run that much longer and cut it off the start
    delay=$((limit * rate * 5 / 1000))
    secs=$(awk -v s="$secs" -v d="$delay" -v r="$rate" 'BEGIN { printf "%.6f", s + d / r }')
    printf 'i1 0 %s "%s"\ne\n' "$secs" "$work/in.wav" > "$work/s.sco"
    csound -d -m0 -W -f -r "$rate" -o "$work/out.wav" "$work/o.orc" "$work/s.sco" > "$work/log" 2>&1 ||
        { tail -20 "$work/log"; exit 1; }
    grep -E '(INIT|PERF) ERROR|^[1-9][0-9]* errors' "$work/log" && exit 1
    ffmpeg -v error -i "$work/out.wav" -af "atrim=start_sample=$delay" -c:a pcm_f32le "$out"
    echo "written: $out"
done
