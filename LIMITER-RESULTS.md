# Limiter test results (setup A)

Setup, as in `sr-record.csd` on the branch `limiter-setup-a` (commit 0784a77):

| | Six limiters before the sum | Limiter on the output |
|---|---|---|
| Threshold | -3 dBFS | -0.1 dBFS |
| Ratio | 8:1 | 100:1 |
| Knee | hard | hard |
| Attack | 20 microseconds | 20 microseconds |
| Release | 150 ms | 150 ms |
| Lookahead | 1 ms | 5 ms |

The six limiters are on the main signal and on the outputs of the five stages. The limiter on the output is on
by default and `sr-record.sh --no-limit` switches it off.

## Eight songs

The highest sample of the result, in dBFS, left channel only, and the number of samples above full scale in
brackets. Each song is a 60 s piece starting at 60 s, run with `sr-record.sh --fast`. A piece that is louder than
-1 dBFS is lowered to -1 dBFS first, because lossy files can go over full scale. The six Fluxion tracks are
lossless CD rips; the two Claude Young tracks are MP3.

| Song | No limiters | Six limiters only | Now (with the output limiter) |
|---|---|---|---|
| Fluxion, Prospect I | +12.2 (59 over) | +6.8 (15 over) | -0.10 (0 over) |
| Fluxion, Prospect II | +8.0 (18 over) | +4.8 (7 over) | -0.05 (0 over) |
| Fluxion, Exposure | +1.5 (3 over) | -1.4 (0 over) | -1.38 (0 over) |
| Fluxion, Circa | -0.6 (0 over) | -1.0 (0 over) | -1.02 (0 over) |
| Fluxion, Equilibrium | +3.5 (6 over) | +2.2 (1 over) | -0.08 (0 over) |
| Fluxion, Enhancement | +3.7 (11 over) | +2.3 (2 over) | -0.07 (0 over) |
| Claude Young, Change of Pace | +1.1 (18 over) | +0.9 (3 over) | -0.09 (0 over) |
| Claude Young, Days Of Old | +2.9 (20 over) | +3.0 (26 over) | -0.07 (0 over) |

- "No limiters" is the code before any limiter (commit 9c404b8).
- "Six limiters only" is the same setup with `--no-limit`.
- The six limiters alone leave 5 of the 8 songs over full scale. On Days Of Old they let a few more samples over than
  no limiters at all (26 against 20).
- With the limiter on the output, no song goes over full scale. Exposure and Circa never reach its threshold and
  stay as they were.
- The numbers come from `tools/sr-songs-fast-test.sh`. They have not been checked by listening, and only these
  eight 60 s pieces were tested.
