# Independent recording and endpoint comparison

This protocol is for a separate AP or Ca holdout set. The bundled tests exercise
the comparison software with synthetic fixtures. No independent measurements
or performance estimates are supplied. A successful import, a visually plausible
trace or agreement between two runs of the same algorithm is insufficient.

## Before looking at software measurements

1. Freeze the acquisition protocol, file list, recording IDs, inclusion rules,
   unit of replication, pacing, series, channel, Z, polarity and sampling.
   Include weak signals, motion, drift, missed events and negative controls.
   Use unique filenames and record a checksum of each original in a private log.
   Keep AP and Ca projects separate. Reserve a holdout distinct from development.
2. Have an independent reader annotate native frames blinded to the software.
   Record the reference method, reviewer, repeat ratings and adjudication.
   Define the physiological landmark independently and also document where
   its definition differs from the software. Prespecify a peak matching radius
   in frames and an absolute error limit for each endpoint. Set limits using
   study requirements and annotation uncertainty. Freeze these before comparison.
3. Record the clock origin, interval and units. AP uses retained acquisition
   timestamps. Ca uses one median interval for the first sample. PeakFrame
   always counts original acquisition frames from 1, including trimmed frames.
   Compare both frame indices and timestamps. Preserve independent clock
   readings to detect time-base errors. Document deliberate clock conversions.
4. Process the same recordings with full-trace normalization off. Use the
   agreed spatial filter, polarity and settings. Export a **Complete project**
   after screening. Record any errors and files omitted before export.
   Use the project containing all reviewed files, including exclusions.

## Prepare reference forms

From the source root, run the following with a trusted complete project.
Keep all forms, results, logs and test recordings outside the repository.
The two-argument call creates a new folder and returns just the identity key.

```matlab
addpath('ND2_Viewer','validation')
[file,path] = uigetfile('*.mat','Select a trusted complete project');
assert(~isequal(file,0))
project = fullfile(path,file);
forms = fullfile(path,'IndependentReference');
key = wv_compare_reference(project,forms);
```

Transfer the independent values into the forms without changing the columns.
Save UTF-8 CSV using a decimal point. Blank or NaN means unavailable. No
software estimates are inserted. Keep the original independent annotation log.

| File | Required content |
| --- | --- |
| recordings.csv | Preserve ID, Recording and Mode. Enter Detected as the number of independent beats, including 0 for an annotated no-beat recording. |
| beats.csv | One row per reference beat with ID and unique integer PeakFrame. Enter only independently known measurements. |
| limits.csv | Keep metric order. Enter nonnegative absolute tolerances in the same units. A blank limit makes the result descriptive only. |

- FrameInterval_ms is the representative frame interval. ROIPercent is area
  as a percentage of the full image. Compare the actual outline separately
  with a blinded reference mask and log missed tissue, gaps and background.
  Equal area does not establish spatial agreement. Optionally supply one
  independent grayscale mask per ID, for example mask_0001.png, in the
  reference folder. Use the original orientation and size, black outside,
  white inside. The tool writes roi_overlap.csv with the Dice coefficient
  (twice the intersection divided by the sum of the two areas). Missing
  masks leave the overlap unscored. No resampling or registration occurs.
- Polarity is +1 for a rising signal and -1 for a falling signal. F0_RFU
  uses the recording reference. BaselineAtPeak_RFU samples the fitted
  background at the detected peak. Compare the full fit visually for drift.
  Use signed fluorescence after the same polarity convention.
- Excluded is 1 for a whole-file rejection or zero retained beats, else 0.
  DiscardedBeats counts all detected beats absent from final retention,
  including the retention cap. Compare decisions separately by cause.
- Peak_s, Onset_s and Alignment_s are absolute times on the declared analysis
  clock. Alignment_s is the position chosen for cycle zero. UPD_ms measures
  activation or onset to peak. AP amplitude is peak minus local baseline.
  Ca amplitude is the corrected segment maximum. Use unrounded per-beat
  APD or peak-based decay in ms and corrected Ca area in RFU seconds through
  Decay75. Include onset, zero and area even when trough alignment is used.

## Compare once the protocol is frozen

```matlab
radius = input('Prespecified peak matching radius in frames: ');
rows = wv_compare_reference(project,forms,radius);
```

Every reference peak and software peak must uniquely match each other inside
the radius. Ties and overlapping candidates remain ambiguous. A missed beat
cannot shift all later matches. Failed and unprocessed files remain visible.
An existing comparison folder is protected against overwrite.

- matching.csv separates missed, extra and ambiguous beats on both sides.
- differences.csv uses software minus reference. Peak frame 0 identifies
  recording-level metrics. Within and Outside require two finite values and
  a tolerance. NoLimit, NoReference and MissingSoftware are never passes.
- summary.csv reports counts, signed bias, MAE and RMSE for finite pairs.
  These are descriptive pooled comparisons. Stratify by condition, rate and
  recording. Use the biological replicate for inference and report missing
  observations, failure counts and reviewer disagreement separately.
- protocol.json and copies of the reference forms preserve the matching
  radius, mode, tool version and limits. Archive the associated project,
  source checksums, settings and signed reference log privately.

## Experimental Ca kinetics CK1

Use the [CK1 definitions](CA_KINETICS.md). New Ca forms include CaTD30_ms,
CaTD50_ms, CaTD75_ms, Rise10_90_ms and Tau_ms with corresponding limits.
Old forms without the five fields remain supported. Keep unsupported values
blank. Document how the independent reader selected the local peak, rise,
decay, clock, fit window and offset. Record missing crossings, repeated
crossings and model failures. Keep the original Onset_s and UPD_ms reference
separate from CK1. Do not infer biological accuracy from software checks.
