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

## Installation

Tested on Linux (Ubuntu kernel) with Csound 6.18.

```
sudo apt install git csound ffmpeg python3
git clone https://github.com/Enemico/SR.git
cd SR
```

- `csound` runs the processing.
- `ffmpeg` (it brings `ffprobe` and `ffplay`) reads any audio file, turns it into a
  float WAV and can play the result.
- `python3` is only needed for the two checking scripts.

## How to run

```
./sr-record.sh song.wav            # writes song-rec.wav
./sr-record.sh a.wav b.mp3 c.flac  # several files, one after the other
./sr-record.sh --limit song.wav           # with the limiter, writes song-rec-limit.wav
./sr-record.sh --giM 0.4 song.wav         # stronger modulation control, writes song-rec-giM0.4.wav
```

The input is never changed, and an existing output file is not overwritten. The
output is a stereo 32-bit float WAV at the sample rate of the input.

| Option | What it does |
|---|---|
| `--limit` | a limiter in Csound (`compress2`) turns down the peaks above about -1 dB. Not part of SR |
| `--fast` | 10 samples per block, faster but sounds different (see below) |
| `--giM` | strength of the modulation control signals: 0.1, 0.2, 0.3, 0.4, 0.5 or 0.6. Default 0.2. Higher keeps more boost next to loud sounds, and makes more sound that is not in the input (`NOTES.md`) |

**Without `--limit` the output can go over full scale.** On the song tested (own peak -1.5
dB) the output peaks at +0.2 dB. On seven 30 s excerpts of a CD album (lossless, peaks
between 0.66 and 0.99 before), the output peak is higher than the input peak in every one,
by 1.1 to 9.8 dB. Three tracks go over full scale by a lot: 171 samples up to +9.8 dB, 97
samples up to +5.4 dB, and 18 samples up to +0.8 dB; one more has a single sample at
+0.1 dB. On lossy music with its peak lowered to -1 dB, five of seven stayed at or below
that peak and the other two had a few samples at +1 dB and +7.5 dB. A sudden full scale
click, like a 909 kick, reaches +12 dB for a few milliseconds. The 32-bit float WAV keeps those peaks, so the file itself is not clipped.
It can clip when it is played, because a sound card cannot go above full scale, and it
will clip if it is converted to MP3 or 16-bit as it is. Lowering it by 4 dB is enough for
some music, but not for loud CD tracks (up to 10 dB) or single spikes:

```
ffplay -nodisp -autoexit -af volume=-4dB song-rec.wav     # to listen
ffmpeg -i song-rec.wav -af volume=-4dB song-rec.mp3       # to make a copy
```

With `--limit` only the loudest moments are changed, and the highest sample stayed below
0.97 (-0.3 dB) in every test (0.92 on the CD album), so it does not clip. Use it for a file that goes to 16-bit
or MP3.

It takes about 7.5 seconds for 10 seconds of 44.1 kHz audio (Intel i7-6820HQ, one core).

### Fast option

```
./sr-record.sh --fast song.wav     # writes song-rec-fast.wav
```

Processes 10 samples per block instead of 1. It is about 5 times faster, but it
**does not sound the same**: the controls react one block late, and the result is
louder with higher peaks. The default is 1 sample.

## How it works

`sr-record.csd` follows the block diagrams of Dolby's 1987 paper. The page numbers are
those of the journal.

| Part of the code | Figure in the paper | Text |
|---|---|---|
| `Record`: spectral skewing, the three stages, combiner and antisaturation | Fig. 1, p. 101 | pp. 106-107 |
| `HighStage` and `LowStage`: how the fixed and sliding bands are combined | Figs. 2 and 3, Eq. 1, p. 102 | pp. 100-103 |
| `ModulationControl` | Fig. 8, p. 108 | pp. 107-108 |
| `HighStage` | Fig. 9, p. 109 | pp. 108, 110-111 |
| `LowStage` | Figs. 10 and 11, pp. 111 and 113 | pp. 111-112, 114 |
| `sr-record-check.py` | Figs. 12-16, pp. 114-116 | pp. 115-116 |

By default it processes one sample at a time (`ksmps = 1`), because each control
voltage is used on the next sample. The filters are Csound opcodes: `zdf_1pole`, `butterlp`,
`butterhp`, `tone` and `filter2`. The two peak holds are one line of arithmetic each.

## How close it is

```
python3 sr-record-check.py
```

It plays test tones and compares the boost with 52 values read by eye from Figs. 12-16
(pp. 114-116) of the paper (accurate to about 1 to 2 dB). The average difference is 3.7 dB
and the worst point is 12 dB (a quiet 200 Hz tone next to a loud 800 Hz tone: the paper
boosts it by 6 dB, the code turns it down by 6 dB).

```
python3 spectrum-compare.py original.wav processed.wav
```

Prints how the average spectrum of a processed file differs from the original.

## Behaviour compared with the paper's text

Measured with single tones on 2026-12-22. Levels are in dB relative to the reference
level, which is -20 dBFS inside Csound. `sr-record.sh` lowers the input by 8 dB, so for
your file the reference level is at -12 dBFS.

**The code does not fully follow the paper: the curve is too flat, and loud sounds
still get added level.**

| The paper (pages 115-116) | What the code does | Match? |
|---|---|---|
| Very quiet sounds get the full boost | many quiet tones at once get 1.5 to 5.5 dB less than the paper from 500 Hz up | partly |
| Full boost stays up to -48 dB (low frequencies) or -62 dB (high) | the boost starts to drop a little early (up to 4 dB at those levels) | partly |
| From there to -5 dB, about 2 dB louder in gives 1 dB louder out | 1.5 dB in gives about 1 dB out | **no** |
| Above -5 dB the boost no longer changes | it is still changing at +10 dB | **no** |
| Quiet sounds at other pitches stay boosted next to a loud one | they mostly stay boosted more than the loud one | mostly |
| A very loud 5 kHz tone is turned down 2 dB | turned **up** 0.5 dB | no |
| A very loud 10 kHz tone is turned down 6 dB | turned down 2.3 dB | no |
| A very loud 15 kHz tone is turned down 10 dB | turned down 7.9 dB | nearly |
| A very loud 25 Hz tone is turned down 10 dB | turned down 8.7 dB | nearly |

The curve, as dB added to a single tone:

| Level in | 100 Hz | 1 kHz | 10 kHz |
|---|---|---|---|
| -70 | 16 | 23 | 20 |
| -60 | 16 | 23 | 19 |
| -50 | 14 | 20 | 14 |
| -40 | 12 | 17 | 11 |
| -30 | 9 | 16 | 7 |
| -20 | 6 | 10 | 5 |
| -10 | 3 | 8 | 1 |
| -5 | 2 | 7 | 0 |
| 0 | 1 | 4 | -2 |
| +10 | 0 | 1 | -3 |

### Can the guessed numbers fix it?

The tables below were measured on 2026-12-22 with the code as it is now. Each guessed
number was tried lower and higher, one at a time. All values are in dB, averaged over
100 Hz, 1, 3 and 10 kHz.

- **loud:** level added at -5 and 0 dB. Lower is better.
- **quiet:** level added at -60 dB. Higher is better.
- **rise:** how much the output rises when the input goes from -40 to -10 dB. The paper
  says "about 2:1", which would be 15. Its own full boost and level limits give about
  1.7:1 as the average over the whole range, so 17 to 18 is a fairer target.
- **near:** boost of quiet tones while a loud tone plays at another pitch. Higher is better.

| Setting | loud | quiet | rise | near |
|---|---|---|---|---|
| as it is | 2.5 | 20.1 | 20.5 | 12.9 |
| `giG` 100 / 1000 (now 300) | 3.6 / 2.1 | 20.7 / 19.2 | 20.5 / 20.6 | 14.3 / 13.8 |
| `giV` 3 / 30 (now 10) | 2.1 / 3.6 | 19.2 / 20.7 | 20.6 / 20.5 | 13.6 / 14.3 |
| `giM` 0.07 / 0.6 (now 0.2) | 1.4 / 3.7 | 18.8 / 21.2 | 20.5 / 19.5 | 10.8 / 16.6 |
| `giStage` 7 / 9 dB (now 8.3) | 1.8 / 3.2 | 17.4 / 21.1 | 21.5 / 20.0 | 9.7 / 14.6 |
| `giOver` 10 / 22 dB (now 16) | 2.5 / 2.5 | 19.8 / 20.2 | 20.5 / 20.5 | 12.5 / 13.1 |
| `giSecond` 20 / 32 dB (now 26) | 2.5 / 2.5 | 20.1 / 20.1 | 20.5 / 20.5 | 13.2 / 13.0 |
| `giCharge` 0.3 / 3 ms (now 1) | 2.5 / 2.5 | 20.1 / 20.1 | 20.4 / 20.5 | 12.9 / 13.7 |
| sliding threshold, high: -30 / -10 dB (now -20) | 1.6 / 3.6 | 18.8 / 21.1 | 20.9 / 20.6 | 11.2 / 14.5 |
| sliding threshold, low: -20 / 0 dB (now -10) | 2.5 / 2.9 | 20.1 / 20.1 | 20.6 / 20.5 | 12.6 / 14.4 |

Every setting that lowers the added level on loud sounds also lowers the boost on quiet
sounds or next to loud ones. **None changes the steepness of the curve**: the rise
stays between 19.5 and 21.5 dB. So tuning these numbers is not enough. The likely cause
is how the control circuits are built in the code; it has not been found yet.

The same settings were run on a whole song (no limiter). The table gives the level added,
in dB, in the quietest quarter and in the loudest quarter of the song, for bass (below
200 Hz), middle (200 Hz to 3 kHz) and treble (above 3 kHz).

| Setting | bass quiet | bass loud | middle quiet | middle loud | treble quiet | treble loud |
|---|---|---|---|---|---|---|
| as it is | 2.6 | -1.7 | 5.6 | 1.6 | 8.6 | 2.3 |
| `giG` 1000 | 2.6 | -2.4 | 5.3 | 1.3 | 8.3 | 1.8 |
| `giV` 30 | 3.2 | 0.0 | 6.1 | 2.1 | 9.0 | 3.3 |
| `giM` 0.03 | 1.2 | -2.2 | 4.4 | 1.5 | 6.9 | 1.6 |
| `giStage` 7 dB | 1.6 | -2.3 | 4.4 | 1.2 | 6.9 | 1.4 |
| sliding threshold, low, -20 dB | 2.5 | -2.2 | 5.6 | 1.6 | 8.6 | 2.3 |

These were measured on one 201 s track. The song agrees with the tones: the loudest
parts get 1.3 to 2.3 dB added in the middle and treble (bass is turned down 1.7 dB), and
the settings that reduce it also reduce the boost on quiet parts. The low sliding threshold at -20 dB is the exception: 0.5
dB less on loud bass, the same on quiet bass. On tones it costs 0.3 dB of boost next to
loud sounds on average, and up to 2.7 dB for single tones, so it was not used.

### Stronger limiting in each stage

A second round tried `giV` much lower than 100, which makes each stage limit more
strongly, together with a higher `giM`. **The code now uses `giV` 10 and `giM` 0.2.**

| Setting | loud | quiet | rise | near |
|---|---|---|---|---|
| `giV` 100, `giM` 0.1 | 4.3 | 21.1 | 20.9 | 13.6 |
| `giV` 10, `giM` 0.1 | 1.7 | 19.0 | 20.7 | 11.5 |
| `giV` 10, `giM` 0.2 (as it is) | 2.5 | 20.1 | 20.5 | 12.9 |

`giV` 10 with `giM` 0.2 adds much less on loud tones (2.5 against 4.3) and nearly keeps
the average boost next to loud tones (12.9 against 13.6). Its costs: a very quiet 10 kHz
tone gets 2 dB less boost, and a quiet 10 kHz tone next to a loud 3 kHz tone gets 5 dB
instead of 7. At 1 kHz and -5 dB the difference is small (7 dB added against 8). The rise
hardly moves. Switching modulation control off (`giM` 0) removes most of the boost next to
loud tones (4.8 instead of 12.9), so that part is needed.

### Further tests, old values against new

On the whole song (same method as above) the new values are better on loud parts:

| Values | bass quiet | bass loud | middle quiet | middle loud | treble quiet | treble loud |
|---|---|---|---|---|---|---|
| old (`giV` 100, `giM` 0.1) | 3.8 | 1.8 | 6.4 | 2.9 | 9.0 | 4.1 |
| new (`giV` 10, `giM` 0.2) | 2.6 | -1.7 | 5.6 | 1.6 | 8.6 | 2.3 |

A tone that jumps from very quiet to loud goes above its settled level for a moment
(first 30 ms):

| Tone | 50 Hz | 100 Hz | 1 kHz | 5 kHz | 10 kHz |
|---|---|---|---|---|---|
| old values | +2.8 dB | +0.6 dB | +3.8 dB | +10.5 dB | +15.8 dB |
| new values | +0.3 dB | -0.3 dB | +2.7 dB | +12.3 dB | +15.7 dB |

**Sudden loud treble overshoots by up to 16 dB**, with the old and the new values. The
overshoot suppressors do not hold it back enough.

Silence stays silent. Full-scale noise and a full-scale square wave give no invalid
samples; their output reaches +17.5 and +20.2 dBFS with both sets of values.

### The 12 kHz filter of the spectral skewing

Csound's `butterlp` cuts 11 dB more at 18 kHz than the analog filter would, at 44.1 kHz.
The code now computes the filter itself (M. Vicanek, "Matched second order digital
filters", 2016), within 0.6 dB of the analog one. A very quiet 18 kHz tone is now boosted
11 dB instead of turned down 2 dB (the paper has 17 dB). The cost: the sudden-tone
overshoot grew from 5.5 to 10 dB at 5 kHz and from 9 to 14.5 dB at 10 kHz. It lasts
under 0.1 ms. The tables above were measured with the new filter.

### The curve of one stage

A stage adds `G * v` to its input, where `v = input / (1 + g)` and `g` is set by a detector
that reads `v`. For `v` to follow the input and then level off at a threshold `t`, as the
paper describes (p. 103), `v = input / sqrt(1 + (input / t)^2)`, which fixes the law:

`g = 1 / sqrt(1 - (v / t)^2) - 1`

So `g` must rise ever faster as `v` nears `t`. The code uses a straight line instead.

Calculated on levels only (three high-frequency stages in series, no filters, no
modulation control), in dB added, next to the code as measured at 1 kHz:

| Level in | -70 | -60 | -50 | -40 | -30 | -20 | -10 | -5 | 0 |
|---|---|---|---|---|---|---|---|---|---|
| stage that levels off | 20 | 17 | 14 | 10 | 8 | 4 | 2 | 1 | 0 |
| straight line, `giV` 10 | 21 | 18 | 14 | 11 | 10 | 5 | 2 | 1 | 1 |
| the code, measured | 23 | 23 | 20 | 17 | 16 | 10 | 8 | 7 | 4 |

The straight line alone would already reach nearly nothing added at -5 dB. The extra
6 dB in the code comes from the parts left out of this calculation. Modulation control is
one: with `giM` 0 and `giV` 3 the code adds 2 dB at -5 dB. But modulation control is also
what keeps quiet sounds boosted next to loud ones.

### With noise as test signal

Single tones cannot show how the boost differs by pitch on real sound, so noise was used.
dB added per octave. Levels are total level relative to the reference level.

| Pink noise at | 63 | 250 | 1k | 4k | 16k Hz |
|---|---|---|---|---|---|
| -70 | 15 | 18 | 23 | 24 | 18 |
| -50 | 11 | 12 | 16 | 17 | 10 |
| -30 | 5 | 6 | 9 | 10 | 3 |
| -10 | 1 | 1 | 3 | 3 | -3 |
| 0 | -1 | 1 | 2 | 1 | -7 |

This follows the paper's idea well: full boost when quiet, about nothing added when loud.

With one loud octave on top of quiet pink noise (-60), the boost is lowest around the
loud octave, as it should be. But **the overshoot suppressors act all the time on noise**,
where the paper says they rarely operate (p. 106). With a loud octave at 1 kHz they add
distortion that lifts the other octaves by up to 31 dB, more than the full boost (with
`giCharge` 1000, which turns them off: up to 17 dB).

**Changed:** `giOver` (high frequency stages) is now 16 dB instead of 10, and `giSecond`
26 dB instead of 20. This departs from the paper's "about 10 dB". The low frequency
stages keep 10 (`giOverLF`), because at 16 a sudden 50 Hz tone went 6 dB too high for
21 ms. With the 1 kHz loud octave the other octaves now rise at most 24 dB instead of 31.
With a loud octave at 4 kHz the 16 kHz octave rises 12 dB with the loud octave at -10 and
13 dB at -30, which is the normal boost of quiet noise there.

### The 400 Hz output filter of the high frequency stages

It undoes the 400 Hz high-pass at the stage input, so it boosts low frequencies, and it
did so almost without limit near 0 Hz. Every change of gain left a small offset there,
which was blown up and took about 2 seconds to fade. A steady loud tone did not come out
clean. The boost is now limited (filter pole 0.999 instead of 0.99999).

| Everything that is not the tone, below the tone | 100 Hz | 1 kHz | 5 kHz |
|---|---|---|---|
| before, after 0.5 s | 24 dB | 18 dB | 8 dB |
| after the change, after 0.5 s | 41 dB | 37 dB | 26 dB (58 dB after 1 s) |

With a loud octave of noise the other octaves now rise at most 20 dB (before: 31). The
cost: a sudden loud 5 kHz tone goes 12 dB above its settled level for 15 ms, and the
difference from the paper's graphs grew from 3.3 to 3.7 dB on average. This replaces the
noise and overshoot figures above.

### What US 4,490,691 says about stages in series

This Dolby patent (C-type) gives numbers that the SR paper does not. Each stage has 8 dB
of gain and at most 2:1 compression. It starts at its threshold `T` and is finished at
`F = T + 8 * 2 / (2 - 1) = T + 16 dB`; below `T` and above `F` it does nothing that changes
with level. Its example: stages at -62, -46 and -30 dB, finished at -46, -30 and -14 dB.

The thresholds are counted from the input of the **whole series**. At its own input a
later stage's threshold is higher by the gain of the stages before it. The code applies
-30, -48 and -62 dB to each stage's own signals, which may be why its boost starts to drop
too early (an inference; the SR paper does not say where its thresholds are counted).

Tried on a copy, with the mid and low stages at -40 and -46: the full boost then stays up
to about -50 dB, but loud levels get more added, because the code's stages do not finish
16 dB above their thresholds. Both would have to change together.

### Working notes

What was tried later, how it was measured and an open fault (the code makes some low
frequency sound that is not in the input) are in [NOTES.md](NOTES.md).

## What is guessed or missing

**If you have any of this information, or an SR module, please open an issue.**

### What we are looking for

| Missing | What the code does now | Name in `sr-record.csd` |
|---|---|---|
| Type of the FETs that move the bands, the resistors around them, and how the control voltage moves the band | a straight-line FET law with guessed values 300 and 10 | `giG`, `giV` |
| Thresholds of the sliding bands | 20 dB (high) and 10 dB (low) below the fixed bands | `islidelimit` |
| Modulation control strengths, MC1 to MC8 | 0.2 for all | `giM` |
| Values of the two all-pass networks (paths MC1 and MC4, Fig. 8, p. 108) | left out | |
| Overshoot thresholds | 16 dB and 26 dB above the stage threshold (the paper says "about 10 dB" for the first) | `giOver`, `giSecond` |
| Charge time of the overshoot suppressors | 1 ms | `giCharge` |
| Exact boost of one stage (the paper says "somewhat over 8 dB") | 8.3 dB | `giStage` |
| Low-frequency overshoot suppressor: gain and pulse size | 10 and 1 | in `LowStage` |
| Low-frequency secondary suppressor: amplification and limit (the paper says it has both; the code has neither) | left out | |
| Overall level correction in the combiner (the paper says "about 1 dB", not which way) | left out | |
| Diodes that speed up the recovery of the controls (no values) | left out | |
| Antisaturation shelves: exact corners and depth | 7 kHz and 60 Hz, -6 dB | in `Record` |
| Smoothing times and 10 kHz weighting of each stage (they differ, says the paper) | one value for all stages | in `HighStage`, `LowStage` |

### What would help

1. **Measurements from a real SR encoder** (no need to open anything): a digital
   recording of what went in and what came out, with the level of the Dolby tone.
   The test tones in `sr-record-check.py` would be ideal.
2. **A schematic** of an SR module (Cat. 280, 300, 350 or 431) with component values.
3. **Sharp photos of both sides of an SR card**, where part numbers, resistor colours
   and capacitor markings can be read.

Please send your own measurements and photos, not copies of documents that are under
copyright. A link to the document is enough.

### How we found the rest

- **The paper** gives the block diagrams, the filter frequencies, most time constants
  and the three stage thresholds (-30, -48 and -62 dB).
- **The graphs in the paper** were read by eye and are used to check the result.
- **The patents** repeat the paper's numbers and describe the control circuits. US
  4,922,535 has their schematics, but without component values, and some of its times
  differ from the paper (8 ms against 15 ms, for example). The code follows the paper.
- **The B-type patent, US Re. 28,426,** shows a sliding band circuit with values. The
  sliding band formula in the code has the same response as that kind of circuit
  (checked numerically). SR's own values are not there.
- **The onsemi note** gives the general law of a FET used as a variable resistor.
- **Dolby's module and unit manuals** (from
  https://www.richardhess.com/manuals/Dolby/) show the SR module only as a closed box.
- We found no published SR module schematic with values. Two forum threads that may
  discuss it (GroupDIY, Gearspace) could not be read.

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
