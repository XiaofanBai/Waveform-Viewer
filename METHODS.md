# Methods and interpretation

## Input and preprocessing

The GUI uses one-based series, channel and Z indices. Frames are converted
to int32, median filtered over 3 by 3 pixels and passed twice through a
3 by 3 Gaussian filter (sigma 0.5 pixels). Integer rounding is preserved
between passes. The trace is the unweighted arithmetic mean of the
filtered pixels in the fixed mask for each frame, omitting NaNs. Bright
pixels contribute larger values with the same weight per pixel. Values
are camera intensity units (RFU), without dark-frame, camera offset,
out-of-cell or other physical background subtraction.

### Automatic ROI and advisory checks

Entire field is the default. For automatic mode, round evenly spaced frame
indices over the recording and remove duplicates. ROISampleFrames defaults
to 80, rounded and bounded below by 8 and above by the frame count.
Estimate the sample SD and mean per filtered pixel. Average
SD / sqrt(max(mean,1)) with a 3 by 3 uniform kernel and zero padding.
Retain finite scores whose mean intensity lies strictly between the
12th and 99.8th percentiles. Percentiles use linear interpolation
between sorted finite values. Below 20 eligible pixels, allow all finite
scores. No finite score stops processing with an error.

ROIFraction defaults to 0.20, clamped to 0.01-0.80 by nd2_process.
Select scores at or above the corresponding upper-tail threshold,
including ties. Require at least three selected pixels in the 3 by 3
neighborhood including the center. If fewer than max(20, round(0.005 N))
remain, rank eligible pixels by descending score and take up to
max(20, round(ROIFraction N)), where N is the full pixel count.

The result records eligible and selected pixel counts, actual sample
count, target fraction, fallback use and mask geometry. Advisory flags
identify either fallback, coverage below half or above twice the target
among eligible pixels, or a largest 8-connected region smaller than half
the mask when connected-component analysis is available. These heuristic
display checks do not filter files or establish physiological validity.
The viewer reports area relative to the full field. Inspect the outline
against the tissue. Motion, spatial bleaching and noisy pixels can rank
high, while rare activity can escape sampling.

### Time and intensity references

Timing priority is a programmatic frame interval override, increasing plane
timestamps with linear repair, Pixels TimeIncrement, recognized global
metadata, then exposure time. Exposure need not equal the frame interval.
Verify timing against acquisition records. Without usable timing the reader
raises an error. AP retains the trimmed time coordinates. Ca uses a uniform
grid starting at one median frame interval. acquisitionTime_s stores the
input time vector supplied to the trace analyzer. The true precision remains
limited by acquisition even when output curves are resampled.

The Ca timing audit compares each input interval with the median. An
absolute fractional deviation above 0.01, allowing for floating-point
precision, triggers an advisory flag. This engineering threshold does
not define physiological acceptability. A fallback uniform time vector
can hide acquisition jitter. See timingAudit and the ND2 time source.

For AP, peakAudit records 1-based indices on the trimmed trace of
height-qualified maxima suppressed by distance, then by the start guard
and finally by insufficient post-peak samples. Categories are disjoint.
Durations are rounded to frames by the existing recipe. The counts include
competing maxima within one beat. Older projects may lack both audits.
See [field definitions](DATA_DICTIONARY.md) for timing and intensity units.

Nonfinite fluorescence samples are linearly repaired with endpoint
extrapolation when at least two finite values exist. The repair indices
are stored. Positive preserves sign and the compatibility setting Auto always maps
to positive. Negative reverses the extracted trace before full-trace
scaling, trimming and temporal filtering. No sign detection is performed. Whole-trace normalization,
off by default, divides by maximum absolute fluorescence. A temporal
median of five frames and iterative polynomial background estimation
(order 2, asymmetric truncated quadratic, threshold 0.01) are defaults.
Ca adds padded low-pass filtering before baseline subtraction. Check the
recorded temporalFilterMethod for cutoff or fallback. No background
correction or resampling can recover absent temporal information.

The fitted bleach baseline is subtracted pointwise. AP then applies its
measurement median. The displayed fractional change uses corrected
fluorescence divided by **one signed scalar F0**, evaluated on the
fitted baseline at the first measured beat's local baseline index for AP
or the first retained trough for Ca, before interactive screening.
Subsequent beat selection leaves the denominator unchanged. The first
reference sample, baseline fit and unremoved offsets affect every ratio.
A positive constant offset can reduce fractional amplitude. Temporal
smoothing can blunt rapid changes. Inspect a missing or zero denominator,
a reference at a trace boundary or one that used a repaired input sample.
These flags do not establish that all other references are reliable.
A per-beat denominator or physical background subtraction would change
the measurement scale and comparability. Neither is enabled without
paired reference data and a separately validated recipe.

## AP measurement recipe lab_v1_1_0

- The legacy MATLAB trim is 20:end-20. A separate five-sample median
  operates after correction. Peaks must pass the half-range threshold
  and a 0.55 s minimum distance. The recipe uses a 100 ms start guard
  and requires a full 850 ms post-peak window. Closely spaced beats and
  beats near recording edges can be missed by design.
- AP OnsetPercent (default 20) is validated and stored only. The adapter
  passes time and corrected signal to apnd2_measure_v1. Activation,
  alignment and APD never use that option. The 0.20 pre-fraction is a
  separate compatibility field.
- Activation is the earlier sample of the largest adjacent rise in the
  search interval, starting up to 250 ms before the detected peak and
  extending up to 20 ms past it. Beats with a foot after the peak or
  nonpositive amplitude are discarded. Amplitude uses the local minimum
  up to 100 ms before activation. F0 is the fitted background at the
  first measured local-baseline index.
- APD30/50/80/90 measure elapsed milliseconds from activation to the
  first linearly interpolated descending crossing after the peak at
  70/50/20/10 percent of local amplitude above baseline, respectively.
  Missing crossings remain NaN in per-beat data. APD90 applies to
  recording screening and output, not the interactive APD stages.
- UPD is activation to the detected peak in ms. Upstroke10_90_ms is a
  compatibility field carrying UPD for this recipe. It must not be
  reported as a 10–90% rise time. TotalWidth_ms is the next activation
  interval. It is undefined for the last beat. Initial APDv is 1.4826
  times the median absolute deviation over finite observations.

## Calcium fluorescence

- The legacy peak and inverted-minimum thresholds use 60% of the
  corresponding maxima. Alternating peaks and troughs define complete
  transients. Ca amplitude is the maximum corrected signal in the
  trough-to-trough segment. The local min–max range defines its thresholds.
- The first sample nearest 5% of the local range across the entire
  trough-to-local-peak segment sets onset (script option OnsetPercent).
  There is no crossing interpolation or last-crossing constraint.
  UPD measures onset to peak in ms. The choice of the pre-peak trough
  for alignment does not change UPD. The trough is a discrete turning
  point, not a continuous derivative root. Noise or a long flat baseline
  can select an earlier sample. Whole frame intervals determine UPD.
  Confirm each onset before interpreting UPD. Only an explicit Confirm
  populates ReviewedUPD_ms. Raw UPD and retention remain unchanged.
  See the [independent protocol](validation/INDEPENDENT.md) for review
  criteria and prospective endpoint definitions.
- Decay30/50/75 start at the peak and end at the first discrete sample
  at or below 70/50/25% of the local range. They are not onset-based
  calcium transient durations (CaTD). The [experimental CK1 extension](validation/CA_KINETICS.md)
  separately estimates CaTD30/50/75, rise time and tau from the same
  corrected transients. It does not alter the legacy measurements.
- Ca AUC integrates the corrected signal from onset through Decay75
  using seconds. Ca TotalWidth in Excel is an inclusive frame count.
  TotalWidth_ms in the beat table uses the elapsed interval. The legacy
  maximal derivative uses 5x interpolation and a causal fourth-order
  50 Hz Butterworth filter where supported by the sampling rate.

## Common conventions

PeakTime_s is a peak coordinate. PeakTime_ms is the duration above 80%
of local amplitude, interpolated for AP and discrete for Ca. BPM derives
from measured interpeak intervals before manual selection. Summary
refresh retains this recording-level rate. Amplitude, F0, derivative
and AUC may use normalized signal units when full-trace scaling is on.
The per-beat RFU suffix is retained for compatibility. Delta F/F0 is
a ratio, displayed as percent when marked. Do not equate optical dF/dt
with absolute membrane dV/dt.

AP uses the physical time span of aligned measured windows. Ca covers
-20% to +80% of the estimated period. The 1001-point grids use linear
interpolation and constant endpoint extension. Group plots use the common
overlap and a new 1001-point grid. Mean-trajectory CSV may densify the
upstroke. This does not increase experimental resolution.

The initial BPM suggestion is the rounded median with tolerance at least
2 bpm or 5%. Suggested variability limits use median + 2.5 unscaled MAD
with a small-sample or zero-MAD fallback. Verify the actual saved limits.
A single finite value may yield zero SD in the legacy screening path.
AP workbook v1 SD requires at least two observations. The legacy Ca workbook
rounds several means and SDs. CV is exported SD divided by exported mean
as a ratio. Missing and zero denominators are undefined.

The historical robustMean field contains an equally weighted arithmetic
mean. The median representative is an observed input curve minimizing
mean squared distance from the pointwise median. Ties use the first
minimum. Under per-file weighting this input is a file mean. Preserve
file order, thresholds, manual decisions and the software environment.
The 25–75 and 10–90 bands are pointwise percentiles. Within-cell beats
are not independent biological replicates. Group summaries are descriptive.
Keep donor, culture, preparation, pacing, temperature and acquisition
metadata separately. Define the independent experimental unit before
performing inference.

## Noise-to-Signal Ratio

The compiled workbook reports sample SD(raw - smoothed) divided by
the row's recorded mean amplitude (Amp for AP or Ca_Amp for calcium).
The residual uses paired finite samples over the full processed time
span after polarity, any full-trace scaling and mode-specific trimming.
AP uses the first temporal median output. Ca uses the median and
low-pass output. No baseline is subtracted from just one member of the
pair. The row denominator retains existing cycle selection, fallback
and rounding conventions, including Ca rounding where applicable.
A missing trace, mismatched lengths, fewer than two finite pairs, or a
nonpositive or missing amplitude yields an undefined entry.

The ratio is dimensionless and is not multiplied by 100. The numerator
can include changes to rapid signal components caused by filtering.
Compare only with comparable settings. The value does not participate
in any inclusion decision.
