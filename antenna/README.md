# antenna/ — High-Gain Antenna (HGA)

`hgaSim.m` is one script that sizes the orbiter's Earth-pointing dish, plots
its radiation pattern, and sweeps the dish diameter. It needs only
`load_consts.m`, not SPICE/mice.

```matlab
cd antenna
hgaSim          % edit the Inputs block at the top, then run
```

## What it does

The **dish diameter `D`** is the design variable. It sets the aperture area,
and the area sets the gain:

| Quantity | Formula |
|---|---|
| Aperture area | A = πD²/4 |
| Peak gain | G₀ = η · 4πA/λ² |
| Aperture efficiency | η = η_taper · η_Ruze · η_other |
| Taper efficiency | (C + (1−C)/2)² / (C² + C(1−C) + (1−C)²/3) |
| Ruze (surface) | exp(−(4πε/λ)²) |
| Pattern | G(θ) = G₀ · F(u)² · ((1+cos θ)/2)², u = (πD/λ) sin θ |
| Pattern shape | F(u) = [C·2J₁(u)/u + (1−C)/2 · 8J₂(u)/u²] / [C + (1−C)/2] |

The aperture illumination is the textbook *parabolic-on-a-pedestal* taper,
E(r) = C + (1−C)(1−r²), where C is the field at the rim (the edge taper). This
gives the closed-form pattern above, so no numerical integration is needed.
HPBW, first null and first sidelobe are solved directly from F(u).

**Edge of coverage (EOC).** `ADCS/ePoint.m` points the boresight at Earth's
centre, so a ground station can be anywhere on the Earth disk. The worst case is
Earth's angular radius (at lunar perigee) plus the ADCS pointing error. **The
gain at the EOC is the antenna number the link budget should use.**

**Diameter trade.** A bigger dish has more peak gain but a narrower beam, so
the EOC gain peaks at one diameter. The script finds it (`Dopt_m`) and prints a
table of A, G₀, HPBW and G_EOC versus D.

## Inputs (top of `hgaSim.m`)

| Variable | Default | Meaning |
|---|---|---|
| `D` | 1.0 m | Dish diameter |
| `freq` | 8.475 GHz | Downlink frequency (X-band, 8450–8500 MHz lunar space research) |
| `taper_dB` | −11 dB | Rim field relative to the aperture centre |
| `surfRMS` | 0.25 mm | Reflector RMS surface error (Ruze) |
| `etaOther` | 0.85 | Spillover × feed blockage × ohmic × mismatch, lumped |
| `point_deg` | 0.10° | ADCS pointing error, 3σ |
| `rEMmin`, `rOrbit` | 356,400 km, 1937.3 km | Closest Earth–Moon distance and the s/c orbit radius |
| `Dsweep` | 0.2–3 m | Diameters for the trade |

## Outputs

* A printed summary and a trade table.
* Figure 1: the pattern cut over ±90°, plus a main-beam zoom with the Earth disk
  and EOC.
* Figure 2: peak and EOC gain vs. D, and HPBW vs. D.
* Workspace variables: `A_m2`, `G0_dBi`, `HPBW_deg`, `thEOC_deg`, `Geoc_dBi`,
  `Dopt_m`, `th_deg`, `G_dBi`.

## Default results

| Metric | Value |
|---|---|
| Aperture area | 0.785 m² (D/λ = 28.3) |
| Efficiency | 0.905 × 0.992 × 0.85 = 0.763 (−1.17 dB) |
| Peak gain | 37.80 dBi |
| HPBW / first-null BW | 2.33° (65.7 λ/D) / 5.84° |
| First sidelobe | −22.6 dB |
| Earth angular radius | 1.031° (354,463 km) |
| EOC angle / gain | 1.131° / **34.95 dBi** (2.84 dB below peak) |
| Best D for EOC gain | 1.18 m (35.20 dBi) |

The optimum is broad: D = 1.00 m (34.95 dBi) and D = 1.25 m (35.16 dBi) are
both within 0.25 dB of the best EOC gain. Past about 2.5 m the Earth limb falls
outside the main beam.

## Verification

These checks were run once in a scratch script; they are not part of the repo.
* The closed-form F(u) matches a numerical aperture integral (Hankel
  transform) to 1e-9 for tapers of 0, −6, −11, −20 and −∞ dB. The taper
  efficiency matches too.
* A uniform aperture (0 dB taper) gives the Airy pattern: HPBW 1.029 λ/D, first
  null u = 3.8317, sidelobe −17.57 dB, η_taper = 1.
* A full parabolic taper (C = 0) gives η_taper = 0.75, null u = 5.1356 and
  sidelobe −24.6 dB, all textbook values.
* Power conservation: for a lossless dish, (1/4π)∫G dΩ = 0.999.
* The default design reproduces the earlier 11-file physical-optics model to
  within 0.2 dB (37.7 dBi, 2.33°, −22.8 dB).

## Assumptions and limits

* Rotationally symmetric aperture, with no cross-polarisation. Spillover,
  blockage and ohmic losses are lumped into `etaOther`, not modelled.
* The pattern is valid in the forward hemisphere only (no back lobe).
* The dish is body-fixed (no gimbal), so pointing error equals the ADCS attitude error.
* There is no orbit/SPICE coupling. Earth geometry uses the worst case (lunar
  perigee). The earlier along-orbit version is in git history (commit `18439b4`).
