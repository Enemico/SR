<CsoundSynthesizer>
; Used to imitate Dolby SR block by block: recording, imitated tape, playback.
; Run it through sr-blocks.sh.
;
; Sources: [P] R. Dolby, "The Spectral Recording Process", JAES 35/3, 1987
;          [T] US patent 4,736,433
; Each opcode below is one box of a figure in [P]. Frequencies and times are the
; published ones. Everything Dolby does not publish is in the list marked
; NOT IN THE SPEC. So this follows the layout of SR, but it is not a Dolby SR unit.
;
; Still missing: the two all-pass networks in figure 8 (no values are given).
;
; Why the filters are written by hand: playback has to try each sample twice from
; the same filter memories, so every memory is kept in the array gkMem.
<CsInstruments>
sr = 44100          ; default only: sr-blocks.sh sets the rate of the input file
ksmps = 1
nchnls = 2
0dbfs = 1

gkMem[] init 4000   ; all filter and detector memories
gkN init 0          ; next free memory while a pass is running
gkSave init 1       ; 1 = keep the new memories, 0 = only try

giRef = ampdbfs(-20)    ; assumed: tape reference level = -20 dBFS

; ================= NOT IN THE SPEC (guessed or adjusted) =================
giStage   = ampdb(8.3) - 1   ; boost of one stage ([P]: "somewhat over 8 dB")
giTrim    = 1                ; wide band level correction in the combiner
giThrHF   = ampdb(0)         ; detector level, high fixed band, against [P] threshold
giThrHS   = ampdb(-20)       ; same, high sliding band
giThrLF   = ampdb(0)         ; same, low fixed band
giThrLS   = ampdb(-10)       ; same, low sliding band
giGf      = 300              ; fixed band: series resistance times the full-on conductance of RVf (guess)
giVf      = 100              ; fixed band: control above its threshold that turns RVf fully on (guess, same as giVs)
giGs      = 300              ; sliding band: series resistance times the full-on conductance of RVs (guess)
giVs      = 100               ; sliding band: control above its threshold that turns RVs fully on, like the pinch-off
                             ; voltage V_P (guess: 100 = 40 dB above threshold; 9 gave a worse match to the [P] graphs, 3.7 dB error became 5.9)
giM1      = 0.1              ; strength of modulation control signals MC1 .. MC8
giM2      = 0.1
giM3      = 0.1
giM4      = 0.1
giM5      = 0.1
giM6      = 0.1
giM7      = 0.1
giM8      = 0.1
giOver    = ampdb(10) - 1    ; overshoot threshold ([P]: "about 10 dB above")
giSecond  = ampdb(20) - 1    ; secondary suppressor threshold ([P]: "higher")
giCharge  = 0.001            ; seconds a suppressor needs to charge its integrator
giLFgain  = 10               ; low frequency suppressor: amplification before limiting
giLFstep  = 1                ; low frequency suppressor: size of its pulse
giAsHFf   = 7000             ; antisaturation shelf, high: corner ([P]: above about 5 kHz)
giAsHFg   = ampdb(-6)        ; antisaturation shelf, high: gain
giAsLFf   = 60               ; antisaturation shelf, low: corner ([P]: below about 100 Hz)
giAsLFg   = ampdb(-6)        ; antisaturation shelf, low: gain

; ================= basic parts =================
; a suppressor charging an integrator through a diode: only upwards, and not instantly
opcode Diode, k, kk
  kint, kos xin
  ic = 1 - exp(-1 / (giCharge * sr))
  xout kint + max(kos - kint, 0) * ic
endop

; Variable resistance of a FET, as in the JFET law r = r0 * V_P / (V_P - V_GS): the conductance rises in a
; straight line with the control voltage and stops at full on (V_GS = 0). Input: control above its threshold,
; in units of the threshold, full-on conductance, control range for full on. Output: series resistance times
; the conductance of the variable resistor (0 = pinched off).
opcode Conductance, k, kii
  kx, iGfull, iVfull xin
  xout iGfull * min(max(kx, 0) / iVfull, 1)
endop

; (see also the parts below)
; one-pole low-pass, fixed frequency. High-pass = input minus this.
opcode LP, k, ki
  kx, ifc xin
  iG = tan($M_PI * ifc / sr) / (1 + tan($M_PI * ifc / sr))
  kn = gkN
  gkN = gkN + 1
  kv = (kx - gkMem[kn]) * iG
  ky = kv + gkMem[kn]
  if gkSave == 1 then
    gkMem[kn] = ky + kv
  endif
  xout ky
endop

opcode HP, k, ki
  kx, ifc xin
  klow LP kx, ifc
  xout kx - klow
endop

; one-pole low-pass whose frequency changes (for the sliding bands)
opcode LPv, k, kk
  kx, kfc xin
  kg = tan($M_PI * kfc / sr)
  kn = gkN
  gkN = gkN + 1
  kv = (kx - gkMem[kn]) * kg / (1 + kg)
  ky = kv + gkMem[kn]
  if gkSave == 1 then
    gkMem[kn] = ky + kv
  endif
  xout ky
endop

; undoes a one-pole high-pass ([P] figure 9, the "400 Hz" box after the sliding band)
opcode UndoHP, k, ki
  ky, ifc xin
  iG = tan($M_PI * ifc / sr) / (1 + tan($M_PI * ifc / sr))
  kn = gkN
  gkN = gkN + 1
  kx = ky / (1 - iG) + gkMem[kn]
  if gkSave == 1 then
    gkMem[kn] = (gkMem[kn] + 2 * iG * (kx - gkMem[kn])) * 0.99999
  endif
  xout kx
endop

; two-pole Butterworth low-pass
opcode LP2, k, ki
  kx, ifc xin
  ig = tan($M_PI * ifc / sr)
  ia1 = 1 / (1 + ig * (ig + sqrt(2)))
  kn = gkN
  gkN = gkN + 2
  ks1 = gkMem[kn]
  ks2 = gkMem[kn + 1]
  kv1 = ia1 * ks1 + ig * ia1 * (kx - ks2)
  kv2 = ks2 + ig * kv1
  if gkSave == 1 then
    gkMem[kn] = 2 * kv1 - ks1
    gkMem[kn + 1] = 2 * kv2 - ks2
  endif
  xout kv2
endop

; two-pole Butterworth high-pass
opcode HP2, k, ki
  kx, ifc xin
  ig = tan($M_PI * ifc / sr)
  ia1 = 1 / (1 + ig * (ig + sqrt(2)))
  kn = gkN
  gkN = gkN + 2
  ks1 = gkMem[kn]
  ks2 = gkMem[kn + 1]
  kv1 = ia1 * ks1 + ig * ia1 * (kx - ks2)
  kv2 = ks2 + ig * kv1
  if gkSave == 1 then
    gkMem[kn] = 2 * kv1 - ks1
    gkMem[kn + 1] = 2 * kv2 - ks2
  endif
  xout kx - sqrt(2) * kv1 - kv2
endop

; smoothing circuit (integrator) with time constant itime
opcode Smooth, k, ki
  kx, itime xin
  ic = 1 - exp(-1 / (itime * sr))
  kn = gkN
  gkN = gkN + 1
  ky = gkMem[kn] + (kx - gkMem[kn]) * ic
  if gkSave == 1 then
    gkMem[kn] = ky
  endif
  xout ky
endop

; peak hold that falls back with time constant itime
opcode Hold, k, ki
  kx, itime xin
  kn = gkN
  gkN = gkN + 1
  ky = max(kx, gkMem[kn] * exp(-1 / (itime * sr)))
  if gkSave == 1 then
    gkMem[kn] = ky
  endif
  xout ky
endop

; one number kept for the next sample: returns its memory place and old value
opcode Keep, kk, 0
  kn = gkN
  gkN = gkN + 1
  xout kn, gkMem[kn]
endop

opcode Store, 0, kk
  kn, kx xin
  if gkSave == 1 then
    gkMem[kn] = kx
  endif
endop

; ================= [P] figure 8: modulation control circuits =================
; kp2 = output of the second stage adder, ks = signal after spectral skewing
opcode ModulationControl, kkkkkkkk, kk
  kp2, ks xin
  ktmp HP kp2, 3000
  k1 = abs(ktmp)                       ; MC1
  ktmp Smooth k1, 0.001
  k2 Smooth ktmp, 0.001                ; MC2
  ktmp LP kp2, 400
  ktmp LP ktmp, 800
  k3 = abs(ktmp)                       ; MC3
  ktmp LP kp2, 200
  k4 = abs(ktmp)                       ; MC4
  ktmp Smooth k4, 0.002
  k5 Smooth ktmp, 0.002                ; MC5
  ktmp HP kp2, 800
  ktmp HP ktmp, 1600
  k6 = abs(ktmp)                       ; MC6
  ktmp Smooth k6, 0.002
  k7 Smooth ktmp, 0.002                ; MC7
  ktmp HP ks, 5000
  ktmp = abs(ktmp)
  ktmp HP ktmp, 10610                  ; differentiator, 15 microseconds
  ktmp HP ktmp, 10610                  ; second differentiator
  k8 Hold abs(ktmp), 0.03              ; MC8
  xout k1 * giM1, k2 * giM2, k3 * giM3, k4 * giM4, k5 * giM5, k6 * giM6, k7 * giM7, k8 * giM8
endop

; ================= [P] figure 9: high frequency stage =================
; ithr = stage threshold in dB (-30, -48, -62), iLLS = 1 for the low level stage
opcode HighStage, k, kkkkii
  kin, kmc1, kmc2, kmc3, ithr, iLLS xin
  ilim = giRef * ampdb(ithr) * giThrHF
  islim = giRef * ampdb(ithr) * giThrHS

  kx HP kin, 800                       ; band defining filter
  kx HP kx, 400

  knf, kcf Keep                        ; control voltages from the previous sample
  kns, kcs Keep
  kGf Conductance kcf / ilim - 1, giGf, giVf
  kgf = 1 / (1 + kGf)       ; variable resistor RVf
  kGs Conductance kcs / islim - 1, giGs, giVs
  kfc = min(400 * (1 + kGs), 0.5 * sr)   ; RVs (limited to half the sample rate, the highest frequency that exists)

  kF = kx * kgf                        ; fixed band output
  kz = kx - kF                         ; sliding band stacked on the fixed band
  klow LPv kz, kfc
  ; Circuit check (2026-12-21): series capacitor in parallel with a resistor, shunt variable resistance RVs
  ; referenced to the fixed band output (paper Fig. 9, same network as Re. 28,426 filter 22). Its response is a
  ; shelf with a fixed zero at 400 Hz and a pole at kfc: exactly the line below (difference 1e-16).
  knode = kF + kz - klow * (1 - 400 / kfc)
  kout UndoHP knode, 400

  ; fixed band: main control circuit and pass-band control circuit
  krect = abs(kF)
  kmain Smooth max(krect - kmc3, 0), 0.015
  k16 HP kF, 1600
  kpass Smooth abs(k16), 0.015
  ksel = max(kmain, kpass)             ; maximum selector
  kosf = max(krect - kmc3 - giOver * ilim, 0)           ; overshoot suppressor
  kint = kcf + (ksel - kcf) * (1 - exp(-1 / (0.16 * sr)))
  kint Diode kint, kosf                ; diode into the final integrator
  Store knf, kint

  ; sliding band: output minus fixed band signals, 10 kHz weighting
  ku = kout - k16 - kF * iLLS
  kw HP ku, 10000
  kw = abs(kw)
  kc1 Smooth max(kw - kmc1, 0), 0.005
  kosp = max(kw - kmc2 - giOver * islim, 0)             ; primary suppressor
  koss = max(krect - kmc3 - giSecond * ilim, 0)         ; secondary suppressor
  kint = kcs + (kc1 - kcs) * (1 - exp(-1 / (0.08 * sr)))
  kint Diode kint, max(kosp, koss)
  Store kns, kint

  xout kout * giStage
endop

; ================= [P] figures 10 and 11: low frequency stage =================
opcode LowStage, k, kkkkkki
  kin, kmc4, kmc5, kmc6, kmc7, kmc8, ithr xin
  ilim = giRef * ampdb(ithr) * giThrLF
  islim = giRef * ampdb(ithr) * giThrLS

  knf, kcf Keep
  kns, kcs Keep
  kGf Conductance kcf / ilim - 1, giGf, giVf
  kgf = 1 / (1 + kGf)
  kGs Conductance kcs / islim - 1, giGs, giVs
  kfc = max(1600 / (1 + kGs), 10)

  kF = kin * kgf                       ; fixed band
  kz = kin - kF                        ; sliding band (acts downwards)
  klow LPv kz, kfc
  ; Same check for the low stage (series inductor in parallel with a resistor, paper Fig. 10): shelf with a
  ; fixed zero at 1600 Hz and a pole at kfc, exactly the line below.
  knode = kF + kz - (kz - klow) * (1 - kfc / 1600)
  kout LP knode, 800                   ; band defining filter comes last

  ; fixed band control: main and pass-band circuits
  kW LP kF, 800
  kW LP kW, 1600
  kmain Smooth max(abs(kW) - kmc6, 0), 0.015
  kW4 LP kW, 400
  kpass Smooth abs(kW4), 0.015
  ksel = max(kmain, kpass)

  ; overshoot suppressors
  ktmp HP kF, 200
  kosf = max(abs(ktmp) - kmc7 - kmc8 - giOver * ilim, 0)       ; fixed, primary
  ktmp HP kW, 200
  koss = max(abs(ktmp) - kmc6 - giSecond * ilim, 0)            ; secondary
  ktmp HP knode, 200
  koslide = max(abs(ktmp) - kmc7 - kmc8 - kmc5 - giOver * islim, 0)  ; sliding, primary

  ; low frequency overshoot suppressor
  kq = (abs(kW4) - kmc6 - kcf) / ilim * giLFgain
  kq = min(max(kq, 0), 1)
  kpeak Hold kq, 0.02
  kslow Smooth kpeak, 0.02
  kpulse = max(kpeak - kslow, 0) * giLFstep * ilim / (0.02 * sr)

  kint = kcf + (ksel - kcf) * (1 - exp(-1 / (0.3 * sr)))
  kint Diode kint, max(kosf, koss)
  Store knf, kint + kpulse

  ; sliding band control: output minus fixed band signal, 80 Hz weighting
  ku = kout - kW4
  kw LP ku, 80
  kc1 Smooth max(abs(kw) - kmc4, 0), 0.0075
  kint = kcs + (kc1 - kcs) * (1 - exp(-1 / (0.15 * sr)))
  kint Diode kint, max(koslide, koss)
  Store kns, kint + kpulse

  xout kout * giStage
endop

; ================= [P] figure 1: the whole encoder, one sample =================
opcode Encoder, k, k
  kin xin
  ; spectral skewing: 12 kHz two-pole low-pass, shelf limited to 35 dB,
  ; then 40 Hz two-pole high-pass, shelf limited to 25 dB
  ktmp LP2 kin, 12000
  ks = ktmp + (kin - ktmp) * ampdb(-35)
  ktmp HP2 ks, 40
  ks = ktmp + (ks - ktmp) * ampdb(-25)

  knp, kp2old Keep                     ; second stage adder, previous sample
  km1, km2, km3, km4, km5, km6, km7, km8 ModulationControl kp2old, ks

  ; high level stage (-30 dB)
  kh1 HighStage ks, km1, km2, km3, -30, 0
  kl1 LowStage ks, km4, km5, km6, km7, km8, -30
  kp1 = ks + kh1 + kl1                 ; first stage adder

  ; mid level stage (-48 dB)
  kh2 HighStage kp1, km1, km2, km3, -48, 0
  kl2 LowStage kp1, km4, km5, km6, km7, km8, -48
  kp2 = kp1 + kh2 + kl2                ; second stage adder
  Store knp, kp2

  ; low level stage (-62 dB), high frequencies only
  kh3 HighStage kp2, km1, km2, km3, -62, 1

  ; stage signal combiner with antisaturation shelves
  kmain = kp1 + kh2
  ktmp LP kmain, giAsHFf
  kmain = ktmp + (kmain - ktmp) * giAsHFg
  ktmp LP kmain, giAsLFf
  kmain = kmain - ktmp * (1 - giAsLFg)
  xout (kmain + kl2 + kh3) * giTrim
endop

; ================= 1. RECORDING =================
opcode Record, k, ki
  kx, ibase xin
  gkN = ibase
  gkSave = 1
  ky Encoder kx
  xout ky
endop

; ================= 2. TAPE =================
; Soft overload, 3% distortion about 10 dB above reference (Ampex 456 spec sheet
; figure). Treble is boosted before and cut by the same amount after, so treble
; overloads first. No hiss, bass bump or speed wobble.
opcode TapeStage, k, ki
  kx, ibase xin
  gkN = ibase
  gkSave = 1
  im = 0.8                             ; extra treble: gain 1.8 at the top
  iG = tan($M_PI * 9000 / sr) / (1 + tan($M_PI * 9000 / sr))
  ktop = ampdbfs(-5.5)
  khigh HP kx, 9000
  kup = kx + im * khigh
  kclip = ktop * tanh(kup / ktop)
  knd, ks Keep                         ; exact inverse of the treble boost
  kdown = (kclip + im * (1 - iG) * ks) / (1 + im * (1 - iG))
  Store knd, ks + 2 * iG * (kdown - ks)
  xout kdown
endop

; ================= 3. PLAYBACK =================
; For one sample the encoder is "output = a * input + b". Try input 0 and input 1
; without saving, solve for the input, then run it once more and save.
opcode Playback, k, ki
  ky, ibase xin
  gkSave = 0
  gkN = ibase
  kb Encoder 0
  gkN = ibase
  k1 Encoder 1
  kx = (ky - kb) / (k1 - kb)
  gkSave = 1
  gkN = ibase
  kdone Encoder kx
  xout kx
endop

; p4 = stereo file at the file rate
; p5 = what to run: 0 recording only, 1 recording + tape + playback,
;      2 recording + playback (check: must give the input back)
;      3 playback only (for a tape that was already recorded with SR)
instr 1
  aL, aR diskin2 p4, 1
  kL downsamp aL
  kR downsamp aR
  imode = p5
  if imode == 3 then
    kyL = kL
    kyR = kR
  else
    kyL Record kL, 0
    kyR Record kR, 1000
  endif
  if imode == 1 then
    kyL TapeStage kyL, 3900
    kyR TapeStage kyR, 3950
  endif
  if imode != 0 then
    kyL Playback kyL, 2000
    kyR Playback kyR, 3000
  endif
  aoutL upsamp kyL
  aoutR upsamp kyR
  outs aoutL, aoutR
endin
</CsInstruments>
<CsScore>
</CsScore>
</CsoundSynthesizer>
