# SR

## What we are aiming for

To add the sound of Dolby SR (Spectral Recording) to digital audio files, using
Csound's own filters.

SR has two halves. Recording boosts quiet sounds, frequency by frequency, where no
loud sound covers them. Playback lowers them again by the same amount, so recording
followed by playback gives back the original. The SR sound on a digital file
therefore comes from the **recording half only**, and that is all this repository does.
A processed file has more quiet detail and more treble than the original.

This is not a Dolby product and it has never been compared with a real SR unit.
"Dolby" and "SR" are trademarks of Dolby Laboratories.

## How to run

Tested on Linux (Ubuntu kernel) with Csound 6.18.

```
sudo apt install csound ffmpeg python3
./sr-record.sh song.wav            # writes song-rec.wav
./sr-record.sh a.wav b.mp3 c.flac  # several files, one after the other
```

The input is never changed, and an existing output file is not overwritten. The
output is a stereo 32-bit float WAV at the sample rate of the input.

**The output can go over full scale** (peaks up to +3.4 dB on the song tested). The
32-bit float WAV keeps those peaks, so the file itself is not clipped. It can clip
when it is played, because a sound card cannot go above full scale, and it will clip
if it is converted to MP3 or 16-bit as it is. Lowering it by 4 dB avoids this:

```
ffplay -nodisp -autoexit -af volume=-4dB song-rec.wav     # to listen
ffmpeg -i song-rec.wav -af volume=-4dB song-rec.mp3       # to make a copy
```

A limiter was tried and removed, because the song sounded better without it.

It takes about 7 seconds for 10 seconds of 44.1 kHz audio (Intel i7-6820HQ, one core).

### Fast option

```
./sr-record.sh --fast song.wav     # writes song-rec-fast.wav
```

Processes 10 samples per block instead of 1. It is about 5 times faster, but it
**does not sound the same**: the controls react one block late, and the result is
louder with higher peaks. The default is 1 sample.

## How it works

`sr-record.csd` follows the block diagrams of Dolby's 1987 paper (figures 1 and 8 to
11): spectral skewing, three stages (high, mid, low level) with fixed and sliding
bands, modulation control, overshoot suppressors and antisaturation.

By default it processes one sample at a time (`ksmps = 1`), because each control
voltage is used on the next sample. The filters are Csound opcodes: `zdf_1pole`, `butterlp`,
`butterhp`, `tone` and `filter2`. The two peak holds are one line of arithmetic each.

## How close it is

```
python3 sr-record-check.py
```

It plays test tones and compares the boost with 52 values read by eye from figures 12
to 16 of the paper (accurate to about 1 to 2 dB). The average difference is 3.7 dB
and the worst point is 14 dB (a 3 kHz tone at 0 dB, read at 10 kHz: the paper has
3.0 dB, the code gives 10.0 dB).

```
python3 spectrum-compare.py original.wav processed.wav
```

Prints how the average spectrum of a processed file differs from the original.

## What is guessed or missing

Dolby did not publish these, so the values in the code are guesses:

- how a control voltage turns into the resistance of the FETs that move the bands
- the detector and overshoot thresholds, the modulation control strengths, the boost
  of one stage (8.3 dB) and the low-frequency suppressor settings
- the charge time of the overshoot suppressors (1 ms)

Also:

- The two all-pass networks in the modulation control paths are left out, because no
  source gives their values.
- The smoothing times and the 10 kHz weighting differ from stage to stage in the
  paper. The code uses one value for all.

## Sources

- R. Dolby, "The Spectral Recording Process", Journal of the Audio Engineering
  Society, vol. 35, no. 3, March 1987, pages 99 to 118. The main source. It is under
  copyright, so get it from the AES library: https://aes2.org/publications/elibrary-page/?id=5222
- US patents 4,736,433, 4,490,691, 4,498,055 and 4,922,535, and US Re. 28,426
  (Dolby B-type), for the control circuits.
- onsemi application note AN-6603, for how a FET behaves as a variable resistor.

The paper and patents are not copied into this repository.

### The patents have expired

As listed by Google Patents, checked on 2026-12-21:

| Patent | About | Filed | Granted | Expired |
|---|---|---|---|---|
| US Re. 28,426 | B-type compressors and expanders | 1973 | 1975 (reissue) | yes, no date given |
| US 4,490,691 | compressor-expander circuits | 1981 | 1984 | 2001-12-25 |
| US 4,498,055 | modulation control | 1981 | 1985 | 2002-02-05 |
| US 4,736,433 | action substitution and superposition | 1986 | 1988 | 2005-06-17 |
| US 4,922,535 | control of transients | 1986 | 1990 | 2007-05-01 |

These are the US patents used as sources here. This is not a search of every patent on
SR or of patents in other countries, and it is not legal advice. An expired patent
does not free the trademarks ("Dolby", "SR") or the copyright of the paper.

## License

GNU General Public License, version 3 or later (GPL-3.0-or-later). The full text is in
`LICENSE`.
