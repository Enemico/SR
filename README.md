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
| `--limit` | a limiter in Csound (`compress2`) on the output turns down the peaks above 0 dBFS (8:1, attack 20 microseconds, release 150 ms). Not part of SR |
| `--fast` | 10 samples per block, faster but sounds different (see below) |
| `--giM` | strength of the modulation control signals: 0.1, 0.2, 0.3, 0.4, 0.5 or 0.6. Default 0.2. Higher keeps more boost next to loud sounds, and makes more sound that is not in the input (`NOTES.md`) |

The code takes Dolby level, the reference level of SR, as +4 dBu (0 VU). With the
European alignment of 0 dBu = -18 dBFS (EBU R68) that is -14 dBFS in the file. The
input is not changed, so a file is processed as if its -14 dBFS level were Dolby level
(`giRef` in `sr-record.csd`). The paper does not give this level.

**Without `--limit` the output can go over full scale**, in short spikes at sudden loud
starts and more on loud music. The 32-bit float WAV keeps those peaks, so the file itself
is not clipped. It can clip when it is played, because a sound card cannot go above full
scale, and it will clip if it is converted to MP3 or 16-bit as it is. Lowering the file by
4 dB helps for some music, but not for every loud track or single spike:

```
ffplay -nodisp -autoexit -af volume=-4dB song-rec.wav     # to listen
ffmpeg -i song-rec.wav -af volume=-4dB song-rec.mp3       # to make a copy
```

With `--limit` only the loudest moments are changed, and nothing goes over full scale.
Use it for a file that goes to 16-bit or MP3.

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

The output is the sum of six signals (Fig. 1, p. 101): the main signal and the outputs of the
five stages. This is what each of them gets before and during the sum, as in `sr-record.csd`:

| # | Signal | Gain applied | Filters applied |
|---|---|---|---|
| 1 | Main signal | none, it goes in at its own level | Skewing: 12 kHz low-pass, so above 12 kHz it is -35 dB; high-pass of the Cat. 280 drawing (two poles at 41.6 Hz, two zeros at 10.6 Hz), so it is -3.4 dB at 40 Hz and -23.7 dB below 10 Hz. Then the combiner antisaturation: -6 dB above 7 kHz and -6 dB below 60 Hz. |
| 2 | High 1 (-30) | x1.60 (`giStage`) | Input: 800 Hz and 400 Hz high-pass. Then the fixed and sliding band network. Output: 400 Hz filter. Then the same antisaturation as the main signal. |
| 3 | Low 1 (-30) | x1.60 | Fixed and sliding band network, with a simulated inductor. Output: 800 Hz low-pass. Then the same antisaturation. |
| 4 | High 2 (-48) | x1.60 | Same filters as high 1. Then the same antisaturation. |
| 5 | Low 2 (-48) | x1.60 | Same filters as low 1. No antisaturation: it is added after the combiner filters. |
| 6 | High 3 (-62) | x1.60 | Same filters as high 1. No antisaturation. |

`giStage` is `ampdb(8.3) - 1`. The stage output is added to a signal that already contains
its band, so adding 1.60 times the band gives the boost of 8.3 dB in that band (the paper says
"somewhat over 8 dB"; the exact number is a guess). Stages 4 and 6 use the same circuits as stage 2; only the
threshold differs (-48 and -62 dB), and stage 6 has the low-level switch set. The corner of the
sliding band moves with the control signals.

By default it processes one sample at a time (`ksmps = 1`), because each control
voltage is used on the next sample. The filters are Csound opcodes: `zdf_1pole`, `butterlp`,
`butterhp`, `tone` and `filter2`. The two peak holds are one line of arithmetic each.

To check the code against the paper's graphs, and to see what it does to a file:

```
python3 sr-record-check.py                          # test tones against values read from Figs. 12-16
python3 spectrum-compare.py original.wav processed.wav   # how the average spectrum changed
```

## What we found out along the way

**The paper gives the shape, not the parts.** It has the block diagrams, the filter
frequencies, most time constants and the three stage levels. It does not give the
transistor type, the resistor values or how strong each control signal is. Those are
guesses, listed at the end.

**It sounds right, but it does not follow the paper's graphs closely.** In the paper a loud
sound gets almost no boost. In the code it still gets some, and the change from quiet to
loud is less steep than the graphs show. We tried each guessed number lower and higher,
one at a time. None of them made the change steeper: whatever took boost away from loud
sounds also took it away from quiet ones. So the cause is probably in how the control
circuits are built, not in one number.

**One stage alone is not enough.** A separate test with one stage, built from the numbers
in a Dolby patent, gave the patent's curve. But three stages without the modulation
control signals each decide alone, and their boosts add up. The modulation control is what
keeps quiet sounds boosted next to a loud one. Switching it off removes most of that.

**The overshoot suppressors acted all the time.** The paper says they rarely act. On noise
they did, and they made sound that was not in the input. Raising their thresholds above
the paper's "about 10 dB" stopped it. The low frequency stages keep the paper's value,
because a higher one let a sudden bass tone through too loud.

**Two filters needed a fix.** Csound's ready-made 12 kHz low-pass cuts too much of the top
end at 44.1 kHz, so the code computes that filter itself. The 400 Hz output filter of the
high stages boosted the lowest frequencies without limit, so a tiny offset grew and took
seconds to fade. Its boost is now limited.

**Where the stage levels are counted may matter.** The patent counts them from the input
of the whole series of stages. The code applies them to each stage's own input. This may
be why the boost starts to fall too early. The SR paper does not say.

**One problem is still open.** With a strong modulation control and a loud tone, the low
stages make some low frequency sound that is not in the input. It comes from a control
that swings six to ten times a second on a steady tone, and we do not know why. The default
strength (0.2) keeps it small, and a higher strength makes it larger as well as keeping
more boost. We do not know whether it can be heard.

**The first instant of a sudden loud sound is boosted too much.** A circuit cannot turn the
boost down before the loud sound has arrived. A real SR card would have the same limit,
and we do not know how large its overshoot is. In the code this shows as short spikes over
full scale (see `--limit` above).

**Listening.** A processed file has more detail and treble, as SR should give. A higher
`--giM` sounds more intense and can be too much. The playback half, which would take the
extra boost away again, is not built, so the result is bright on purpose. All measurements
and the open fault are in [NOTES.md](NOTES.md).

## What is guessed or missing

**If you have any of this information, or an SR module, please open an issue.**

### What we are looking for

| Missing | What the code does now | Name in `sr-record.csd` |
|---|---|---|
| Type of the FETs that move the bands, the resistors around them, and how the control voltage moves the band | a straight-line FET law with guessed values 300 and 10 | `giG`, `giV` |
| Level in the file that is Dolby level (the paper gives none) | +4 dBu, which is -14 dBFS (EBU R68) | `giRef` |
| Thresholds of the sliding bands | 20 dB (high) and 10 dB (low) below the fixed bands | `islidelimit` |
| Modulation control strengths, MC1 to MC8 | 0.2 for all | `giM` |
| Values of the two all-pass networks (paths MC1 and MC4, Fig. 8, p. 108) | left out | |
| Overshoot thresholds | 16 dB and 26 dB above the stage threshold (the paper says "about 10 dB" for the first) | `giOver`, `giSecond` |
| Exact boost of one stage (the paper says "somewhat over 8 dB") | 8.3 dB | `giStage` |
| Low-frequency overshoot suppressor: gain and pulse size | 10 and 1 | in `LowStage` |
| Low-frequency secondary suppressor: amplification and limit (the paper says it has both; the code has neither) | left out | |
| How sharply each stage limits its side path (the paper: "highly limited" above a low threshold, then allowed to rise to a fraction of the main path; section 2.4 says SR cannot use the simple audio diode limiters of the older systems and works on the control signals instead) | the gain reduction by the control, with a straight-line FET law; no limiter on the audio, as in the paper. The first samples of a sudden loud sound still pass at full boost | `Conductance` |
| Overall level correction in the combiner (the paper says "about 1 dB", not which way) | left out | |
| Diodes that speed up the recovery of the controls (no values) | left out | |
| Antisaturation shelves: exact corners and depth | 7 kHz and 60 Hz, -6 dB (the Cat. 280A drawing has a passive network with corners at about 340 Hz and 3.4 kHz, but one of its resistors is "adjusted on test" and the loads are on other boards, so the depth cannot be worked out; code left as it is) | in `Record` |
| Smoothing times and weighting filters of each stage's control circuits (they differ, says the paper) | taken from the Cat. 280 drawings for the sliding band control (weighting filter, first smoothing time) and the first smoothing of the fixed band control; the second smoothing times are from the paper, not found in the drawings as a single R x C | in `HighStage`, `LowStage` |

### What would help

1. **Measurements from a real SR encoder** (no need to open anything): a digital
   recording of what went in and what came out, with the level of the Dolby tone.
   The test tones in `sr-record-check.py` would be ideal.
2. **The FET law of an SR module** (Cat. 280, 300, 350 or 431): the FET type's numbers and
   the values of the resistors that are "adjusted on test" in the Cat. 280 drawings (they
   set the law). The rest of the schematic is known from the Cat. 280 drawings.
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
- **What US 4,922,535 says about sudden loud sounds** (read: the background, the summary
  and the sentences with numbers on overshoot suppression, not the whole text;
  https://patents.google.com/patent/US4922535A/en):
  - The older A-type system clips the side paths as a back-up. With modulation control the
    side path has no predictable maximum, so a clipping level that stays fixed "would not
    be operable". This is why SR has no limiter on the audio, as the paper says in
    section 2.4.
  - Instead a raw rectified signal from the output of the stage's variable gain element
    charges the last smoothing capacitor directly. This path has "substantially a zero
    attack and decay time constant". In the patent's example (a jump from -30 to -10 dB)
    the overshoot lasts about 10 microseconds, "essentially ultrasonic". Our suppressors
    charge in 10 microseconds (high frequency stages) and 22 microseconds (low frequency
    stages). We have not measured how long a sudden sound overshoots with these values.
  - The overshoot suppressors start about 10 dB above the steady thresholds, phased in
    gradually. Our code uses 16 dB and 26 dB (`giOver`, `giSecond`), raised from 10 and 20
    because they acted too often on noise.
  - For the low frequency stages, a transient detector (3 kHz high-pass, rectifier, two
    differentiators of about 15 microseconds, 30 ms peak hold) opposes the low frequency
    suppressor.
- **The Cat. 280 service drawings** (Ray Dolby papers, Stanford; four sheets, all read by
  eye on 2026-12-25; the drawings are copyrighted and are not in this repository) give the
  real component values of the interface board and of the five stage cards. Taken from them:
  - the sliding band control weighting of the three high frequency stages is a differentiator
    (3N3 in front of the amplifier, 51K in its feedback: gain 1 at 946 Hz, rising 6 dB per
    octave), not a 10 kHz high-pass;
  - the one of the low frequency stages is a high-pass at 78 Hz (100N in front, 620K with 3N3
    in the feedback), not an 80 Hz low-pass;
  - the first smoothing of the high frequency sliding band control is 8.2, 4.3 and 3.3 ms in
    the -30, -48 and -62 dB stages (the paper: "about 5 ms"); the low frequency stages have
    7.5 ms, as in the code.

  They do not give the FET law: the jumper resistors that set it are marked "adjusted on test".
  The drivers do show a 4.7 V zener clamp, and the gate stays near -2.4 to -2.5 V over the
  whole test range, so the real law is steep near the threshold. The notes are in `NOTES.md`.
- **The B-type patent, US Re. 28,426,** shows a sliding band circuit with values. The
  sliding band formula in the code has the same response as that kind of circuit
  (checked numerically). SR's own values are not there.
- **The 1971 patent, US 3,631,365** (R. Dolby, "Signal compressors and expanders"), shows
  the same idea of a fixed band and a variable filter moved by a FET, with component
  values (a fixed filter at 1,700 Hz, a variable one from 800 to 3,500 Hz). It is not SR,
  and the code does not copy it.
- **The patents printed on the shield of a real SR card** (Cat. No. 431, photo on
  Wikimedia Commons) are a list of where to look: US 3,846,719, 4,490,691, 4,498,055 and
  4,498,060, and UK 2,079,112, 2,079,113 and 2,079,114. We read the four we had not read:
  - **US 3,846,719** (1974) is the first compressor and expander of this family, mostly
    for video, with an audio version. Each noise reduction path ends in a limiter, and
    the control is smoothed with diodes that give a fast attack and an unchanged decay.
    A second, fast clipping limiter catches a sudden loud sound before the slow control
    has reacted; there it acts on the audio, not on the control as in our code. Its
    sliding band starts near 2 kHz, with a control time of about 100 ms for the high
    band and a few tenths of a second for the low band. These are 1974 values and may
    differ from SR.
  - **US 4,498,060 and GB 2,079,112** are about stages in series. They use the same
    rule as US 4,490,691 for staggering the thresholds (8 dB per stage, at most 2:1).
    They also describe cross-coupling the stages, which our code does not do. GB
    2,079,112 says its 0 dB is "a nominal maximum or reference level", with 10 to 20 dB
    of headroom above it. That does not settle what "Dolby level" is in a file.
  - **GB 2,079,114** is the antisaturation patent: a gentle roll-off of 3 to 6 dB per
    octave in the main path, which can reach down to 2 to 3 kHz, so quiet sounds keep
    their noise reduction. Our shelves (7 kHz and 60 Hz) are guesses; the high one
    starts above the 2 to 3 kHz that the patent allows.
  - **GB 2,079,113** is the spectral skewing patent: a sharp 18 dB per octave low-pass
    with a corner near 10 kHz. Our code uses 12 kHz.

  None of them gives the type of the FETs or the values of the all-pass networks.
- **The photos of the card** (the shield removed, and a hand-wired prototype) show op-amps
  marked LF442 and RC4532, and board labels for plus and minus 9 volts. The transistors,
  including the likely FETs, are in plastic cases whose markings cannot be read.
- **The manual of the Model 363 unit** describes calibration. Dolby level is a level
  inside the unit; Dolby noise (pink noise with a 20 ms gap every 2 seconds) is recorded
  15 dB below it; and "Auto Compare" lets you hear a level error between the tape and
  the unit's own noise. It gives no flux or digital level for Dolby level.
- **The onsemi note** gives the general law of a FET used as a variable resistor.
- **The Csound manual** was used to check every opcode in `sr-record.csd`: its name, its
  arguments and what it does. The code is tested with Csound 6.18; the manual we read is
  the Csound 7 source.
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
- US patent 3,631,365, R. Dolby, "Signal compressors and expanders", filed 20 October
  1969, granted 28 December 1971, for the variable filter with a FET.
- US patents 3,846,719 and 4,498,060, and UK patent applications GB 2,079,112, 2,079,113
  and 2,079,114, all printed on the shield of an SR card.
- Photos of an SR card, "Dolby SR card for multrack" and "... without shield", Wikimedia
  Commons, CC BY-SA 4.0, taken by Maxxim123.
- Dolby Model 363 user's manual, from https://www.richardhess.com/manuals/Dolby/
- onsemi application note AN-6603, for how a FET behaves as a variable resistor.
- The Csound manual, https://github.com/csound/manual (source of the Csound 7 manual).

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
| US 3,846,719 | noise reduction systems (first compressor and expander) | 1973 | 1974 | yes, no date noted |
| US 4,498,060 | series bi-linear circuits, cross-coupling | 1981 | 1985 | yes, no date noted |

The three UK documents GB 2,079,112 to 2,079,114 (first filed in the US in 1980) are
published applications, marked as expired by Google Patents, checked on 2026-12-22.

These are the US patents used as sources here. This is not a search of every patent on
SR or of patents in other countries, and it is not legal advice. An expired patent
does not free the trademarks ("Dolby", "SR") or the copyright of the paper.

## License

GNU General Public License, version 3 or later (GPL-3.0-or-later). The full text is in
`LICENSE`.
