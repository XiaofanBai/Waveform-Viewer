# Calcium kinetics | Experimental CK1

The CK1 extension measures five exploratory endpoints on each detected source beat. Use **Review > Inspect Ca kinetics...** to view the normalized corrected signal, threshold markers and accepted fit. The panel is read-only. **Review Ca onsets** still concerns legacy UPD. Confirmation there does not validate the separate interpolated onset.

## Reproducible definitions

CK1 uses the original Ca analysis clock in seconds and the existing corrected trough-to-trough segment. Subtract its minimum and divide by its range. Use the first maximum as the local peak. Flag ties and differences from the detection peak. Neither alignment mode nor display scaling changes CK1. CK1 always uses a fixed 5% threshold for CaTD, even when the script setting for legacy UPD differs.

| Output | Rule |
| --- | --- |
| CaTD30_ms, CaTD50_ms, CaTD75_ms | Last upward crossing of 5% before the local peak to first downward crossing of 70%, 50% or 25% remaining after peak. |
| Rise10_90_ms | Last upward crossing of 90% before the local peak minus the preceding upward crossing of 10%. |
| Tau_ms | Free-offset single exponential fit on the decay. See below. |

Interpolate within each adjacent sample pair on the uniform Ca clock. A plateau is timed at the first sample attaining the level. A missing bracket leaves the affected value unavailable. Inspect repeated crossings, a gap from 5 to 10% longer than the 10 to 90% rise, and ambiguous peaks. The gap warning was added after examining synthetic results. These advisories leave finite measurements in the summaries. A prolonged or noisy baseline can shift CaTD by hundreds of milliseconds. Inspect the source beats before interpreting file means.

### Decay fit

Use native samples between the first post-peak downward crossings of 90% and 10% inclusive. With t in ms from the first included sample, fit y = C + A exp(−t/τ). For each trial τ, estimate the free offset C and scale A by least squares. Minimize residual sum of squares over log τ using MATLAB fminbnd. This uses base MATLAB. Store τ in ms, C and A in local range fractions. No assumption that the final trough equals the asymptotic fluorescence is imposed.

Require at least eight samples, a nonflat signal, positive scale, convergence and R² ≥ 0.90. Search from one median sample interval to twice the fitted span. Reject fits within 0.1% of either bound. These are exploratory numerical safeguards chosen for CK1. No physiological acceptance limits were established. TauNRMSE is the RMS residual divided by the full local amplitude. TauR2 uses the centered sum of squares on the fit samples. An excellent R² alone cannot establish a well-determined decay constant. Incomplete, multiphasic or almost linear decays deserve direct review.

For related background see [Psaras et al., CalTrack](https://pmc.ncbi.nlm.nih.gov/articles/PMC8260473/). CK1 uses its own beat-level definitions, fit window and quality checks.

## Export and audit

- **Recording metrics** shows selected-beat means and finite counts. Batch CSV, JSON and the report include CK1 summaries. Inspect missing counts and review flags.
- **Sheet1** adds unrounded means, sample SD and CV when available, finite counts and the number of flagged source beats. Kept rows use selected aligned beats. Removed rows describe available aligned beats for review only.
- **Ca kinetics** lists all detected beats. Check KeptRecording and UsedInRow together. Filter KineticsQC and TauStatus for rows other than OK. Fit diagnostics may be present even if Tau_ms is unavailable.
- Per-cycle and calibration exports distinguish the CK1 measurements from the original UPD. Older complete projects containing corrected samples and beat bounds can supply CK1 in memory. The original files are unchanged. Incomplete archives may require reprocessing.
- The [independent reference forms](INDEPENDENT.md) accept the five endpoints. Historical compiled workbooks lack these measurements. Keep reference forms blinded and freeze acceptance criteria before analysis.

## Synthetic validation

Run from the source root in MATLAB.

~~~matlab
addpath('ND2_Viewer','validation')
folder = string(tempname);
stats = validate_ca_kinetics(folder)
~~~

The isolated test covers 12 pulses with 60 or 120 ms linear ramps, exponential tails of τ = 100 or 200 ms, and sampling at 100, 200 or 500 Hz. For a ramp of length L, reference rise is 0.8L and reference CaTD at fraction p of decay is 0.95L − τ log(1 − p). Pulses reset to zero 1.25 s after peak, beyond the fit window.

The pipeline benchmark uses 72 traces of eight beats, with a baseline of 1000 RFU, 200 RFU pulse height, quadratic baseline change of 0 or −80 RFU, and Gaussian noise at 0, 1 or 5% of pulse height. Seeds are 71000 plus case ID. Matching requires mutual uniqueness within 100 ms of the known peak on the source time axis. The synthetic test begins at the extracted trace. See [summary](CK1_summary.csv). Noise of NaN denotes pooled pipeline rows. MAE uses finite pairs.

| Endpoint | Isolated MAE (ms) | Pipeline MAE (ms) | Pipeline finite |
| --- | ---: | ---: | ---: |
| CaTD30 | 0.031 | 35.61 | 575/576 |
| CaTD50 | 0.016 | 37.87 | 575/576 |
| CaTD75 | 0.026 | 45.50 | 575/576 |
| Rise 10–90% | <0.001 | 5.25 | 576/576 |
| Tau | <0.001 | 4.70 | 576/576 |

At 5% noise, CaTD75 MAE reached 109.94 ms. The benchmark uses single-exponential tails only. Results cannot establish accuracy on other morphologies or biological recordings. CK1 does not modify preprocessing, legacy endpoint definitions, alignment, beat retention or AP processing.
