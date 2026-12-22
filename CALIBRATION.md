# Optical calibration and review files

Select Model calibration under Data files. Schema
**waveform-viewer.calibration/1.0** is a documented local interchange
format, not a claim of compliance with a community model standard.

| File under Calibration | Contract |
| --- | --- |
| recordings.csv | One retained recording per RecordingID. Includes file stem, full group path, recipe, alignment, aggregation, signal unit, beat and curve counts, sampling rate, BPM and review flags. |
| waveforms.csv | One row per sample. Key is RecordingID, Curve, Time_ms. Signal contains the selected optical output. |
| beats.csv | RecordingID, Curve and SourceBeat map to the original one-based perBeat row. APD30/50/80/90 or Decay30/50/75 and OnsetToPeak_ms are measured on contributing beats. |
| metadata.json | Export environment, schema, mode and available per-recording processing options, definitions, timing and scale information. JSON null denotes a nonfinite value. |

Time zero follows the alignment field. Time is in milliseconds relative
to that reference. Sample grids can differ between recordings. No extra
interpolation, group averaging or model fitting is applied. With per-file
means, several SourceBeat rows map to one curve. Do not count that curve
once per source beat. A missing value (NaN or blank) is not zero.

```matlab
records = readtable(fullfile(folder,'Calibration','recordings.csv'));
samples = readtable(fullfile(folder,'Calibration','waveforms.csv'));
use = samples.RecordingID==1 & samples.Curve==1;
plot(samples.Time_ms(use),samples.Signal(use))
xlabel('Time (ms)')
ylabel(string(records.SignalUnit(1)))
```

Retain the complete MAT project for exact settings, filters, exclusions
and nonfinite values. RFU output is filtered and baseline corrected.
For fitting, specify the observation model, acquisition conditions, units,
loss weights, time window and independent validation split. No pacing,
voltage, calcium concentration, uncertainty model or conductance values
are inferred. Exclude unsupported padding and verify Ca onset manually.
The application rejects legacy AP measurement recipes for this new export.

## Quality and group summary

Review/conditions.csv gives arithmetic means and sample SDs of finite
recording summaries per leaf. Each recording has one vote, independent of
figure settings. The file counts and finite counts are explicit. SD is
undefined for fewer than two recordings. Ca recording summaries retain
legacy rounding. Review/quality.csv lists processed files, decisions and
flags. RecordingID is populated for retained files only. ReviewID links to
screen_NNNN.csv if a screening audit exists. Failed inputs are in the
separate processing errors CSV.

StepN_Settings contains the final slider values and actual thresholds
for that stage. StepN_manual uses -1 for manual removal, +1 for manual
retention and 0 for no override. StepN_autoPass records numeric filter
outcome and StepN_kept includes overrides or Select All. Missing stage
values indicate a stage the curve did not reach. SelectedAfterFileCap
records the final decision. Older projects cannot reconstruct missing
slider history. The complete MAT preserves full numeric settings and masks.

## Manual calcium review

Calcium beats.csv adds OnsetReview and ReviewedUPD_ms. OnsetToPeak_ms
preserves the automatic value. Only Confirmed source beats carry a
reviewed value. Pending, Flagged and Unavailable rows have no reviewed
value. Confirmations indicate visual review of the marker. They do not
establish independent accuracy or convert UPD to a 10-90% rise.

The [experimental CK1 columns](validation/CA_KINETICS.md) in Ca beats.csv describe each retained source beat. Inspect KineticsQC and TauStatus before using any values. They are separate from automatic and confirmed UPD.
