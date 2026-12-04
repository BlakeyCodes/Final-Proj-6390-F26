# CLAUDE.md

Context and action log for Claude Code sessions in this repo. Read this first
to retrace earlier work.

## Project

ECE 6390 (Satellite Communications) term project, Nov–Dec 2026. MATLAB model of a
**900 kg lunar orbiter** that points a body-fixed comms antenna at Earth.

Team direction (as of 2026-11-23, on `master`, not yet on this branch): the
project is a **Lunar GPS-style navigation constellation**. `orbitChooser.m`
designs 400 sats (4 inclinations x 10 planes x 10 sats, a = 1812 km, circular)
for >= 4 sats visible at 5 deg elevation. `consts.dt` and `math/` (`eltovec`,
`lla2MCI`, `kepler_sol`) were added. Branch `cjalvie-patch-1` has
`LinkBudget.m`: an L-band (L1/L2/L5) nav-signal budget from 100 km altitude to
a 0 dBi lunar-surface user, with -127 dBm minimum received power.
`bmarty/antenna_sims_personal` branched at 7040143 and is 4 commits behind
`master`.

| Path | What it does |
|---|---|
| `path_init.m` | Adds folders to the path and loads NAIF mice + kernels (`data/naif0012.tls`, `data/de440s.bsp`). The mice path is hard-coded to a Windows machine. |
| `load_consts.m` | `consts` struct: physical constants, PD gains `Kp`/`Kd`, s/c `m`, `area` (= m/5, a TODO), `Cr`. |
| `orbprop.m` | `ode45` Moon-centred J2000 propagator: two-body + lunar J2 + Earth/Sun 3rd body + SRP with a cylindrical eclipse. Input in km, km/s; **output `y` in m, m/s**. |
| `ADCS/ePoint.m` | Desired attitude: body `boresight_B` toward Earth, roll referenced to the orbit normal. |
| `ADCS/ePController.m` | PD attitude controller that returns a torque, the attitude-error rotation vector and the desired rate. |
| `ADCS/atSim.m` | Loops over the orbit. Estimates are faked as truth + `randn*0.01`. Boresight is `[0;1;0]`. |
| `thermals/thermSim.m` | Single-node equilibrium temperature: solar, lunar albedo, lunar IR, internal and radiated terms. |
| `plot/plotAll.m` | Lunar globe + orbit, Teq and Qnet plots. |
| `antenna/hgaSim.m` | One script: Earth-link HGA dish sized by diameter D (area -> gain), closed-form pattern, edge-of-coverage gain, D trade (see `antenna/README.md`). |

Conventions: one function per file (a driver script may end with local
functions, e.g. `antenna/hgaSim.m`), header block (`% name.m`, description,
author, `ECE 6390`, `November 2026`, `%% Inputs`, `%% Outputs`), camelCase
names. `.png/.tif/.mat/.bsp/.asv` are git-ignored.

Tooling: barna's Windows machine has MATLAB R2025a at
`C:\Program Files\MATLAB\R2025a\bin\matlab.exe`, and its default figure theme
is dark. Python is not installed. (The 2026-11-19 session used a different
machine with R2026a and only the Image Processing/Signal Processing toolboxes.)
Don't assume the Antenna, Stats or Aerospace toolboxes (`prctile`,
`patternCustom`, ...). mice was not installed on either machine. To test
SPICE-dependent code, put throw-away `cspice_spkezr` / `cspice_str2et` stubs in
a scratch dir (never in the repo).

Run headless: `matlab -batch "cd('antenna'); hgaSim"` (about 35 s, mostly startup).

## Known issues found in existing code (not fixed; owners should decide)

1. `ADCS/ePoint.m`: `rEarth` comes from SPICE in **km**, but `rSC` comes from
   `orbprop` in **m**. `rEarth - rSC` mixes units, so the Earth direction is
   wrong. Fix: `rEarth = earthPos(1:3)*1e3`.
2. `thermals/thermSim.m`: `cspice_spkezr('SUN', t(n), ...)` passes sim time,
   not `et0 + t(n)`. `Q_rad` is added instead of subtracted. The flux distance
   uses `norm(rSC)+Rm`, but rSC is already Moon-centred.
3. `ADCS/atSim.m`: `atEst = at_des + randn` is not orthonormal, and
   `omg_B_est` is a 3x3 matrix, so `tau_cmd` comes out 3x3.
4. `path_init.m` adds `power/` and `radiation/`, which don't exist yet (this
   only produces warnings). On this branch, `addpath('antenna')/usage` (a typo
   from bf259df) made `path_init` error before mice loaded. Fixed 2026-12-03.
5. `.gitignore` lists `.mat`, `.png`, ... without `*`, so those patterns only
   match files literally named `.mat` etc.

## Session log

### 2026-11-19: antenna radiation pattern (branch `bmarty/antenna_sims_personal`)
Request: describe the repo, then build a standard satellite dish radiation
pattern using all s/c variables, with code in `antenna/`, an `antenna/README.md`,
and this file.

Actions:
1. Read all files and the git history. The older `plot/plot_traj.m` and
   `atSim.m` in commit 8c0a004 hold the test trajectory/epoch reused in
   `antMain`.
2. Created `antenna/`: `antParams`, `dishPattern` (PO aperture integration,
   cos^q feed, blockage, spillover, Ruze), `antRefEnvelope` (S.672),
   `antOffBoresight`, `antEarthVisible`, `antPerformance`, `antSummary`,
   `antPlotPattern`, `antPlotPerformance`, `antMain`, `antSelfTest`, `README.md`.
3. Edited `path_init.m`: added `addpath('antenna')`. This is the only change
   outside `antenna/`.
4. Verified: `antSelfTest` passes all checks (Airy limit, power conservation
   0.9986, budget consistency, geometry). The full `antMain` ran with SPICE
   stubs: 24 h, 24,621 samples, ~8 s.
5. Default design: X-band 8.475 GHz, D = 1 m, f/D = 0.4, −11 dB taper.
   Result: 37.7 dBi, HPBW 2.33°, SLL −22.8 dB.
6. Nothing committed.

Possible next steps: run with real mice; fix the ePoint unit bug and re-check
the pointing loss; trade dish size/frequency (`antParams` name/value
overrides); add a Ka-band or S-band case; add a full link budget with data rate
and Eb/N0.
(Superseded on 2026-12-03, see below. The 11 files are in commit 18439b4.)

### 2026-12-03: collapse antenna/ into one script
Request: the 11-file antenna package was too much; make it one script where
the dish diameter drives the area. Report spec questions back.

Actions:
1. Read the branch, `master` (constellation pivot, see Project) and
   `cjalvie-patch-1` (L-band `LinkBudget.m`).
2. Replaced `antenna/*.m` with `antenna/hgaSim.m`. Inputs block at the top
   (D, freq, taper, surface RMS, lumped efficiency, pointing error, Earth-Moon
   perigee). D -> A = pi D^2/4 -> G0 = eta 4 pi A / lambda^2. Closed-form
   parabolic-on-pedestal pattern (Bessel J1/J2). Edge of coverage = Earth
   angular radius at perigee + pointing. D sweep finds the D with the best EOC
   gain. No SPICE needed. Orbit/ADCS/thermal coupling dropped.
3. Rewrote `antenna/README.md`. Fixed the `path_init.m` typo. Added `antenna`
   and `thermals` to the root README folder list.
4. Verified (scratch script, not in repo): the closed form matches a numerical
   Hankel transform to 1e-9; the Airy and C = 0 limits are exact; power
   conservation 0.999. Default results: 37.80 dBi, HPBW 2.33 deg, SLL -22.6
   dB, EOC gain 34.95 dBi, best D 1.18 m. Figures checked in light and dark themes.
5. Nothing committed.

Open spec questions (asked of the user, answers pending): is the HGA the
Earth link or the L-band nav payload; frequency band; Earth-centre vs.
ground-station pointing; pointing-error budget; whether D should feed
`consts.area`/mass; whether the link budget lives here or in `LinkBudget.m`;
whether to merge `master` into this branch.
