<CsoundSynthesizer>
; Used to imitate the RECORDING half of Dolby SR block by block, with Csound's own filters.
; Run it through sr-record.sh. It is NOT a Dolby SR unit.
; Source: R. Dolby, "The Spectral Recording Process", JAES 35/3, March 1987, pages 99-118.
; "Fig. 9, p. 109" in the comments means figure 9 on journal page 109.
;   Fig. 1, p. 101   whole process          Fig. 9, p. 109    high frequency stage
;   Fig. 3, p. 102   fixed + sliding band   Fig. 10, p. 111   low frequency stage, steady state
;   Fig. 8, p. 108   modulation control     Fig. 11, p. 113   low frequency stage, with transients
; Each opcode is one group of boxes of a figure. Numbers Dolby did not publish are guesses
; (marked "guess"). Missing: the two all-pass networks in figure 8.
; The goal is to add the SR sound to digital files, so there is no playback half here.
; Filters used: zdf_1pole (one pole), butterhp (two poles), tone (smoothing),
; filter2 (the 400 Hz high-pass undone, and the 12 kHz low-pass).
;
; How to read the names: a variable is a name for a value that the program keeps, for example
; "giM = 0.2" means that giM stands for 0.2 wherever it is used. The first letter says what kind of value:
;   i = a number set once, k = a number that changes with time, a = a sound (one value per sample).
;   gi = a number for the whole file (the settings below).
; "Fixed band" and "sliding band" are the two bands of figure 3. A "control" is the slowly
; changing number that a stage uses to decide how much to boost (the control voltage in the paper).
; "MC1" to "MC8" are the modulation control signals of figure 8 (kMC1 ... kMC8 here).
<CsInstruments>
sr = 44100          ; default only: sr-record.sh sets the rate of the input file
ksmps = 1           ; 1 sample per block; sr-record.sh --fast changes this to 10
nchnls = 2
0dbfs = 1

; ---- settings ----
giRef = ampdbfs(-14)         ; Dolby level = +4 dBu (0 VU); with EBU R68 (0 dBu = -18 dBFS) that is -14 dBFS
giStage = ampdb(8.3) - 1     ; boost of one stage (guess; p. 100: "somewhat over 8 dB")
giG = 300                    ; series resistance times full-on FET conductance (guess)
giV = 10                     ; control above threshold that turns the FET fully on (guess)
giM = 0.2                    ; strength of the modulation control signals (guess)
; p. 106 says "about 10 dB above". The high stages use 16: at 10 their suppressors acted on steady noise all
; the time (they compare single peaks with a smoothed control voltage)
giOver = ampdb(16) - 1       ; overshoot threshold, high frequency stages
giOverLF = ampdb(10) - 1     ; overshoot threshold, low frequency stages: at 16 a sudden 50 Hz tone got through
giSecond = ampdb(26) - 1     ; secondary suppressor threshold (guess)
giCharge = 0.001             ; seconds a suppressor needs to charge its integrator (guess)
giOut = 1                    ; output level (sr-record.sh sets it to undo any gain it puts on the input; now 0 dB)
; ---- limiter on each of the six signals that are added up (not in the paper) ----
giStageCeiling = -3          ; dBFS: one threshold for all six
giStageKnee = giStageCeiling - 20 * log10(giRef)   ; the same, in dB against the Dolby level, as StageLimit wants it
giLook = 0.001               ; lookahead in seconds; every limiter delays its signal by this
giLimRatio = 8
giLimAttack = 0.00002        ; 20 microseconds
giLimRelease = 0.15
giLimit = 1                  ; 1 = limiter on the output (default); sr-record.sh --no-limit sets it to 0

; ---- times in seconds (pp. 110-112) ----
giFixedFast = 0.015          ; fixed band control, first smoothing, both stage kinds
giHighFixedSlow = 0.16       ; high frequency stage, fixed band control, second smoothing
giHighSlideFast = 0.005      ; high frequency stage, sliding band control, first smoothing
giHighSlideSlow = 0.08       ; high frequency stage, sliding band control, second smoothing
giLowFixedSlow = 0.3         ; low frequency stage, fixed band control, second smoothing
giLowSlideFast = 0.0075      ; low frequency stage, sliding band control, first smoothing
giLowSlideSlow = 0.15        ; low frequency stage, sliding band control, second smoothing

; largest absolute value inside the block, so that no peak is missed
opcode Peak, k, a
  ain xin
  kmax max_k ain, 1, 1
  xout kmax
endop

; smoothing with time constant itime
opcode Smooth, a, ai
  ain, itime xin
  aout tone ain, 1 / (2 * $M_PI * itime)
  xout aout
endop

; moves kold towards ktarget with time constant itime (one step per block)
opcode Follow, k, kki
  kold, ktarget, itime xin
  xout kold + (ktarget - kold) * (1 - exp(-1 / (itime * kr)))
endop

; a suppressor charging an integrator through a diode: only upwards
opcode Diode, k, kk
  kcontrol, kovershoot xin
  xout kcontrol + max(kovershoot - kcontrol, 0) * (1 - exp(-1 / (giCharge * kr)))
endop

; FET used as a variable resistor: conductance rises with control, stops at full on
opcode Conductance, k, k
  kx xin
  xout giG * min(max(kx, 0) / giV, 1)
endop

; ---- Fig. 8, p. 108: modulation control (text pp. 107-108) ----
; ain = the sound after the second stage adder, askewed = the skewed input of the whole process
opcode ModulationControl, kkkkkkkk, aa
  ain, askewed xin

  ; MC1 and MC2: above 3 kHz
  aHigh3k zdf_1pole ain, 3000, 1
  aMC1 = abs(aHigh3k)
  aMC1Smooth Smooth aMC1, 0.001
  aMC2 Smooth aMC1Smooth, 0.001

  ; MC3: 400 Hz and 800 Hz low-pass
  aLow400 zdf_1pole ain, 400
  aLow800 zdf_1pole aLow400, 800
  aMC3 = abs(aLow800)

  ; MC4 and MC5: 200 Hz low-pass
  aLow200 zdf_1pole ain, 200
  aMC4 = abs(aLow200)
  aMC4Smooth Smooth aMC4, 0.002
  aMC5 Smooth aMC4Smooth, 0.002

  ; MC6 and MC7: above 800 Hz and 1600 Hz
  aHigh800 zdf_1pole ain, 800, 1
  aHigh1600 zdf_1pole aHigh800, 1600, 1
  aMC6 = abs(aHigh1600)
  aMC6Smooth Smooth aMC6, 0.002
  aMC7 Smooth aMC6Smooth, 0.002

  ; MC8: above 5 kHz, then two differentiators of 15 microseconds, then a 30 ms peak hold.
  ; The input is taken after the skewing (Fig. 1, p. 101)
  aHigh5k zdf_1pole askewed, 5000, 1
  aRectified = abs(aHigh5k)
  aDiff1 zdf_1pole aRectified, 10610, 1
  aDiff2 zdf_1pole aDiff1, 10610, 1
  kMC8 init 0
  kMC8 = max(Peak(aDiff2), kMC8 * exp(-1 / (0.03 * kr)))

  xout k(aMC1) * giM, k(aMC2) * giM, k(aMC3) * giM, k(aMC4) * giM, k(aMC5) * giM, k(aMC6) * giM, k(aMC7) * giM, kMC8 * giM
endop

; ---- Fig. 9, p. 109: high frequency stage (text pp. 108, 110-111) ----
; ilowlevel = 1 for the low level stage, ithreshold = stage threshold (p. 106: -30, -48, -62 dB)
opcode HighStage, a, akkkii
  ain, kMC1, kMC2, kMC3, ithreshold, ilowlevel xin
  ifixedlimit = giRef * ampdb(ithreshold)   ; fixed band threshold
  islidelimit = ifixedlimit * ampdb(-20)    ; sliding band threshold (guess)
  kFixedControl init 0                      ; the two controls, kept from the previous sample
  kSlideControl init 0

  ; 800 Hz and 400 Hz input filters (Fig. 9, p. 109)
  aHigh800 zdf_1pole ain, 800, 1
  ainput zdf_1pole aHigh800, 400, 1

  ; the two controls turn the two bands up and down
  kFixedConductance Conductance kFixedControl / ifixedlimit - 1
  kSlideConductance Conductance kSlideControl / islidelimit - 1
  kcorner = min(400 * (1 + kSlideConductance), 0.5 * sr)

  aFixedBand = ainput * (1 / (1 + kFixedConductance))   ; RVf (Fig. 9, p. 109)
  aSlideBand = ainput - aFixedBand          ; RVs, stacked on the fixed band (Fig. 3 and Eq. 1, p. 102)
  aSlideLow zdf_1pole aSlideBand, kcorner
  anode = aFixedBand + aSlideBand - aSlideLow * (1 - 400 / kcorner)
  ig = tan($M_PI * 400 / sr)
  aout filter2 anode, 2, 1, 1 + ig, (ig - 1) * 0.999, -0.999   ; 400 Hz output filter (Fig. 9, p. 109); 0.999 limits its boost near 0 Hz

  ; fixed band control: main and pass-band circuits (15 ms), maximum selector, 160 ms, suppressor (p. 110)
  aMain Smooth max(abs(aFixedBand) - a(kMC3), a(0)), giFixedFast
  aHigh1600 zdf_1pole aFixedBand, 1600, 1
  aPass Smooth abs(aHigh1600), giFixedFast
  kSelected = max(k(aMain), k(aPass))
  kOvershoot = max(Peak(aFixedBand) - kMC3 - giOver * ifixedlimit, 0)
  kNew Follow kFixedControl, kSelected, giHighFixedSlow
  kFixedControl Diode kNew, kOvershoot

  ; sliding band control: output minus fixed band signals, 10 kHz weighting, 5 ms then 80 ms (p. 110)
  ; the second subtraction is for the low level stage only ("LLS only" in Fig. 9, p. 109)
  aRest = aout - aHigh1600 - aFixedBand * ilowlevel
  aWeighted zdf_1pole aRest, 10000, 1
  aSlideMain Smooth max(abs(aWeighted) - a(kMC1), a(0)), giHighSlideFast
  kPrimary = max(Peak(aWeighted) - kMC2 - giOver * islidelimit, 0)               ; primary suppressor (pp. 110-111)
  kSecondary = max(Peak(aFixedBand) - kMC3 - giSecond * ifixedlimit, 0)          ; secondary suppressor (pp. 110-111)
  kNew Follow kSlideControl, k(aSlideMain), giHighSlideSlow
  kSlideControl Diode kNew, max(kPrimary, kSecondary)

  xout aout * giStage
endop

; ---- Figs. 10 and 11, pp. 111 and 113: low frequency stage (text pp. 111-112, 114) ----
opcode LowStage, a, akkkkki
  ain, kMC4, kMC5, kMC6, kMC7, kMC8, ithreshold xin
  ifixedlimit = giRef * ampdb(ithreshold)   ; fixed band threshold
  islidelimit = ifixedlimit * ampdb(-10)    ; sliding band threshold (guess)
  kFixedControl init 0                      ; the two controls, kept from the previous sample
  kSlideControl init 0

  kFixedConductance Conductance kFixedControl / ifixedlimit - 1
  kSlideConductance Conductance kSlideControl / islidelimit - 1
  kcorner = max(1600 / (1 + kSlideConductance), 10)

  aFixedBand = ain * (1 / (1 + kFixedConductance))
  aSlideBand = ain - aFixedBand             ; the sliding band acts downwards
  aSlideLow zdf_1pole aSlideBand, kcorner
  ; a simulated inductor (Fig. 10, p. 111)
  anode = aFixedBand + aSlideBand - (aSlideBand - aSlideLow) * (1 - kcorner / 1600)
  aout zdf_1pole anode, 800                 ; the 800 Hz filter comes last (p. 111)

  ; fixed band control: 800 Hz and 1.6 kHz weighting, main and pass-band circuits (15 ms), 300 ms (p. 112)
  aLow800 zdf_1pole aFixedBand, 800
  aWeighted zdf_1pole aLow800, 1600
  aHigh200 zdf_1pole aWeighted, 200, 1      ; Fig. 11, p. 113; Fig. 10 leaves this filter out (p. 114)
  aMain Smooth max(abs(aHigh200) - a(kMC6), a(0)), giFixedFast
  aLow400 zdf_1pole aWeighted, 400
  aPass Smooth abs(aLow400), giFixedFast
  kSelected = max(k(aMain), k(aPass))

  ; overshoot suppressors (Fig. 11, p. 113; text pp. 112 and 114)
  aFixedHigh200 zdf_1pole aFixedBand, 200, 1
  kFixedPrimary = max(Peak(aFixedHigh200) - kMC7 - kMC8 - giOverLF * ifixedlimit, 0)
  kSecondary = max(Peak(aHigh200) - kMC6 - giSecond * ifixedlimit, 0)
  anodeHigh200 zdf_1pole anode, 200, 1
  kSlidePrimary = max(Peak(anodeHigh200) - kMC7 - kMC8 - kMC5 - giOverLF * islidelimit, 0)

  ; low frequency overshoot suppressor: a pulse at the start of a loud bass sound
  ; (bottom of Fig. 11, p. 113; 20 ms, p. 114)
  kq = min(max((Peak(aLow400) - kMC6 - kFixedControl) / ifixedlimit * 10, 0), 1)
  kpeak init 0
  kpeak = max(kq, kpeak * exp(-1 / (0.02 * kr)))       ; peak hold
  aSlowPeak Smooth a(kpeak), 0.02
  kpulse = max(kpeak - k(aSlowPeak), 0) * ifixedlimit / (0.02 * kr)

  kNew Follow kFixedControl, kSelected, giLowFixedSlow
  kNew Diode kNew, max(kFixedPrimary, kSecondary)
  kFixedControl = kNew + kpulse

  ; sliding band control: output minus fixed band signal, 80 Hz weighting, 7.5 ms then 150 ms (p. 112)
  aRest = aout - aLow400
  aWeightedSlide zdf_1pole aRest, 80
  aSlideMain Smooth max(abs(aWeightedSlide) - a(kMC4), a(0)), giLowSlideFast
  kNew Follow kSlideControl, k(aSlideMain), giLowSlideSlow
  kNew Diode kNew, max(kSlidePrimary, kSecondary)
  kSlideControl = kNew + kpulse

  xout aout * giStage
endop

; ---- limiter, used on each of the six signals before they are added (not in the paper) ----
; iknee in dB against the Dolby level. compress2 acts 0.31 dB below the number it is given (its source adds a bias of 90,
; full scale is 90.31 dB), so the number is the threshold plus 0.31.
opcode StageLimit, a, ai
  ain, iknee xin
  ik = iknee + 20 * log10(giRef) + 0.31
  aout compress2 ain, abs(ain), -90, ik, ik, giLimRatio, giLimAttack, giLimRelease, giLook
  xout aout
endop

; ---- Fig. 1, p. 101: the whole recording half ----
opcode Record, a, a
  ain xin
  aPrevSum init 0                           ; second stage adder, previous sample

  ; spectral skewing: two pole filters, turned into shelves of limited depth (section 2.6, p. 106)
  ; 12 kHz low-pass. butterlp cuts 11 dB too much at 18 kHz at 44.1 kHz, so the coefficients are
  ; computed here (M. Vicanek, "Matched second order digital filters", 2016): within 0.6 dB of analog
  iw = 2 * $M_PI * 12000 / sr
  ia1 = -2 * exp(-iw * sqrt(0.5)) * cos(iw * sqrt(0.5))
  ia2 = exp(-2 * iw * sqrt(0.5))
  isq = sin(iw / 2) ^ 2
  iA0 = (1 + ia1 + ia2) ^ 2
  iA1 = (1 - ia1 + ia2) ^ 2
  iB1 = ((iA0 * (1 - isq) + iA1 * isq - 16 * ia2 * isq * (1 - isq)) * 0.5 - iA0 * (1 - isq)) / isq
  ib0 = (sqrt(iA0) + sqrt(max(iB1, 0))) / 2
  aLow12k filter2 ain, 2, 2, ib0, sqrt(iA0) - ib0, ia1, ia2
  aTopCut = aLow12k + (ain - aLow12k) * ampdb(-35)
  aHigh40 butterhp aTopCut, 40
  askewed = aHigh40 + (aTopCut - aHigh40) * ampdb(-25)

  aSkewedMC delay askewed, 2 * giLook      ; same time as aPrevSum, which is 2 lookaheads late
  kMC1, kMC2, kMC3, kMC4, kMC5, kMC6, kMC7, kMC8 ModulationControl aPrevSum, aSkewedMC

  ; three stage levels, high level first (thresholds p. 106). A high and a low stage work side by side.
  aHigh1 HighStage askewed, kMC1, kMC2, kMC3, -30, 0      ; high level stage
  aLow1 LowStage askewed, kMC4, kMC5, kMC6, kMC7, kMC8, -30
  aHigh1 StageLimit aHigh1, giStageKnee
  aLow1 StageLimit aLow1, giStageKnee
  aSkewedLate StageLimit askewed, giStageKnee             ; the main signal has the same limiter
  aSum1 = aSkewedLate + aHigh1 + aLow1                    ; each limiter delays by giLook, so from here on everything is one giLook later
  aHigh2 HighStage aSum1, kMC1, kMC2, kMC3, -48, 0        ; mid level stage
  aLow2 LowStage aSum1, kMC4, kMC5, kMC6, kMC7, kMC8, -48
  aHigh2 StageLimit aHigh2, giStageKnee
  aLow2 StageLimit aLow2, giStageKnee
  aSum1Late delay aSum1, giLook
  aPrevSum = aSum1Late + aHigh2 + aLow2
  aHigh3 HighStage aPrevSum, kMC1, kMC2, kMC3, -62, 1     ; low level stage, high frequencies only
  aHigh3 StageLimit aHigh3, giStageKnee

  ; stage signal combiner and antisaturation (Fig. 1, p. 101; section 2.7, p. 106)
  acombinedIn = aSum1Late + aHigh2
  acombined delay acombinedIn, giLook
  aLow2Late delay aLow2, giLook
  aLow7k zdf_1pole acombined, 7000
  acombined = aLow7k + (acombined - aLow7k) * ampdb(-6)
  aLow60 zdf_1pole acombined, 60
  acombined = acombined - aLow60 * (1 - ampdb(-6))
  xout acombined + aLow2Late + aHigh3
endop

; ---- limiter on the output, after the sum (not in the paper) ----
opcode MasterLimit, aa, aa
  aL, aR xin
  ; one detector for both channels, so the stereo image does not move
  adet max abs(aL), abs(aR)
  ; threshold -0.1 dBFS: compress2 acts 0.31 dB below the number it is given, so the number is -0.1 + 0.31 = 0.21
  ; ratio 100; attack and release are the same as in the six limiters
  ; before the sum (giLimAttack, giLimRelease); gate -90 (off), lookahead 5 ms (delays the sound)
  aL compress2 aL, adet, -90, 0.21, 0.21, 100, giLimAttack, giLimRelease, 0.005
  aR compress2 aR, adet, -90, 0.21, 0.21, 100, giLimAttack, giLimRelease, 0.005
  xout aL, aR
endop

instr 1                                     ; p4 = stereo file at the file rate
  aL, aR diskin2 p4, 1
  aoutL Record aL
  aoutR Record aR
  aoutL = aoutL * giOut
  aoutR = aoutR * giOut
  if giLimit == 1 then                      ; not part of SR
    aoutL, aoutR MasterLimit aoutL, aoutR
  endif
  outs aoutL, aoutR
endin
</CsInstruments>
<CsScore>
</CsScore>
</CsoundSynthesizer>
