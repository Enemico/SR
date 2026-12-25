# Working notes

What has been tried, what was found and how. The measurements are on test signals in the
digital domain. None of them shows how close the code is to a real SR unit: for that the
same signal would be needed before and after a real unit.

Levels below are in dB relative to the reference level, Dolby level. The code takes it as
+4 dBu (0 VU), which is -14 dBFS with the European alignment of 0 dBu = -18 dBFS (EBU R68).
The paper gives no such level. All tables were measured with this level on 2026-12-22.
The sentences that tell how a number changed when the code was changed (the 12 kHz filter,
the 400 Hz filter) are a record of those steps and were not measured again.

## Goal

Do what the 1987 paper says the recording half does, following its block diagrams. Whether
it sounds better than SR, or than an earlier attempt, is not the measure.

The behaviour the parts have to give **together**:

- quiet sound gets the full boost
- loud sound is left almost as it is
- next to a loud sound the boost steps back only around it, and stays elsewhere
- the signal is changed as little and as rarely as possible

The parts depend on each other (the modulation control signals feed every stage), so
changing one value at a time tends to break one thing while mending another.

## Method

1. Measure with test tones, several at once or one quiet tone next to a loud one, and with
   white and pink noise. Single sine tones alone are misleading.
2. Run the code as a program that stays on and change its values while it runs
   (`tools/sr-live.py`).
3. To find where something comes from, switch off one part at a time.
4. Switch the quiet test tones off (`giProbe=0`) to see what else the code puts at those
   pitches. Without this, sound made by the code looks like boost.

Listening to many versions one after the other did not help: it was tiring, and loudness
differences decide what sounds better.

## An experiment: a stage built without circuit values

`tools/sr-stage-test.py` builds a stage from the numbers in US 4,490,691 (8 dB, at most 2:1,
finished 16 dB above its threshold), computing the gain directly instead of copying the
circuit. It is not part of `sr-record.csd`.

Found:

- One stage and three in series give the patent's curve exactly (24, 23, 18, 12, 8, 3, 0 dB
  added at -70 to -10).
- A level measure that rises slowly let sudden sounds through 5 dB too high for 265 ms;
  rising with 15 ms only, 23 ms.
- With the band split and moving filters: clean steady tones, sudden sounds 0 to 7 dB too
  high, loud pink noise +3 dB.
- It has **no modulation control**: each stage decides alone, the boosts add up, and it
  needed extra cuts to hold them down. That is the main thing wrong with it.
- On a song it was harsher than the version made with `sr-record.csd` (8 to 11 dB more at
  12-20 kHz). SR's recording half boosts quiet highs a lot; the playback half, which we do
  not have, takes that away again.

## Open fault: sound that is not in the input

With a loud 800 Hz tone and `giM` (strength of the modulation control) at 0.8 or more,
`sr-record.csd` produces sound at 50-400 Hz that the input does not have. Less of it is
there at the present 0.2. So `giM` cannot simply be turned up to keep more boost next to
loud sounds. Some low frequency readings taken earlier as boost were this sound.

| Tried | Result |
|---|---|
| One stage at a time not reacting | the -48 dB stage of the **low** band is the source |
| Bass pulse off | not the cause |
| 7.5 and 15 ms smoothing 4 times longer | not the cause alone |
| All-pass on MC4 (p. 107, missing in the code), 50-1600 Hz | no help |
| Sliding band control: 150 ms made 600 ms | **the sound nearly disappears**, boost at 200 and 400 Hz unchanged |

600 ms departs from p. 112, so it is a clue and not a fix: something feeds that control a
rougher signal than 150 ms can smooth.

Also seen: the control values of that stage swing 6 to 10 times a second on a steady tone.
The swing does not follow the tone's frequency. Its cause is unknown; the 300 ms time does
not set its speed in any consistent way.

Recorded (`giM` 0.8, loud 800 Hz tone, middle low stage): the bass pulse stays at 0, and the
primary suppressor only gives single spikes. The swing is in the detector part of the
sliding band control: that signal swings 64% at 7 Hz, the control itself 15%. Taking the
suppressors out of the stage (sliding band, fixed band or both) leaves the swing, and the
tone's side lines at 790 and 810 Hz (30 dB under the tone), as they were. The sound at
100-400 Hz (about 67 dB under the tone) got 5 to 17 dB lower in one run and did not go away.
Next: find what makes the detector swing (the 80 Hz weighted signal minus the MC4 signal,
both rectified sample by sample, is the first thing to look at).

## Tools

    python3 tools/sr-live.py start &        # keeps running; no sound comes out
    python3 tools/sr-live.py loud=800:0 giM=0.8 giProbe=0
    python3 tools/sr-live-swing.py 800
    python3 tools/sr-live.py stop
    python3 tools/sr-stage-test.py slide

They need Python 3, Csound and (for some modes) ffmpeg. `sr-live.py` plays silence through
PulseAudio so that it runs in real time.

## Measurements and experiments with the guessed numbers

Measured on 2026-12-22 with the code as it is. Moved here from the README.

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
| as it is | 2.5 | 20.1 | 20.5 | 13.0 |
| `giG` 100 / 1000 (now 300) | 3.6 / 2.1 | 20.7 / 19.2 | 20.5 / 20.7 | 14.2 / 13.3 |
| `giV` 3 / 30 (now 10) | 2.0 / 3.6 | 19.2 / 20.7 | 20.7 / 20.5 | 13.6 / 14.3 |
| `giM` 0.07 / 0.6 (now 0.2) | 1.4 / 3.8 | 18.8 / 21.2 | 20.5 / 19.6 | 10.8 / 16.9 |
| `giStage` 7 / 9 dB (now 8.3) | 1.8 / 3.2 | 17.4 / 21.1 | 21.5 / 20.1 | 10.5 / 14.7 |
| `giOver` 10 / 22 dB (now 16) | 2.5 / 2.5 | 19.8 / 20.2 | 20.4 / 20.5 | 13.0 / 12.6 |
| `giSecond` 20 / 32 dB (now 26) | 2.5 / 2.5 | 20.1 / 20.1 | 20.5 / 20.5 | 12.9 / 12.9 |
| `giCharge` 0.3 / 3 ms (old test; now `giChargeHF` 0.01 ms and `giChargeLF` 0.022 ms) | 2.5 / 2.5 | 20.1 / 20.1 | 20.5 / 20.4 | 13.1 / 13.7 |
| sliding threshold, high: -30 / -10 dB (now -20) | 1.6 / 3.5 | 18.8 / 21.1 | 20.8 / 20.5 | 11.1 / 14.6 |
| sliding threshold, low: -20 / 0 dB (now -10) | 2.5 / 2.9 | 20.1 / 20.1 | 20.6 / 20.5 | 12.5 / 14.4 |

Every setting that lowers the added level on loud sounds also lowers the boost on quiet
sounds or next to loud ones. **None changes the steepness of the curve**: the rise
stays between 19.5 and 21.5 dB. So tuning these numbers is not enough. The likely cause
is how the control circuits are built in the code; it has not been found yet.

The same settings were run on a whole song (no limiter). The table gives the level added,
in dB, in the quietest quarter and in the loudest quarter of the song, for bass (below
200 Hz), middle (200 Hz to 3 kHz) and treble (above 3 kHz).

| Setting | bass quiet | bass loud | middle quiet | middle loud | treble quiet | treble loud |
|---|---|---|---|---|---|---|
| as it is | 2.4 | -1.9 | 5.1 | 1.3 | 8.2 | 1.8 |
| `giG` 1000 | 2.4 | -2.5 | 4.8 | 1.0 | 8.0 | 1.3 |
| `giV` 30 | 2.9 | -0.3 | 5.5 | 1.8 | 8.5 | 2.6 |
| `giM` 0.03 | 0.8 | -2.2 | 3.8 | 1.3 | 6.3 | 1.2 |
| `giStage` 7 dB | 1.4 | -2.4 | 4.0 | 1.0 | 6.6 | 1.0 |
| sliding threshold, low, -20 dB | 2.2 | -2.2 | 5.1 | 1.3 | 8.2 | 1.8 |

These were measured on one 201 s track. The song agrees with the tones: the loudest
parts get 1.3 to 1.8 dB added in the middle and treble (bass is turned down 1.9 dB), and
the settings that reduce it also reduce the boost on quiet parts. The low sliding threshold
at -20 dB is the exception: 0.3 dB less on loud bass and 0.2 dB less on quiet bass. On tones
it costs 0.5 dB of boost next to loud sounds on average, so it was not used.

### Stronger limiting in each stage

A second round tried `giV` much lower than 100, which makes each stage limit more
strongly, together with a higher `giM`. **The code now uses `giV` 10 and `giM` 0.2.**

| Setting | loud | quiet | rise | near |
|---|---|---|---|---|
| `giV` 100, `giM` 0.1 | 4.3 | 21.1 | 20.9 | 13.6 |
| `giV` 10, `giM` 0.1 | 1.7 | 19.0 | 20.7 | 11.5 |
| `giV` 10, `giM` 0.2 (as it is) | 2.5 | 20.1 | 20.5 | 13.0 |

`giV` 10 with `giM` 0.2 adds much less on loud tones (2.5 against 4.3) and nearly keeps
the average boost next to loud tones (13.0 against 13.6). Its cost: a quiet 10 kHz tone
next to a loud 3 kHz tone gets 5 dB instead of 7. The rise hardly moves. Switching
modulation control off (`giM` 0) removes most of the boost next to loud tones (4.8
instead of 13.0), so that part is needed.

### Further tests, old values against new

On the whole song (same method as above) the new values are better on loud parts:

| Values | bass quiet | bass loud | middle quiet | middle loud | treble quiet | treble loud |
|---|---|---|---|---|---|---|
| old (`giV` 100, `giM` 0.1) | 3.3 | 1.3 | 5.8 | 2.5 | 8.6 | 3.4 |
| new (`giV` 10, `giM` 0.2) | 2.4 | -1.9 | 5.1 | 1.3 | 8.2 | 1.8 |

A tone that jumps from very quiet to loud goes above its settled level for a moment
(first 30 ms):

| Tone | 50 Hz | 100 Hz | 1 kHz | 5 kHz | 10 kHz |
|---|---|---|---|---|---|
| old values | +3.0 dB | +0.5 dB | +2.2 dB | +9.6 dB | +15.6 dB |
| new values | +5.2 dB | +1.8 dB | +1.4 dB | +11.8 dB | +15.4 dB |

**Sudden loud treble overshoots by up to 15 dB**, with the old and the new values. The
overshoot suppressors do not hold it back enough.

Silence stays silent. Full-scale noise and a full-scale square wave give no invalid
samples; their output reaches +17.5 and +20.2 dBFS with both sets of values.

### A limiter on the side path of each stage

The code has no limiter on the audio of the side path; the control only turns the gain
down. The paper (section 2.4) says that SR cannot use "simple overshoot suppression
diodes" on the audio as the older systems do, and works on the control signals instead.
As a test anyway, a waveshaper (`tanh`, which bends the waveform at once, with no control
signal or smoothing) was put on the output of each stage, with its ceiling at 0.5, 1, 2
or 4 times the stage threshold level times the stage boost. This is not the limiter of
the sources (a variable gain turned down by a smoothed, rectified control signal). The
repository was not changed.

| Ceiling | loud | quiet | rise | near | paper check, average / worst |
|---|---|---|---|---|---|
| none (as it is) | 2.5 | 20.1 | 20.5 | 13.0 | 3.3 / 9.6 dB |
| 0.5 | 0.1 | 14.7 | 21.4 | -1.6 | 10.1 / 24.3 dB |
| 1 | 0.2 | 16.1 | 20.9 | -2.0 | 9.3 / 25.1 dB |
| 2 | 0.5 | 17.5 | 20.4 | -0.4 | 8.3 / 27.2 dB |
| 4 | 1.0 | 18.8 | 20.3 | 0.9 | 7.4 / 25.0 dB |

A limiter on the whole stage output removes the loud excess, but it also removes the
boost of quiet tones next to a loud one (near falls from 13 to about 0) and of quiet
sounds, and the paper check gets much worse. The paper's limiting works inside each band,
under the control of that band, which is what the gain reduction in the code does. So a
waveshaper on the stage output is the wrong thing. The rise does not change.

A second test used Csound's `compress2` instead, with the numbers of US 3,846,719: the
limiter starts at -40 dB, is fully limited at -30 dB (relative to Dolby level, so -54 and
-44 dBFS), ratio 20:1, attack 1 ms, release 100 ms in the high stages and 300 ms in the low
stages, no lookahead. It is on the output of every stage. Measured in Csound; dB added:

| Tone | as it is | limiter | paper |
|---|---|---|---|
| 1 kHz at -60 | 23.1 | 23.3 | |
| 1 kHz at -20 | 9.9 | 3.4 | about 7.5 (600 Hz) |
| 1 kHz at 0 | 4.2 | 0.1 | about 1 (600 Hz) |
| 10 kHz at -60 | 16.2 | 11.8 | 23 |
| 10 kHz at 0 | -1.5 | -4.8 | |
| quiet 5 kHz next to 800 Hz at 0 | 14.6 | 0.8 | 16.5 |
| quiet 10 kHz next to 800 Hz at 0 | 18.1 | -2.4 | 18 |
| quiet 2 kHz next to 200 Hz at 0 | 22.0 | 2.2 | 18 |

The loud excess goes (1 kHz at 0 dB: 0.1 dB added), but so does the boost of quiet tones
next to a loud one, and the mid-level curve falls below the paper. Giving the low stages
a slower release changed nothing worth noting. The limiter sees the whole side path of the
stage, so a loud tone turns down the quiet tones in the same path.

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
one: with `giM` 0 and `giV` 3 the code adds 0.8 dB on average at -5 and 0 dB (2.5 as it is). But modulation control is also
what keeps quiet sounds boosted next to loud ones.

### With noise as test signal

Single tones cannot show how the boost differs by pitch on real sound, so noise was used.
dB added per octave. Levels are total level relative to the reference level.

| Pink noise at | 63 | 250 | 1k | 4k | 16k Hz |
|---|---|---|---|---|---|
| -70 | 15 | 18 | 23 | 24 | 18 |
| -50 | 11 | 14 | 17 | 18 | 11 |
| -30 | 8 | 9 | 11 | 12 | 5 |
| -10 | 3 | 2 | 5 | 7 | 0 |
| 0 | 0 | 1 | 2 | 2 | -5 |

This follows the paper's idea well: full boost when quiet, about nothing added when loud.

With one loud octave on top of quiet pink noise (-60), the boost is lowest around the
loud octave, as it should be. But **the overshoot suppressors act all the time on noise**,
where the paper says they rarely operate (p. 106). With a loud octave at 1 kHz they add
distortion that lifts the other octaves by up to 31 dB, more than the full boost (with
the old `giCharge` set to 1000, which turned them off: up to 17 dB; measured with the old
1 ms charge time, not repeated).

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
| after the change, after 0.5 s | 41 dB | 33 dB | 26 dB (58 dB after 1 s) |

With a loud octave of noise the other octaves now rise at most 22 dB (before: 31). The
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

## How close it is

```
python3 sr-record-check.py
```

It plays test tones and compares the boost with 52 values read by eye from Figs. 12-16
(pp. 114-116) of the paper (accurate to about 1 to 2 dB). The average difference is 3.3 dB,
half of the points are within 2.1 dB, and the worst point is 9.6 dB (a quiet 200 Hz tone
next to a loud 800 Hz tone: the paper boosts it by 6 dB, the code turns it down by 3.6 dB).

```
python3 spectrum-compare.py original.wav processed.wav
```

Prints how the average spectrum of a processed file differs from the original.

The same 52 values are checked in Csound only, one short run per point:
`sh tools/sr-check-in-csound.sh`. On 2026-12-25 it gave an average difference of 1.98 dB and
a worst point of 10.6 dB for `main`. Points next to a loud tone swing by 5 to 10 dB for very
small changes, so this check cannot judge small changes there.

## The Cat. 280 drawings (2026-12-25)

All four sheets of the Cat. 280 service drawings (Stanford, Ray Dolby papers) were read by
eye. The notes with all values are in `NOTES-sheet1-280A.md` to `NOTES-sheet4-280B.md`, kept
outside the repository because the drawings are copyrighted. Digits may be misread.

What the drawings show:

- Each stage has the same circuit shape; only some values differ. The three high frequency
  stages share one FET driver (20K, 160K, 160K, 20K, 4.7 V zener, 750K); the two low frequency
  stages share another (18K, 43K, 43K, 18K, 4.7 V zener). The two jumper resistors that set
  the FET law ("LAW 1", "LAW 2") are marked "adjusted on test", so there are no law numbers.
- The sliding band control is linear in level (65.8 and 22.5 mV for inputs 9.3 dB apart: a
  ratio of 2.92 for 2.92), with an idle offset of -14.4 mV. The code is linear too, without offset.
- The FET gate sits at about -2.4 V with a signal and -2.5 V without, so the law is steep.
- The low frequency overshoot suppressor decays with 47K x 470N = 22 ms (paper: about 20 ms).

Three values were put into the code one after the other (branch `stanford`), each run with the
52 point check (`main`: 1.98 average, 10.6 worst):

| Change | Average | Worst |
|---|---|---|
| High stages: sliding band weighting is a differentiator, not a 10 kHz high-pass | 2.53 | 16.7 |
| and low stages: weighting is a 78 Hz high-pass, not an 80 Hz low-pass | 2.35 | 9.6 |
| and high stages: first sliding smoothing 8.2, 4.3 and 3.3 ms, not 5 ms | 2.44 | 10.6 |
| and high stages: fixed band first smoothing 8.2 ms (82K x 100N), not 15 ms | 2.44 | 9.3 |
| and the low side of the spectral skewing is the drawing's network, not a 40 Hz high-pass with a -25 dB floor | 2.58 | 11.0 |
| and the LF suppressors listen after the stage's 800 Hz filter (sliding band tap, then the fixed band tap) | 2.29 then 2.33 | 8.8 then 13.5 |

Why: since the suppressor charge time went from 1 ms to 10 and 22 microseconds, a loud 3 kHz tone made the LF
suppressors act on every wave (the taps were before the 800 Hz filter) and took the boost off a 200 Hz probe
(13.7 before, 3.4 after the charge change, against 13.5 in the paper). With both taps after the 800 Hz filter the
row is 9.6 (3 kHz tone at 0 dB, 200 Hz probe) and the 1 kHz probe is 6.0 (paper 6.0). The row with a loud 200 Hz tone
and a 60 Hz probe swings (it was +11.0, then -1.0 with only the first tap moved, then +13.5), so that row is
not a measure of this change.

`giV` (control above threshold that turns the FET fully on), measured with the Csound check on the code above:
10 (now) 2.33 / 13.5; 3: 2.22 / 8.2; 30: 2.54 / 11.6. The rows of a loud 600 Hz tone alone (fig12), which are 2 to 4 dB
too high at high levels, move by less than 1 dB with it, so `giV` is not the cause. The differences are in the swinging rows
(60 Hz probe next to a loud 200 Hz tone: +8.2 / +13.5 / +11.6). Left at 10.

`giG` again, on the code above (800 Hz tone at 0 dB, first low stage; swing = how far the fixed control moves after 1 s):
300 (now): check 2.33 / 13.5, swing +-0.005; 600: 2.19 / 8.9, swing +-0.06; 1000: 2.03 / 6.3, swing +-0.08, the sliding
control swings by +-0.3; 3000: 3.17 / 31.7. With the suppressor taps after the 800 Hz filter the swing at 300 is much smaller
than before (+-0.04 earlier). The loud 600 Hz tone rows (fig12) do not change with `giG` either. Left at 300.

The skewing network (sheet 1, IC702A is only a follower) was worked out with `~/claude/scripts/sr-skewing-response.pl`:
the 12 kHz low-pass and its -35 dB floor are as in the code; the low side has two zeros at 10.6 Hz and two poles at 41.6 Hz
(-3.4 dB at 40 Hz, floor -23.7 dB). The old 40 Hz Butterworth with a floor was 3 dB off at 20 Hz and 15 dB off at 10 Hz.
Only the rows at 25 Hz and the rows with a 60 or 100 Hz probe next to a loud 200 Hz tone changed; the first got closer
(quiet 25 Hz: -2.1 to -0.4 dB), the others moved by 1 to 2 dB, in the swinging rows.

The low stages' fixed band first smoothing is 150K x 100N = 15 ms in the drawing, as in the
code. The second smoothings (160, 80, 300 and 150 ms) were not found as a simple R x C in the
drawings; the low stage fixed band has 1M6 x 220N = 350 ms near C222, not traced fully. They stay as in the paper.

Four to seven rows move by more than 3 dB with each change, both better and worse. They are
all quiet probes next to loud tones. The changes were kept because the drawings show them, not
because of the score. The rows that are far off (a 60 Hz probe next to a loud 200 Hz tone:
+12.6 against +2; a 200 Hz probe next to a loud 800 Hz tone: +12 against +6) were not fixed by
any of them. The most likely cause left is the FET law, for which there are no numbers.

The swinging of the controls (a loud 800 Hz tone: the fixed control moves by +-0.04 of its
threshold, about 10 Hz) depends on the steepness `giG` of the law:

| `giG` | Wobble | Check: average | Check: worst |
|---|---|---|---|
| 300 (now) | +-0.04 | 2.44 | 10.6 |
| 100 | +-0.025 | 2.72 | 8.7 |
| 30 | none | 3.76 | 23.8 |

A flatter law calms the control but makes the curve worse. `giG` and `giV` stay guesses.

## Behaviour compared with the paper's text

Measured with single tones on 2026-12-22. Levels are in dB relative to the reference
level, which is -14 dBFS. `sr-record.sh` does not change the input level.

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
| -50 | 13 | 20 | 14 |
| -40 | 11 | 17 | 11 |
| -30 | 9 | 16 | 7 |
| -20 | 7 | 10 | 5 |
| -10 | 3 | 8 | 1 |
| -5 | 2 | 7 | 0 |
| 0 | 1 | 4 | -2 |
| +10 | 0 | 1 | -2 |


## Peaks over full scale

Moved here from the README.

**Without `--limit` the output can go over full scale.** On the song tested (own peak -1.5
dB) the output peaks at -1.1 dB. On seven 30 s excerpts of a CD album (lossless, peaks
between 0.66 and 0.99 before), the output peak is higher than the input peak in every one,
by 1.2 to 9.9 dB. Three tracks go over full scale: 84 samples up to +9.8 dB, 82 samples up
to +5.4 dB, and 7 samples up to +0.9 dB; one more has a single sample at +0.1 dB. On seven
excerpts of lossy music with the peak lowered to -1 dB, five ended 0.8 to 3.2 dB below that
peak, one (Gaiser) had 3 samples up to +1.0 dB, and one (Entombed) a single sample at
+7.5 dB. A sudden full scale click, like a real 909 kick, reaches +12.4 dB for a few
milliseconds. The 32-bit float WAV keeps those peaks, so the file itself is not clipped.
It can clip when it is played, because a sound card cannot go above full scale, and it
will clip if it is converted to MP3 or 16-bit as it is. Lowering it by 4 dB is enough for
some music, but not for loud CD tracks (up to 10 dB) or single spikes:

```
ffplay -nodisp -autoexit -af volume=-4dB song-rec.wav     # to listen
ffmpeg -i song-rec.wav -af volume=-4dB song-rec.mp3       # to make a copy
```

With `--limit` only the loudest moments are changed, and the highest sample stayed below
0.97 (-0.3 dB) in every test (0.91 to 0.92 on the CD album), so it does not clip. Use it for a file that goes to 16-bit
or MP3.
