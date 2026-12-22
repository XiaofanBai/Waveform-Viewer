# Synthetic validation | Waveform Viewer 1.0.0

For compiled file means see [recording-level comparisons](COMPILED.md). For annotated ND2 projects use the [independent comparison protocol](INDEPENDENT.md).
Keep holdout annotations and comparison outputs separate from this benchmark.

## Reproduce

Use the [tested environment](../ENVIRONMENT.md). Start from the source root.

```matlab
addpath('ND2_Viewer','validation')
destination = string(tempname);
[cases,measurements] = run_validation(destination);
summary = readtable(fullfile(destination,'summary.csv'))
```

[Cases](results/cases.csv) include sampling, drift, noise, morphology,
seed, detections, signed BPM error and baseline RMSE. [Measurements](results/measurements.csv)
join by CaseID and contain one row per reference beat and endpoint.
PeakError_ms repeats across endpoints. Count detections using cases.csv.
[Summary](results/summary.csv) reports signed bias, MAE and RMSE for finite
matched values and the corresponding denominators.
[Environment](results/environment.json) records the software versions.

## Design

The Cartesian product of AP or Ca, 100/200/500 Hz, 0/1/5% noise SD,
0 or -80 RFU final quadratic drift, and 240/400 ms decay gives 72 traces.
Each spans 10 seconds with eight pulses at 1 s intervals, amplitude 200
RFU and initial baseline 1000 RFU. A private MT19937 stream generates
independent Gaussian samples with the seed specified in each row.
There is one realization per condition. The pulses are mathematical
fixtures without physiological or patient data.

AP has a concave quadratic 20 ms rise, 40 ms plateau and linear fall.
The maximum rising slope occurs at the foot. Reference APD at fraction p
is 60 ms + p times the fall duration. The reference peak is the plateau
midpoint at 40 ms. UPD depends on this convention for flat peaks.
Ca has a 100 ms linear rise and linear fall. Reference onset is at 5 ms,
UPD is 95 ms and Decay at p is p times the fall duration.

The default trace analyzers operate directly on sampled fluorescence.
The test bypasses image reading, ROI, preliminary screening, interactive
exclusion, retention caps and the group averaging workflow. Each reference
peak in time order is matched to the nearest unused measured peak within
100 ms on the original sample time axis. Errors are measured minus target.
Baseline RMSE compares the estimated and analytic background at retained
source frames. The matching window is a test convention, not a biological
quality threshold.

## Observed results

288 of 288 AP and 288 of 288 Ca reference peaks matched, with no extra
peaks in this design. Each row below has 288 finite matched measurements.

| Endpoint | Bias (ms) | MAE (ms) | RMSE (ms) |
| --- | ---: | ---: | ---: |
| APD30 | -0.27 | 3.84 | 7.32 |
| APD50 | 0.62 | 3.02 | 5.42 |
| APD80 | 1.98 | 3.36 | 6.37 |
| APD90 | 3.12 | 4.29 | 8.31 |
| AP activation to peak | 2.54 | 10.14 | 12.12 |
| Ca Decay30 | 4.27 | 6.51 | 9.20 |
| Ca Decay50 | 4.06 | 7.14 | 10.68 |
| Ca Decay75 | 3.70 | 7.47 | 10.93 |
| Ca onset to peak | 80.04 | 80.04 | 149.34 |

Average absolute BPM errors across traces were 0.126 for AP and
0.053 for Ca. Mean within-trace baseline RMSE was 4.21 RFU for AP
and 11.58 RFU for Ca.

**Important limitation.** Calcium onset-to-peak MAE at 0%, 1% and 5%
noise was 20.58, 44.11 and 175.43 ms respectively (96 beats per level).
Absolute errors of at least 100 ms occurred in 3, 13 and 54 beats.
The maximum was 660 ms. The nearest pre-peak 5% sample can fall far
before the rising edge. A correctly matched peak does not validate
onset, amp5 alignment, AUC or rise duration. Inspect individual markers.
A flag for repeated crossings cannot detect all errors. Do not use these
onsets as calibration targets without an independent onset check.

[Vector figure](results/validation.pdf)

![Signed timing errors by sampling rate and noise](results/validation.png)

*Figure 1.* Signed AP and Ca duration errors against analytic targets.
Each point is a beat. Colors indicate sampling rate. Horizontal offsets
separate rates. Points may overlap. Axes differ by endpoint. Beats from
one recording are dependent. Do not treat the points as biological replicates.

## Regression and external validation

With the unchanged pre-review source active, wv_reference produced
72 records. A fresh MATLAB process using this version yielded isequaln
for all records, including per-beat tables, summaries, time, filtering,
background, corrected and normalized signals, peak indices, aligned
grids, normalized and unscaled matrices and reference times. Repeating
the experiment reproduced the numerical CSV files. Project metadata,
graphics and timestamps are outside this equality test.

For future comparisons, add this validation directory and one source
version to a fresh MATLAB path, run reference=wv_reference() and save
the result to a new local MAT file. Restart with the second source
version, load the saved reference and run assert(isequaln(reference,wv_reference())).
The private pre-review source is not included in the distribution.

Before making an experimental accuracy claim, use independent annotated
ND2 recordings across acquisition settings, pacing rates, cells and
waveform phenotypes. Prespecify handling of missing beats, acceptable
errors, training and held-out groups, inter-rater agreement and uncertainty
using the true unit of replication. Include irregular rhythms, overlapping
pulses, saturation, motion, low SNR, multiple realizations and ROI sensitivity.
Do not extrapolate these synthetic results to those settings.

See [experimental Ca kinetics](CA_KINETICS.md) for a separate single-exponential pulse benchmark and failure analysis.
