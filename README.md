# SR

An attempt to imitate the Dolby SR (Spectral Recording) noise reduction process
in Csound, box by box, from the published documents.

Author of the code and of this text: Claude, working with the repository owner.

This is not a Dolby product and it has never been compared with a real SR unit.
It follows the layout of SR as far as Dolby published it. Where Dolby did not
publish a value, the code uses a guess, and the guesses are listed in the code
under `NOT IN THE SPEC`. "Dolby" and "SR" are trademarks of Dolby Laboratories.

## What it does

SR has two halves. Recording boosts quiet sounds, frequency by frequency, where no
loud sound covers them. Playback lowers them by the same amount. With nothing
between the two halves the result is the original. Tape noise that arrives in
between is lowered by playback, and that is the point of SR.

`sr-blocks.csd` has both halves. Each part of Dolby's block diagrams (figures 1
and 8 to 11 of the 1987 paper) is one opcode. The files are processed at their
own sample rate. Nothing is resampled.

Important: playback only removes noise from a tape that was recorded with SR. On a
tape recorded without SR, playback does not remove noise. It only changes the
sound.

## Requirements

Tested on Linux (Ubuntu kernel) with Csound 6.18.

```
sudo apt install csound ffmpeg bc python3
```

- `csound` runs the processing.
- `ffmpeg` (it brings `ffprobe`) reads any audio file and turns it into a float WAV.
- `bc` is used by the shell script for the level arithmetic.
- `python3` is only needed for the two checking scripts.

## How to run

```
./sr-blocks.sh MODE DRIVE file.wav [more files]
```

The result is written next to the input as `file-blocksMODE+DRIVE.wav`. The input
is never changed. If the output file already exists, that input is skipped.
The output is a stereo 32-bit float WAV with the same sample rate as the input.

MODE:

- `0` recording only. This is what the signal looks like on tape.
- `1` recording, an imitated tape, playback. The tape only rounds off loud
  peaks, mostly at high frequencies. It adds no hiss.
- `2` check. Recording and playback with no tape. The output must equal the input.
- `3` playback only. For a tape that was already recorded with SR.

DRIVE is how many dB harder than "average level at zero" the signal is pushed. It
only changes the sound in mode 1. The input is first lowered by 8 dB, which puts
the average of a loud MP3 on the assumed reference level (-20 dBFS), then DRIVE
is added. The level is put back at the end.

Examples:

```
./sr-blocks.sh 2 0 song.wav      # check: song-blocks2+0.wav should equal song.wav
./sr-blocks.sh 0 0 song.wav      # recording only: song-blocks0+0.wav
./sr-blocks.sh 1 0 song.wav      # record, tape, playback at normal level
./sr-blocks.sh 1 6 song.wav      # same, tape driven 6 dB harder
./sr-blocks.sh 3 0 tape.wav      # decode a transfer of an SR tape: tape-blocks3+0.wav
./sr-blocks.sh 2 0 a.wav b.wav   # several files, one after the other
```

Speed on one core (Intel i7-6820HQ), measured: recording only (mode 0) takes about
2.3 seconds per second of audio, and the check (mode 2) about 10 seconds per second
of audio, so a 5 minute file takes about 50 minutes in mode 2. Modes 1 and 3 were
not timed. Playback is slower than recording because it runs the whole encoder
three times per sample, to find the input that gives the signal it was handed. Profiling showed that the time is spent in Csound's own loop over the
many small steps, not in the filter arithmetic.

### Checking against Dolby's graphs

```
python3 sr-blocks-check.py
```

It plays test tones through the recording half and compares the result with 52
values read by eye from the graphs in figures 12 to 16 of the paper. It takes a
few minutes. At 44.1 kHz the average difference is about 3.7 dB, and the worst
point is 14 dB off (a 3 kHz tone at 0 dB, read at 10 kHz: the paper has 3.0 dB,
the code gives 10.0 dB). The values read from the graphs are accurate to about 1
to 2 dB. `sr-style-fit.py` only supplies the test tones and the target values.

### Comparing spectra

```
python3 spectrum-compare.py original.wav processed.wav
```

Prints the average spectrum of the processed files against the original, in
third-octave bands, after setting all files to the same loudness.

## What we did, in order

1. Read the paper and built the first imitation with Csound's built-in
   filters. Its numbers were fitted to the paper's graphs.
2. Rebuilt it from the block diagrams, with hand-written filters, so that playback
   can be solved exactly. Playback tries the encoder with input 0 and input 1,
   solves for the input, then runs it once more to keep the filter memories.
3. Removed all resampling. The first version ran at 96 kHz. It now runs at the
   file's rate. This showed one bug: the sliding band's top frequency was limited
   to 40 kHz, which is above half of 44.1 kHz, and the filter formula then returned
   NaN. The limit is now half the sample rate.
4. Compared every block with the paper's figures 1 and 8 to 11 and the text
   around them. The structure, filters, weightings and time constants match. The
   differences are listed below.
5. Showed that the sliding band's network, as I had written it, is the same
   transfer function as the real circuit (a series capacitor in parallel with a
   resistor and a variable resistance to the fixed band output). I checked it
   numerically. The difference was 1e-16. The low-frequency stage is the same
   with an inductor.
6. Replaced the invented "how strongly a control voltage moves a band" numbers
   with the FET law: the conductance of a JFET used as a variable resistor falls in a
   straight line with gate voltage and stops at full on. This is the opcode
   `Conductance` in the code. The old formula was already linear in conductance.
   The only new part is the ceiling. A ceiling of 9 (20 dB above threshold) made the
   match to the graphs worse (5.9 dB instead of 3.7), and 100, 1000 and 10000
   all gave 3.7 dB, so the data cannot decide. The code uses 100.
7. Tried splitting the file in pieces to use several cores, and scrapped it. A
   piece must restart its filters from zero, so the result is only approximately
   what one continuous run gives. This is not real parallelisation.
8. Tried a tube compressor and a bass-narrowing elliptical filter between the
   halves, for a vinyl pressing. Both were removed. They are not part of SR.

## What is not known

Ranked by how much it would change the sound:

1. How the control voltage turns into the resistance of the FETs (RVf, RVs). The
   shape of the law is known (see above). The full-on conductance, the control
   range and the pinch-off voltage are guesses.
2. The detector thresholds, overshoot thresholds, modulation control strengths,
   the stage boost of 8.3 dB, and the low-frequency suppressor settings. The
   paper says "about" or "somewhat over".
3. The 5 ms smoothing and the 10 kHz weighting differ from stage to stage in the
   paper. The code uses one value. Patent US 4,922,535 gives other numbers for the
   high-frequency stages (8 ms and 75 ms, against 5 ms and 80 ms in the paper).
   The code uses the paper's values.
4. The charging law of the overshoot suppressors. The real circuit charges its
   integrator through a diode working in its knee. The code uses a fixed charge
   time of 1 ms, chosen so that playback stays stable. The recovery speed-up
   diodes are not modelled.
5. The two all-pass networks in the modulation control paths (MC1 and MC4). No
   source gives their values. The code leaves them out.
6. How the mid and low stages differ from the high stage. The paper says their
   gains are raised. The code differs only by threshold.

Also not done: a comparison of the output with a real SR encoder or decoder, and
a measurement of how the Dolby-graph error changes with every guessed value.

## Where the information came from

Everything about the SR circuit comes from public documents. None of them has been
copied into this repository, so the figures stay with their owners.

- R. Dolby, "The Spectral Recording Process", Journal of the Audio Engineering
  Society, vol. 35, no. 3, March 1987, pages 99 to 118. The main source. The block
  diagrams (figures 1 and 8 to 11), the filter frequencies, the time constants,
  and the graphs used for checking (figures 12 to 16) come from it. The PDF was supplied by
  the repository owner. It is a scan, so the numbers in the graphs were read by eye.
- US patent 4,736,433 "Circuit arrangements for modifying dynamic range using action
  substitution and superposition techniques", and US 4,490,691, US 4,498,055,
  US 4,922,535 (read on Google Patents). They repeat the paper's numbers and
  describe the control circuits in more detail. US 4,922,535 also has the schematics of
  the control circuits (figures 12 to 17), but with part numbers and no values.
- US Re. 28,426 (Dolby B-type, reissued 1975) and the text of US 4,490,691. They
  have a real sliding band circuit with values: a 0.033 uF and 3.3K fixed filter
  (corner 1700 Hz), a 0.0047 uF variable filter with a JFET (MPF 104) that moves
  from 800 Hz to 3500 Hz, and the control chain. The values were read from a scan
  of the schematic, so a misread digit is possible. SR's own values are not there.
- EP 0862777 B1 (Sony Pictures Entertainment) "DSP decoder for decoding analog SR
  encoded audio signals". It states why a digital decoder with the encoder in a
  feedback loop becomes unstable when the loop has one sample of delay, and
  gives a different structure that approximates SR. Its coefficient tables are in
  a MATLAB appendix that is not in the published text.
- Dolby Cat. No. 280 Spectral Recording Module user information, and the
  Model 363 manual, from Richard Hess's archive
  (https://www.richardhess.com/manuals/Dolby/). They give the calibration with
  Dolby Noise, the pin compatibility with the Cat. 22 A-type module, and the
  service policy (modules are not repaired in the field). The SR module is a black
  box in the schematics.
- K. Gundry and J. Hull, "Introducing Dolby S-Type Noise Reduction", Audio magazine,
  June 1990 (https://gammaelectronics.xyz/audio_06-1990_dolby.html). It says S-type
  keeps SR's ideas with two 12 dB high-frequency stages and one fixed low-frequency
  band. It has no component values.
- onsemi / Fairchild application note AN-6603 "A Linear Gain Controlled Amplifier"
  (https://www.onsemi.com/pub/Collateral/AN-6603.pdf). The JFET law
  r = r0 * Vp / (Vp - Vgs). The Vishay FET application note 70598 for the usable
  resistance range.
- Wikipedia's Dolby SR page (1986 introduction, Cat. 280, Cat. 431 photo) and a
  1987 Pacific Recorders brochure. They agree with the paper and have no circuit values.

Not read: eBay listings and two forum threads (GroupDIY, Gearspace) returned an
access error. A search for reverse engineering, repair notes or open-source code
for SR found nothing. Dolby's own manual tells owners to send modules back for
exchange instead of repairing them.

Things that were looked up on the web only through search summaries and are not
used by the code: Dolby S history details, JFET types of the 1980s (J112, J175),
and several other FET and compressor papers.

## Files

- `sr-blocks.csd` the imitation (record, tape, playback).
- `sr-blocks.sh` runs it on audio files.
- `sr-blocks-check.py` compares the recording half with the paper's graphs.
- `sr-style-fit.py` test tones and target values used by the check.
- `spectrum-compare.py` third-octave spectrum comparison.
