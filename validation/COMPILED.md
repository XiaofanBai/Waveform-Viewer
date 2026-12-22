# Compare historical recording summaries

Use **Review > Compare compiled measurements...** after processing recordings or opening a trusted session. Select a legacy XLSX file and a private parent directory. The command creates a new timestamped folder. It never changes measurements, cycle masks or screening decisions. The same operation is available from the source directory.

```matlab
addpath('ND2_Viewer')
[stats, pairs, ids] = wv_compare_compiled(project, workbook, newFolder);
```

Use a complete project or viewer session. Only recordings present in that session can be matched. A historical final-only project may omit excluded files. Use positive full-field, unscaled recordings to reproduce the default comparisons. Make sure that ROI, polarity, timestamps and filtering match the original experiment.

## Reference layout

Use a trusted workbook with a header row in the first worksheet. Each Row is an original ND2 filename without the extension, followed by the exact method suffix. Names are matched case-insensitively after removing only the suffix. Names must be unique within each input. A duplicate, wrong modality, invalid numeric value or fully disjoint set stops the comparison. A blank value does not count as a pair.

| Mode | Suffix | Required columns in addition to Row |
| --- | --- | --- |
| AP | _amp20 | Amp, APD30, APD50, APD80, APD90, UPD, BPM, f0, delF_f0 |
| Ca | _amp5 | Ca_Amp, Decay30, Decay50, Decay75, UPD, BPM, AUC, f0, delF_f0 |

Use the original measurements, without rate correction. Standard deviations, corrected columns, width, peak duration and derivatives are outside this comparison. These fields can differ in definition, time base or aggregation. Current viewer exports without suffixes are not legacy reference workbooks.

## Interpretation

- **recordings.csv** identifies matches, unmatched recordings, failed or unprocessed entries, empty results and beat counts where available. The reference sheet does not provide individual peak frames or beat counts.
- **paired_values.csv** gives original worksheet rows and units. Viewer uses all measured beats before selection, with finite values averaged per file and BPM from successive peak times. It does not use the rounded or screened export. UPD is the raw onset-to-peak duration. Automatic Ca onset requires manual review. The historical check never replaces a viewer endpoint.
- **summary.csv** counts finite recording pairs. Bias is the mean of computed minus reference values. MAE and RMSE use absolute and squared differences respectively. No acceptance limits are assumed. **methods.json** records scope and method.
- **HistoricalCheck** is a diagnostic reconstruction. AP uses the existing pre-measurement corrected trace, alternating extrema at the legacy 60% thresholds, nearest 20% rising sample, discrete descending thresholds and the first acquisition interval. It rounds the file means except BPM. The viewer uses the maximum adjacent rise, a local baseline and interpolated repolarization on the acquisition clock. Different beats can qualify. Ca rescales the viewer's discrete UPD and decay intervals to the first acquisition interval and rounds the file means. This isolates timing and rounding effects without redetecting beats. Neither check reproduces every historical preprocessing step.
- Current Ca AUC integrates each transient separately in RFU seconds from its own onset through Decay75. Some historical scripts used linear indexing into a multi-column waveform matrix, reading the first column during later beats. Review the source calculation before interpreting any AUC difference. Do not use the historical area to rescale current data.

These are recording-level comparisons. They do not measure peak sensitivity, specificity, ROI agreement, or physiological accuracy. Use the [independent protocol](INDEPENDENT.md) for blinded beat-level measurements and predefined limits. Keep recordings, reference workbooks, sessions and all comparison files private.
