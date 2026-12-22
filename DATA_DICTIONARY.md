# Waveform Viewer 1.0.0 | Data dictionary

Use the analysis mode, measurement recipe, normalization setting and file
scope together. This page covers the current AP lab v1 and Ca measurements.
Check the saved recipe before pooling older projects. Existing names remain
available for scripts. Blank or NaN indicates an unavailable measurement.

## Timing and shape

| Field | Unit | Interpretation |
| --- | --- | --- |
| PeakIndex, OnsetIndex | sample | One-based index into the processed signal. Use sourceFrameIndices to recover the original frame. |
| PeakTime_s, OnsetTime_s | s | Coordinates on the analysis clock. AP keeps trimmed time coordinates. Ca starts at one median interval. |
| PeakTime_ms, peakTime_ms, Excel PeakTime | ms | Duration above 80% amplitude. AP uses interpolated crossings. Ca uses discrete samples. |
| Upstroke10_90_ms, Upstroke_ms, UPD_ms, Excel UPD | ms | AP lab v1 activation to peak or Ca onset to peak. For Ca the separate CK1 Rise10_90_ms uses interpolated crossings. |
| OnsetToPeak_ms, ReviewedUPD_ms | ms | Calibration source-beat UPD. ReviewedUPD_ms is available only for retained Ca beats with confirmed onsets. |
| APD30/50/80/90 | ms | From AP activation to the first interpolated post-peak crossings of 70/50/20/10% remaining. |
| Decay30/50/75 | ms | From the Ca segment maximum to the first samples at or below 70/50/25% remaining. |
| Ca TotalWidth, TotalWidth_frames | frames | Excel TotalWidth and the frame field include both bracketing troughs. |
| Ca TotalWidth_ms | ms | Elapsed trough interval. Subtract one from the inclusive count before multiplying by the median interval in ms. |
| AP TotalWidth, TotalWidth_ms | ms | Lab v1 activation to next measured activation. The last interval is missing. Check Analysis metadata for older recipes. |
| AP TotalWidth_frames | frame intervals | Difference between consecutive activation indices. |
| BPM, BeatRate_bpm | beats/min | Rate derived from peak spacing. Check for missed peaks and false detections. |

For example, two Ca troughs at frames 10 and 30 span 21 inclusive frames
and 20 intervals. At 5 ms per frame the elapsed width is 100 ms. Use
per-beat values for conversions. Rounded workbook means can lose precision.

## Fluorescence and scaling

The intensity unit below is RFU with full-trace normalization off. When
enabled, the signed trace is divided by its maximum absolute magnitude.
The intensity unit becomes a normalized unit even in legacy measurement
fields ending in _RFU. Read FluorescenceUnits and TraceNormalizationScale_RFU
in CSV and the Analysis metadata sheet in Excel. PreNormalizationRaw_RFU
and the RFU scale itself retain their original units. The choice of Ca
curve display scale is independent of full-trace normalization.

| Field | Unit | Interpretation |
| --- | --- | --- |
| Amp, Amplitude_RFU | intensity | AP peak minus the local baseline. |
| Ca_Amp, CaAmplitude_RFU | intensity | Maximum corrected fluorescence in the trough-to-trough segment. |
| f0, F0_RFU | intensity | Fitted baseline at the first AP local baseline index or first retained Ca trough. |
| AUC, AUC_RFU_s, auc_RFU_s | intensity times s | Trapezoidal integral of corrected Ca signal from measurement onset through Decay75. The tail after Decay75 is omitted. |
| DVDT, DCADT, Max_dFdt_RFU_per_s, Max_dCadt_RFU_per_s | intensity/s | Maximum rising rate on the mode-specific filtered signal. |
| Max_dFFdt_per_s | 1/s | Rate divided by F0. |
| Amplitude_dFF, delF_f0, DeltaF_F0 | ratio | Amplitude divided by F0. Check the sign and magnitude of F0. |
| Amplitude_dFF_percent | % | Amplitude ratio multiplied by 100. |
| Noise-to-Signal Ratio | ratio | Standard deviation of raw minus smoothed signal divided by the reported mean amplitude. |

## Scope and audit fields

- Excel values summarize the source beats specified by the workbook.
  The Ca workbook rounds frame counts and several other summaries,
  including AUC when full-trace normalization is off. Use the beat table
  for unrounded measurements.
- The suffix _std denotes standard deviation. CV is SD divided by the
  corresponding mean. Workbook durations are uncorrected for heart rate.
- The JSON timingAudit records interval counts, the median, the maximum
  relative deviation in percent and the 1% review threshold. The JSON
  peakAudit records rejected AP candidate indices on the trimmed trace.
  Neither flag changes retention. Earlier projects may lack these fields.
- Individual export status uses the one-based input SourceIndex.
  SKIPPED denotes an empty slot. FAILED indicates an attempted export error.
  Only EXPORTED indicates completion of the selected outputs.

See METHODS.md for the full measurement rules and USER_GUIDE.md for review steps.

## Experimental Ca kinetics (CK1)

See [definitions, fit guards and validation](validation/CA_KINETICS.md).

| Key | Unit | Meaning |
| --- | --- | --- |
| CaTD30_ms, CaTD50_ms, CaTD75_ms | ms | Interpolated 5% rise to 70%, 50% and 25% remaining. |
| Rise10_90_ms | ms | Interpolated rising 10% to 90% interval. |
| CaOnset5_s, Rise10_s, Rise90_s | s | Crossing coordinates on the uniform Ca analysis clock. |
| Tau_ms | ms | Free-offset single-exponential time constant. Missing on fit failure. |
| TauStart_s, TauEnd_s, TauSamples | s, s, count | Native first and last fit samples and sample count. |
| TauR2, TauNRMSE, TauOffsetFraction, TauScaleFraction | unitless | Fit quality and parameters on the local normalized signal. |
| KineticsQC, TauStatus | text | Crossing advisories and fit status for each beat. |
| KineticsReview_N, endpoint suffix _N | beats | Flagged beats and finite contributing beats, respectively. |
