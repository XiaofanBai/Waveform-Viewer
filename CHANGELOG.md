# Change log

## 1.0.0 — MATLAB research release

### Analysis and review

- Analyze optical action potentials and Ca transients from ND2 recordings with separate measurement settings and a shared viewer.
- Group recordings by condition, screen final subgroups and compare individual cycles or per-file means.
- Inspect ROI coverage, reference fluorescence, AP peak rejection and irregular Ca timing. Confirm Ca onset markers and export reviewed UPD.
- Inspect experimental CK1 CaTD30/50/75, 10–90% rise time and decay tau with fit diagnostics. See [limitations](validation/CA_KINETICS.md).

### Installation and reproducibility

- Launch AP, Ca and saved projects from `start_Waveform_viewer`. Existing users of separate shortcuts can use this single entry point.
- Check for Bio-Formats 8.5.0 at startup and before processing. Support verified online and offline installation.
- Save recovery checkpoints, screening decisions, complete projects and PDF and JSON reports. Share reviewed aggregate summaries separately.
- Include synthetic examples, tests, validation results and a [historical comparison workflow](validation/COMPILED.md).

### Export compatibility

- Removed Fridericia-corrected (COR) fields and their CVs from AP and Ca workbooks. Import by column name. Retained CVs precede Noise-to-Signal Ratio and Exclusion reason.
- Include definitions and measurement metadata in Excel. Create grouped workbook companions for batch CSV exports and export plot data alongside panel images.
- Record skipped and failed individual exports and use a separate folder for each run.

The laboratory AP v1.1.0 recipe and legacy Ca definitions are unchanged. See [verification and limitations](RELEASE_REVIEW.md) before interpreting results.
