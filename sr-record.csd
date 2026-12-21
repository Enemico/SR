<CsoundSynthesizer>
; Used to imitate the RECORDING half of Dolby SR block by block, with Csound's own filters.
; Run it through sr-record.sh. It is NOT a Dolby SR unit.
; Source: R. Dolby, "The Spectral Recording Process", JAES 35/3, 1987, figures 1 and 8 to 11.
; Each opcode is one box group of a figure. Numbers Dolby did not publish are guesses
; (marked "guess"). Missing: the two all-pass networks in figure 8.
; The goal is to add the SR sound to digital files, so there is no playback half here.
; Filters used: zdf_1pole (one pole), butterlp/butterhp (two poles), tone (smoothing),
; filter2 (undoes the 400 Hz high-pass).
<CsInstruments>
sr = 44100          ; default only: sr-record.sh sets the rate of the input file
ksmps = 1           ; 1 sample per block; sr-record.sh --fast changes this to 10
nchnls = 2
0dbfs = 1

giRef = ampdbfs(-20)         ; assumed tape reference level
giStage = ampdb(8.3) - 1     ; boost of one stage (guess)
giG = 300                    ; series resistance times full-on FET conductance (guess)
giV = 100                    ; control above threshold that turns the FET fully on (guess)
giM = 0.1                    ; strength of the modulation control signals (guess)
giOver = ampdb(10) - 1       ; overshoot threshold
giSecond = ampdb(20) - 1     ; secondary suppressor threshold (guess)
giCharge = 0.001             ; seconds a suppressor needs to charge its integrator (guess)
giSecGain = 10               ; low frequency secondary suppressor: amplification (guess)
giSecLimit = 10              ; same: limit, in stage thresholds (guess)
giOut = 1                    ; output level (sr-record.sh sets +8 dB, undoing its -8 dB on the input)
giLimit = 0                  ; 1 = limiter on the output (sr-record.sh --limit sets it)
giTrim = ampdb(-1)           ; wide band level correction in the combiner ("about 1 dB"; downwards is my reading)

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

; a suppressor charging an integrator through a diode: only upwards
opcode Diode, k, kk
  kint, kos xin
  xout kint + max(kos - kint, 0) * (1 - exp(-1 / (giCharge * kr)))
endop

; FET used as a variable resistor: conductance rises with control, stops at full on
opcode Conductance, k, k
  kx xin
  xout giG * min(max(kx, 0) / giV, 1)
endop

; ---- figure 8: modulation control ----
opcode ModulationControl, kkkkkkkk, aa
  ap2, as xin
  a1 zdf_1pole ap2, 3000, 1
  a1 = abs(a1)                              ; MC1
  at Smooth a1, 0.001
  a2 Smooth at, 0.001                       ; MC2
  at zdf_1pole ap2, 400
  at zdf_1pole at, 800
  a3 = abs(at)                              ; MC3
  at zdf_1pole ap2, 200
  a4 = abs(at)                              ; MC4
  at Smooth a4, 0.002
  a5 Smooth at, 0.002                       ; MC5
  at zdf_1pole ap2, 800, 1
  at zdf_1pole at, 1600, 1
  a6 = abs(at)                              ; MC6
  at Smooth a6, 0.002
  a7 Smooth at, 0.002                       ; MC7
  at zdf_1pole as, 5000, 1
  at = abs(at)
  at zdf_1pole at, 10610, 1                 ; differentiator, 15 microseconds
  at zdf_1pole at, 10610, 1                 ; second differentiator
  k8 init 0
  k8 = max(Peak(at), k8 * exp(-1 / (0.03 * kr)))     ; MC8, peak hold
  xout k(a1) * giM, k(a2) * giM, k(a3) * giM, k(a4) * giM, k(a5) * giM, k(a6) * giM, k(a7) * giM, k8 * giM
endop

; ---- figure 9: high frequency stage ----
opcode HighStage, a, akkkii
  ain, kmc1, kmc2, kmc3, ithr, iLLS xin
  ilim = giRef * ampdb(ithr)                ; fixed band threshold
  islim = ilim * ampdb(-20)                 ; sliding band threshold (guess)
  kcf init 0                                ; control voltages, from the previous sample
  kcs init 0

  ax zdf_1pole ain, 800, 1                  ; band defining filter
  ax zdf_1pole ax, 400, 1

  kGf Conductance kcf / ilim - 1
  kGs Conductance kcs / islim - 1
  kfc = min(400 * (1 + kGs), 0.5 * sr)

  aF = ax * (1 / (1 + kGf))                 ; fixed band
  az = ax - aF                              ; sliding band, stacked on the fixed band
  alow zdf_1pole az, kfc
  anode = aF + az - alow * (1 - 400 / kfc)
  ig = tan($M_PI * 400 / sr)
  aout filter2 anode, 2, 1, 1 + ig, (ig - 1) * 0.99999, -0.99999   ; undo the 400 Hz high-pass

  ; fixed band control: main and pass-band circuits, overshoot suppressor
  amain Smooth max(abs(aF) - a(kmc3), a(0)), 0.015
  a16 zdf_1pole aF, 1600, 1
  apass Smooth abs(a16), 0.015
  ksel = max(k(amain), k(apass))
  kosf = max(Peak(aF) - kmc3 - giOver * ilim, 0)
  kint = kcf + (ksel - kcf) * (1 - exp(-1 / (0.16 * kr)))
  kcf Diode kint, kosf

  ; sliding band control: output minus fixed band signals, 10 kHz weighting
  au = aout - a16 - aF * iLLS
  aw zdf_1pole au, 10000, 1
  ac1 Smooth max(abs(aw) - a(kmc1), a(0)), 0.005
  kosp = max(Peak(aw) - kmc2 - giOver * islim, 0)         ; primary suppressor
  koss = max(Peak(aF) - kmc3 - giSecond * ilim, 0)        ; secondary suppressor
  kint = kcs + (k(ac1) - kcs) * (1 - exp(-1 / (0.08 * kr)))
  kcs Diode kint, max(kosp, koss)

  xout aout * giStage
endop

; ---- figures 10 and 11: low frequency stage ----
opcode LowStage, a, akkkkki
  ain, kmc4, kmc5, kmc6, kmc7, kmc8, ithr xin
  ilim = giRef * ampdb(ithr)                ; fixed band threshold
  islim = ilim * ampdb(-10)                 ; sliding band threshold (guess)
  kcf init 0
  kcs init 0

  kGf Conductance kcf / ilim - 1
  kGs Conductance kcs / islim - 1
  kfc = max(1600 / (1 + kGs), 10)

  aF = ain * (1 / (1 + kGf))                ; fixed band
  az = ain - aF                             ; sliding band (acts downwards)
  alow zdf_1pole az, kfc
  anode = aF + az - (az - alow) * (1 - kfc / 1600)
  aout zdf_1pole anode, 800                 ; band defining filter comes last

  ; fixed band control: main and pass-band circuits
  aW zdf_1pole aF, 800
  aW zdf_1pole aW, 1600
  at2 zdf_1pole aW, 200, 1                  ; figure 11; figure 10 leaves this filter out
  amain Smooth max(abs(at2) - a(kmc6), a(0)), 0.015
  aW4 zdf_1pole aW, 400
  apass Smooth abs(aW4), 0.015
  ksel = max(k(amain), k(apass))

  ; overshoot suppressors
  at zdf_1pole aF, 200, 1
  kosf = max(Peak(at) - kmc7 - kmc8 - giOver * ilim, 0)               ; fixed, primary
  koss = min(max(Peak(at2) - kmc6 - giSecond * ilim, 0) * giSecGain, giSecLimit * ilim)   ; secondary: amplified, then limited
  at3 zdf_1pole anode, 200, 1
  koslide = max(Peak(at3) - kmc7 - kmc8 - kmc5 - giOver * islim, 0)   ; sliding, primary

  ; low frequency overshoot suppressor: a pulse at the start of a loud bass sound
  kq = min(max((Peak(aW4) - kmc6 - kcf) / ilim * 10, 0), 1)
  kpeak init 0
  kpeak = max(kq, kpeak * exp(-1 / (0.02 * kr)))       ; peak hold
  aslow Smooth a(kpeak), 0.02
  kpulse = max(kpeak - k(aslow), 0) * ilim / (0.02 * kr)

  kint = kcf + (ksel - kcf) * (1 - exp(-1 / (0.3 * kr)))
  kint Diode kint, max(kosf, koss)
  kcf = kint + kpulse

  ; sliding band control: output minus fixed band signal, 80 Hz weighting
  au = aout - aW4
  aw zdf_1pole au, 80
  ac1 Smooth max(abs(aw) - a(kmc4), a(0)), 0.0075
  kint = kcs + (k(ac1) - kcs) * (1 - exp(-1 / (0.15 * kr)))
  kint Diode kint, max(koslide, koss)
  kcs = kint + kpulse

  xout aout * giStage
endop

; ---- figure 1: the whole recording half ----
opcode Record, a, a
  ain xin
  ap2 init 0                                ; second stage adder, previous sample

  ; spectral skewing: two pole filters, turned into shelves of limited depth
  at butterlp ain, 12000
  as = at + (ain - at) * ampdb(-35)
  at butterhp as, 40
  as = at + (as - at) * ampdb(-25)

  k1, k2, k3, k4, k5, k6, k7, k8 ModulationControl ap2, as

  ah1 HighStage as, k1, k2, k3, -30, 0      ; high level stage
  al1 LowStage as, k4, k5, k6, k7, k8, -30
  a1 = as + ah1 + al1
  ah2 HighStage a1, k1, k2, k3, -48, 0      ; mid level stage
  al2 LowStage a1, k4, k5, k6, k7, k8, -48
  ap2 = a1 + ah2 + al2
  ah3 HighStage ap2, k1, k2, k3, -62, 1     ; low level stage, high frequencies only

  ; combiner with antisaturation shelves
  amain = a1 + ah2
  at zdf_1pole amain, 7000
  amain = at + (amain - at) * ampdb(-6)
  at zdf_1pole amain, 60
  amain = amain - at * (1 - ampdb(-6))
  xout (amain + al2 + ah3) * giTrim
endop

instr 1                                     ; p4 = stereo file at the file rate
  aL, aR diskin2 p4, 1
  aoutL Record aL
  aoutR Record aR
  aoutL = aoutL * giOut
  aoutR = aoutR * giOut
  if giLimit == 1 then                      ; not part of SR
    ; one detector for both channels, so the stereo image does not move
    adet max abs(aoutL), abs(aoutR)
    ; compress2: gate -90 (off), knee -1 -1 dB, ratio 1000, attack 0, release 50 ms, lookahead 5 ms (delays the sound)
    aoutL compress2 aoutL, adet, -90, -1, -1, 1000, 0, 0.05, 0.005
    aoutR compress2 aoutR, adet, -90, -1, -1, 1000, 0, 0.05, 0.005
  endif
  outs aoutL, aoutR
endin
</CsInstruments>
<CsScore>
</CsScore>
</CsoundSynthesizer>
