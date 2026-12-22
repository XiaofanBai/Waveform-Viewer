# Waveform Viewer | Version 1.0.0

For research use only. Waveform Viewer measures optical fluorescence.
A normalized optical trace is unitless. It cannot directly establish
membrane voltage in mV or intracellular calcium concentration.

## 1. Install and start

1. Use MATLAB with Signal Processing Toolbox and Image Processing Toolbox.
   See ENVIRONMENT.md for checks. Testing used Windows x64 and MATLAB R2025b.
2. Extract the source ZIP and open its root folder in MATLAB. Alternatively,
   install the .mltbx and select **Waveform Viewer** from **Apps**. Keep
   only one copy on the MATLAB path.
3. Run `start_Waveform_viewer` from the source folder or launch the app.
4. Waveform Viewer checks for Bio-Formats 8.5.0 at startup. If prompted,
   choose **Install now** to download and verify the reader from OME or
   **Use local ZIP...** to select the original 8.5.0 bfmatlab.zip offline.
   **Later** lets you review saved projects. Processing ND2 files checks
   again before starting a batch. Verified installations skip the prompt.

### Terms used during analysis

| Term | Meaning |
| --- | --- |
| Leaf | A group without subgroups. Each leaf is screened separately. |
| Per-file mean | Average retained cycles within each ND2. Each included recording contributes one curve. |
| Individual cycles | Each retained cycle contributes one curve. A file with more cycles has more weight. |
| Closest to median | The input curve with the smallest mean squared distance to the pointwise median. This can be a per-file mean. |
| UPD | AP activation or Ca onset to peak. Confirm Ca onsets before interpretation. |
| F0 | Fitted background at one reference sample, used for the whole recording. |

### Open an analysis

Select **Action potentials (AP)** or **Calcium transients (Ca)**.
**Open Existing Project** reads the saved mode from a trusted complete
project, older analysis project or viewer session (.mat). Cancel the
file picker to stay on the welcome page. The illustrated waveforms
are schematic. User Guide, How to Cite, About and License are available
before selecting a mode. Press Escape to close the welcome page.

Help contains this guide,
How to Cite, License and About. Only open trusted MATLAB projects.

For a synthetic walkthrough, set the current folder to the distribution
root and run the following commands in MATLAB.

    addpath('ND2_Viewer','validation','examples')
    project = wv_demo("ap")

Try wv_demo("calcium") for calcium. Each demo generates four traces
and opens a completed project. The image is a uniform placeholder.
The example uses no ND2 images. Do not reprocess its virtual filenames.
Use Export results to try different figure sets, groups and formats.

## 2. Prepare an experiment

1. Open **Analysis workspace**. In **Experimental groups**, use **Add ND2 files**
   to append files. **Choose folder** replaces the list and scans subfolders.
   Use a writable local or synced folder. **Import prior project** adds
   previously selected recordings.
2. In **Group overview**, use **New top-level group** and **New subgroup**.
   **Copy subgroup structure** copies the names and rules to another branch.
3. Highlight rows with Ctrl or Shift and click **Check highlighted**.
   Choose a destination and click **Move selected files**. Removing a
   recording here leaves it on disk.
4. Check counts and assigned paths. Every recording needs a leaf.
   Click **Next: Setup & processing**.

![1 Add recordings, 2 check assigned groups, 3 continue to processing](docs/guide-groups.png)

### Match filenames automatically

Open **Edit groups & matching rules**. Matching ignores case, directory
names and the final extension. A blank keyword field uses the literal
group name. Child rules run inside a matching or manually assigned parent.
For `Atrial_Baseline_DMSO_01.nd2`, try these rules separately.

| Match mode | Keywords | Why this file matches |
| --- | --- | --- |
| Any keyword (OR) | DMSO, Vehicle | Either term is sufficient. |
| All keywords (AND) | Atrial, DMSO | Both terms occur in the stem. |
| Any combination (OR of AND) | Atrial, DMSO; Ventricular, Vehicle | The first pair matches. A semicolon or new line starts another pair. |

Enter `washout` in **Exclude any** to veto `Atrial_DMSO_washout.nd2`.
For a hierarchy, use `Atrial` on the parent and `DMSO` on the leaf.
Click **Apply matching rules**. Review conflicts, no matches and preserved
manual assignments. A previous group can remain assigned in all three cases.
If Atrial appears only in the directory, assign that parent manually.

## 3. Extract and filter

Advance to **Setup & processing**. Check the one-based series, channel and Z
indices. Verify frame timing, polarity, ROI and temporal filtering before
interpreting the trace.

### Starting settings for hiPSC-CM recordings

These are software defaults and pilot checks. Validate the settings for your
dye, acquisition rate, pacing protocol and preparation before group analysis.
Use the same prespecified settings for comparable conditions.

| Setting | Default | Pilot check |
| --- | --- | --- |
| Series, channel, Z | 1, 1, 1 | Verify the fluorescence channel and focal plane. |
| Spatial ROI | Entire field | Inspect motion and empty background. Compare the automatic mask if needed. |
| Polarity | Positive | Inspect activation direction on an example recording. |
| Temporal median | 5 frames | Compare the window length with the observed upstroke. |
| Normalize full trace | Off | Keep off for RFU comparisons. |
| Ca alignment | amp5 | Inspect each onset before interpreting UPD. |
| Whole-recording filters | Enabled, batch suggestions | Check against the pacing protocol and freeze the limits. |
| Cycle cap and weighting | Up to 5, per-file mean | Inspect the number of contributing files and beats. |
| Cycle filters | AP all on, Ca all off | Check excluded shapes against the complete trace. |

### Check timing and pacing

- **AP.** The current recipe has a nominal minimum peak separation of
  550 ms (about 109 bpm). At rates above roughly 100 bpm, inspect for
  missed beats. This is a caution range, not a validated rate limit.
  The first 100 ms and peaks lacking 850 ms of subsequent data on the
  trimmed trace are excluded. **Quality review** counts candidate peaks
  lost to spacing, the start guard and the end window. Local maxima can
  represent noise or shoulders. Counts cannot establish missed beat counts.
- **Ca.** The first time point is one median frame interval. All durations
  use a uniform clock. An interval differing by more than 1% from the
  median triggers a review flag. Check gaps and dropped frames against
  the acquisition log. A reconstructed clock cannot reveal missing timing
  information. Confirm the recorded time source before comparing kinetics.

### Spatial ROI and fluorescence

**Entire field** uses all pixels by default. **Automatic ROI** ranks
variability. It does not identify cells. The default preview uses 80 evenly
spaced frames, with a minimum request of 8 and at most all available frames.
Each filtered pixel scores temporal SD divided by the square root of its
mean clipped to at least 1. The score is averaged over a 3 by 3 window.
Only intensities strictly between the 12th and 99.8th percentiles qualify.
The highest 20% of eligible scores are targeted, including ties. Sparse
pixels are removed. With fewer than 20 eligible pixels the intensity gate
is dropped. If the cleaned mask is too small, rank selection replaces it.

Inspect the outline in **01 Field & ROI** against the intended tissue.
Look for coherent coverage and check disconnected islands, bright edges,
motion, bleaching gradients or noise. Weak or brief activity may be missed.
The displayed percentage uses all image pixels. The selection target uses
eligible pixels. Review any fallback or coverage flag in **04 Recording
metrics**. Compare with Entire field if the outline misses the cells of
interest. See METHODS.md for exact fallback rules and advisory cutoffs.

| Polarity | When to use it | Operation |
| --- | --- | --- |
| Positive | Fluorescence rises on activation | Default, sign unchanged |
| Negative | Fluorescence falls on activation | Multiply by -1 before trace normalization and temporal filtering |
| Legacy Auto = positive | Reopening old settings | Same as Positive, no detection |

The input trace is the equal-weight mean of spatially filtered pixels.
It still contains camera offset and optical background. The fitted bleaching
baseline is subtracted from the temporally filtered trace. One F0 is used for
the recording. It is the fitted baseline at the first measured AP beat's local
baseline index or at the first retained Ca trough. Inspect that point and the
fit before comparing delta F/F0. A large constant background can dilute the
ratio. Check missing, zero, boundary or repaired references. Negative mode
can yield a signed negative F0. Optional whole-trace normalization changes
the intensity scale.

### Measurement thresholds

Percentages refer to the local amplitude above baseline for AP and the
local trough-to-trough min-max range for Ca unless specified. Times are
in ms. Fixed means the measurement recipe fixes the rule. Screening limits
only decide retention. Script options are set before processing.

| Metric | Start | End or criterion | Adjustable |
| --- | --- | --- | --- |
| Automatic ROI | Filtered preview | 12th to 99.8th intensity percentiles, target 20% | GUI mode, script fraction 1-80% and sample count, fixed percentiles |
| Bleach fit | Filtered trace | Order 2, atq, threshold 0.01 | Script options |
| AP peak | Denoised corrected trace | Half global range above minimum, 550 ms separation | Fixed |
| AP activation and zero | Peak window | Earlier sample of maximum adjacent rise, up to 250 ms before to 20 ms after peak | Fixed, AP OnsetPercent 20 is inactive |
| AP amplitude | Local minimum up to 100 ms before activation | Peak minus minimum | Fixed |
| AP UPD | Activation | Detected peak | Fixed |
| APD30 / 50 / 80 / 90 | Activation | First interpolated downward crossing after peak at 70 / 50 / 20 / 10% | Fixed |
| Ca peak and trough | Corrected trace and its inversion | Peaks at 60% height threshold of each trace maximum | Fixed |
| Ca amplitude | Trough to next trough | Maximum corrected fluorescence | Fixed |
| Ca onset | Preceding trough through local peak | First sample nearest 5% of range | Script OnsetPercent, default 5 |
| Ca alignment zero | Preceding trough through retained peak | Nearest 5% sample by default or pre-peak trough | GUI alignment |
| Ca UPD | Measurement onset | Segment peak, whole frame intervals | Fixed for chosen onset |
| Ca Decay30 / 50 / 75 | Segment peak | First sample at or below 70 / 50 / 25% | Fixed |
| Ca AUC | Measurement onset | Through Decay75, trapezoids in fluorescence units times seconds | Fixed for chosen onset |
| Duration above 80% | Rising 80% crossing | Falling 80% crossing, interpolated AP and discrete Ca | Fixed |

AP OnsetPercent is stored for compatibility. The independent 0.20
pre-fraction does not set activation. AP detection also requires a peak
more than 100 ms from the trimmed start and an 850 ms post-peak window.
Check closely spaced and edge beats against the complete trace.

In Ca, choose amp5 or the pre-peak trough as alignment zero.
The trough is a discrete minimum. This changes alignment only.
For display and output choose normalized fluorescence or filtered,
baseline-corrected RFU. Whole-trace normalization is a separate option.

Process the recordings. The removal checkboxes select rows for removal.
The program processes all current, unlocked files. Review any errors.
Target BPM and tolerance apply to the recording. AP uses within-file
SD/mean for APD30, 50, 80 and 90. Ca uses the cycle SD in percent and
SD/mean for Decay30 and 75. Suggested limits depend on the batch.
Document accepted limits. **Skip preliminary filters** bypasses these checks.
It cannot recover unusable beats or missing measurements.

Per-file mean is the default. Up to five evenly spaced complete cycles
per file are averaged before interactive screening. Each file supplies
one curve. Individual cycles applies the cap after screening and gives
each retained beat equal weight. Keep all removes the cap.
The optional individual ND2 folders can include initial or retained
results. Initial packages preserve the pre-screening population.

Save in this workspace updates the current session in memory.
For durable storage, export a complete project after selection.

### Automatic recovery

Starting a batch creates a local recovery folder in the MATLAB preferences
directory under WaveformViewer/Recovery for the current analysis mode.
Keep sufficient disk space for the processed data and a screened session.
Each attempted recording has a separate checkpoint. An interrupted file
restarts from its first frame. The original ND2 files remain unchanged.

After restarting, choose the same mode and select Recover analysis, or
use Recovery > Recover previous analysis. Choose the batch and review
Setup & processing. Select Resume processing and confirm Resume to reuse
successful results and retry missing or failed recordings. Keep the same
file order and extraction settings. A changed source size or modification
time invalidates the saved result. This check is not a content hash.
A new batch can be started without discarding an older recovery folder.

Complete all groups to save the screened state automatically. An interruption
inside manual screening requires repeating that screening stage. A recovered
screened session opens in the viewer, ready for Export results. Export
dialog edits and partially written exports are not resumed.

Recovery > Open recovery folder shows local Processing_Log.txt files.
After a successful batch export the current checkpoints are cleared and
the processing log is copied to the output folder when available. Use
Discard saved progress only for an abandoned batch. Never access the same
recovery batch in two windows. Use only trusted local recovery files.
Recovery is local to this MATLAB preferences directory and analysis mode.

## 4. Review cycles

1. Open **Cycle selection methods** and choose the checks for this batch.
2. Inspect the retained count and the bold trace. Adjust sliders and check
   individual curves before accepting each leaf.
3. Choose **Continue** or **Finish cycle selection**.

![1 Inspect the bold trace, 2 adjust a filter, 3 finish selection](docs/guide-screening.png)

This example shows individual synthetic AP cycles with only the quality
and boundary stage enabled. The default workflow screens per-file means.

All eight AP methods start enabled.
Ca methods start disabled. Review quality, boundary level, roughness and
duration ranges within each leaf. The black line is the retained input
curve closest to the pointwise median by mean squared distance.
Click a curve to toggle it. Slider changes retain manual overrides.
Select All clears them. Continue or Finish accepts the current selection.
Closing a screening window also accepts its current choices.

APD guides show the highlighted curve or the representative curve.
In per-file mode the screening duration is measured on an averaged
waveform. Final file metrics summarize its contributing measured beats.
These calculations need not agree. For missing screening durations the
legacy slider uses the finite median, or zero when all values are absent.
Review flagged cases before interpreting them.

In the main viewer select a recording. OK indicates available results,
OUT a preliminary exclusion, EMPTY no usable or retained cycles,
ERR a processing failure, and -- an unprocessed file. Review the image,
complete trace, aligned cycles and recording metrics. Export in panels
02 and 03 saves the displayed plot as a PNG and a matching CSV with
the same file stem. Save to a new name to keep an earlier pair.
Panel 02 uses seconds. It includes the displayed raw AP or filtered Ca
trace, bleach baseline, corrected signal and peak flags. IsCaOnset
marks the displayed Ca onset diamonds. The right axis is percent
delta F/F0 or baseline-corrected RFU, as indicated by the CSV header.
Panel 03 uses milliseconds from alignment. Each displayed retained
beat has a column with its source beat number and units. The column
ending in _ClosestToMedian corresponds to the bold trace.

### Required review for Ca onset-to-peak measurements

1. Select a processed Ca recording. Open **Review > Review Ca onsets**.
   This view steps through all detected transients, including discarded
   beats. Time in this view is relative to the peak for visual inspection.
2. **Confirm** a diamond only when it lies at the start of the sustained
   rise to the marked peak. **Flag** diamonds on flat baseline, a motion
   spike, an earlier shoulder or an ambiguous rise. Check both neighboring
   beats and the fit. Multiple threshold crossings are a warning. A single
   crossing can also give an incorrect onset. Use **Reset** to undo a choice.
3. **Save review** applies decisions to this recording in memory. Cancel
   discards this round of edits. Export a new **Complete project** before
   closing to keep decisions. Previously exported files remain unchanged.
4. Use **ReviewedUPD_ms** for confirmed, retained source beats in
   Calibration/beats.csv. Review/onsets_####.csv covers detected beats
   when Review export is enabled. Pending, Flagged and Unavailable values
   are blank. Review status never changes retention or automatic summaries.
   Automatic UPD, group means and workbook values alone cannot support a
   rise-time claim. Report the reviewed denominator and any exclusions.

UPD is the interval from the chosen onset sample to the peak. A noisy
baseline can shift it by many frames. Review onset-dependent AUC as well.
### Inspect experimental Ca kinetics

1. Select a Ca recording and choose **Review > Inspect Ca kinetics...**.
   Step through detected beats using **Previous** and **Next**. Inspect missing or
   repeated crossings, slow early rises and the orange fitted decay.
2. **CaTD30/50/75** starts at the last interpolated 5% rise and ends at 70/50/25%
   remaining. **Rise 10-90%** uses interpolated crossings. **Tau** fits a
   single exponential with free offset between 90% and 10% remaining.
   Times are in ms. These additional endpoints do not drive screening.
3. **Recording metrics** shows finite selected-beat means and counts.
   Inspect **Ca kinetics** in the Excel file for all beats. A blank estimate
   indicates missing crossings or an unresolved fit. Review KineticsQC and
   TauStatus before interpretation. High noise can severely bias CaTD.
   See [CK1 methods and tests](validation/CA_KINETICS.md).

### Inspect the Ca detection threshold

**Review > Show Ca peak threshold** draws the existing 60% peak-height rule on the complete trace. The guide is off by default. When shown, the single-panel trace CSV also records the threshold in the displayed signal units. A qualifying peak still needs flanking troughs. An isolated transient cannot establish a rate. Inspect the recording when later peaks diminish.

The onset review window indicates missing and repeated rising threshold crossings. A discrete nearest sample can exist without a bracketed crossing. Review these beats before using UPD or interpreting an onset-dependent integral. Flags do not alter the original analysis.

### Compare compiled measurements

Use **Review > Compare compiled measurements...** to compare the open session with a legacy file-level reference workbook. Select a private output directory and open the new comparison folder. Check recordings.csv before using summary.csv. The comparison always uses all measured beats before screening. See [definitions and required columns](validation/COMPILED.md).

## 5. Export and reopen

1. Click **Export results**. Choose the figure sets, styles and file formats.
2. Select data files. Keep **Complete project** for future reopening.
3. Check group colors and counts, then click **Export results** in the dialog.

![1 Choose figure sets, 2 save a complete project, 3 export files](docs/guide-export.png)

All three annotated examples show the MATLAB interface with synthetic data.

Choose one or both figure sets and any of five styles. The default bold
line is the closest retained input to the median. Mean uses arithmetic
averaging. Simple envelopes show P25 to P75. Full envelopes add P10
to P90. The SD style adds one sample SD above the displayed center.
These bands describe variation and are not confidence intervals.
Choose PNG, editable FIG or vector PDF and subtitle versions.
Inspect overlap, legend and axes at the intended publication size.

Each final group has a color. Select a row and choose a preset or enter
a six-digit hex value. The pooled option combines all contributing curves.
Counts refer to curves and depend on weighting. Mean CSV files always
contain arithmetic means, even with median-style images.

Every batch export includes Analysis_Report.pdf and Analysis_Report.json,
even when project MAT or figure PDF output is off. The last PDF page,
How to Cite This Software, includes the recommended reference. Copy the
same text from the citation.reference field in the JSON report. We strongly
recommend citing the software and reporting the version used. Citation is
voluntary under the GPL-2.0-or-later software license. The PDF summarizes
settings, group sizes and individual decisions. JSON preserves available
per-file processing options, timestamps, sampling intervals, source project
settings, screening thresholds and manual decisions. Manual decisions
count recorded overrides per stage, not unique files or a click history.
Older records can lack timestamps or audits. Reports and logs can contain
full file paths and experimental identifiers. Review before sharing.

Data choices include final and initial workbooks, batch metrics, group
assignments, screening decisions, failure reports and MATLAB archives.
The compiled workbooks show Noise-to-Signal Ratio immediately before
Exclusion reason. Divide the sample standard deviation of raw minus
smoothed fluorescence by that row's Amp or Ca_Amp. This unitless
diagnostic does not exclude files. See METHODS.md for caveats.

For multiple groups, batch metrics, assignments and mean trajectory
CSVs also produce matching _by_group.xlsx workbooks with one worksheet
per represented final group. Screening decisions and processing errors
also receive grouped workbooks when available for a grouped analysis.
Worksheet names are shortened and made unique when required by Excel.
The full path is in ExperimentalGroup or the mean column header.
Unknown report assignments appear as Unassigned. A pooled mean CSV
remains pooled. Its companion workbook provides the individual group
means. Per-recording files and the separate Review and Calibration
formats keep their existing layouts.

Quality and group summary adds per-recording flags, screening audit
tables and descriptive statistics across recordings within each group.
Model calibration exports long-form optical curves, source beats and
metadata. See CALIBRATION.md for field meanings and limitations.

Keep Complete project checked to preserve the settings, initial and
final results, selections, groups and export choices. Export creates
a separate timestamped batch folder. Use Open session in the matching
viewer to restore it, then Export results to change colors and styles.
Original ND2 files are required for reprocessing. Previously saved
selections remain locked on import. Import at export time merges
identical full group paths and reuses saved cycles. Check that acquisition,
alignment, scaling, measurement recipe and weighting are comparable.
Projects and reports may contain paths and identifiers. Redact before
sharing. Retain a separate immutable copy of the source recordings.


### Understand individual exports

Each compiled workbook includes **Field definitions** and **Analysis metadata**.
See the [data dictionary](DATA_DICTIONARY.md) before combining modes or units.
Ca TotalWidth in Excel counts frames including both troughs. TotalWidth_ms
measures elapsed time. Ca AUC covers onset through Decay75 only.

**Export individual ND2 folders** writes a status CSV inside
Individual_ND2_Results. Repeated runs in the same parent use new folders
ending in _002, _003 and so on. Keep the status CSV with its folder.

| Status | Next action |
| --- | --- |
| EXPORTED | Inspect the requested files. |
| SKIPPED | Check the input index, export scope and processing errors. No result was supplied for this slot. |
| FAILED | Read the errors CSV. A partly written folder can remain. Resolve the error and export again. |

## 6. Troubleshooting

| Symptom | What to check |
| --- | --- |
| Missing Bio-Formats | Choose **Use local ZIP...** with the original OME 8.5.0 bfmatlab.zip if the download fails. Restart MATLAB with only one reader and one viewer on the path. |
| Missing frame interval | Check the acquisition log and source metadata. Exposure time can differ from the interval. Do not guess an interval. |
| Irregular Ca timing | Inspect the stored acquisitionTime_s vector and gaps. Verify endpoint timing independently. |
| Peaks point down | Check the raw trace, switch to Negative if activation lowers fluorescence and reprocess. |
| Early Ca onset | Use Review > Review Ca onsets. Flag the ambiguous beat and withhold its UPD. |
| Too few AP peaks | Review spacing and edge counts. Check the trimmed recording against known pacing. |
| Group remains unchanged | Check the file stem, parent rule, exclusions and preserved manual assignments. |

## 7. Review a summary before sharing

1. Export the batch into a new location. Keep the batch root private.
   Analysis_Report.pdf and Analysis_Report.json retain full details.
   Processing_Log.txt, when present, can contain filenames, errors and
   full paths. Projects, spreadsheets, figures and other exports can
   also contain identifying data.
2. Open **Redacted** inside the new batch. **Analysis_Summary.pdf** and
   **Analysis_Summary.json** contain counts and numbered groups.
   **Processing_Summary.txt** gives final counts in place of the raw log.
   The app builds these files from selected fields. It omits original
   group names, recording names, source paths, free text and run settings.
   These summaries cannot reproduce the full analysis.
3. Inspect all three files, including PDF creation time and software metadata.
   Small counts or
   group order may still reveal a study. Share only approved files.
   Keep the original batch folder name and its other contents private.
   The software never uploads these files.
4. For older projects, open the saved session and export to a new batch.
   Earlier reports and logs remain unchanged. Do not share an old log
   as a substitute for the summary.
