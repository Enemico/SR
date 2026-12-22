# Working notes

What has been tried, what was found and how. The measurements are on test signals in the
digital domain. None of them shows how close the code is to a real SR unit: for that the
same signal would be needed before and after a real unit.

Levels below are in dB relative to the assumed reference level (-20 dBFS inside Csound).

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
