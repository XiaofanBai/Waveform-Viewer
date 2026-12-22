<p align="center">
  <img src="docs/images/waveform.png" width="64" height="64" alt="">
</p>

<h1 align="center">Waveform Viewer</h1>

<p align="center"><strong>Version 1.0.0 · Experimental Ca kinetics CK1 · For research use only</strong></p>

<p align="center">
  <strong>Compare optical action potentials and calcium transients across experimental groups.</strong><br>
  Analyze Nikon ND2 recordings in MATLAB, review individual beats and trace each result back to its source.
</p>

<p align="center">
  <a href="CHANGELOG.md"><img src="docs/images/version.png" height="26" alt="Version 1.0.0"></a>
  <a href="ENVIRONMENT.md"><img src="docs/images/matlab.png" height="26" alt="Tested with MATLAB R2025b"></a>
  <a href="LICENSE.md"><img src="docs/images/license.png" height="26" alt="License GPL-2.0-or-later"></a>
</p>

<p align="center">
  <a href="#installation">Installation</a> &nbsp;·&nbsp;
  <a href="#quick-start">Quick start</a> &nbsp;·&nbsp;
  <a href="USER_GUIDE.md">User guide</a> &nbsp;·&nbsp;
  <a href="#example-analysis-results">Example results</a> &nbsp;·&nbsp;
  <a href="#how-to-cite-this-software">How to cite</a>
</p>

![Optical action potentials from two ND2 recordings. Mean APD80 was 242.9 ms for DMSO and 405.0 ms for Yoda1 at 5 µM.](docs/images/optical-ap.png)

![Calcium transients from two ND2 recordings. Mean Decay75 was 476.6 ms at Baseline and 446.5 ms with ISO at 300 nM.](docs/images/calcium-transients.png)

*Experimental ND2 recordings, one per condition. Each bold trace is the individual cycle closest to the pointwise median for that recording.* [How to read these figures](#example-analysis-results)

## Key features

[Experimental Ca kinetics](validation/CA_KINETICS.md) includes CaTD30/50/75, 10–90% rise, decay tau and per-beat review. Check high-noise traces carefully. Independent biological validation is pending.

| Task | What you can do |
| --- | --- |
| Organize an experiment | Group ND2 files by condition, copy nested subgroups and match filenames with keywords. Screen each final subgroup separately. |
| Check the signal | Inspect the region of interest, fluorescence trace, bleaching baseline, detected peaks and aligned cycles side by side. |
| Measure timing | Measure APD30, APD50, APD80 and APD90 for optical action potentials (AP). For calcium (Ca), inspect onset-to-peak time and Decay30, Decay50 and Decay75. |
| Review exclusions | Adjust screening limits, override individual decisions and see which filters excluded each recording. |
| Compare groups | Give equal weight to each recording or each cycle. Highlight the retained curve closest to the pointwise median or plot the arithmetic mean. |
| Reuse results | Recover an interrupted batch, reopen a saved project or combine previous selections with new recordings before export. |

## Installation

For the MATLAB Apps tab, choose **Waveform_Viewer_1.0.0.mltbx** from the release assets. For the example scripts, tests and editable code, choose **Waveform_Viewer_1.0.0.zip**. Install one copy only. The [synthetic demo](#try-the-demo-without-nd2-files) runs without an ND2 reader.

**Tested on Windows x64 with MATLAB R2025b Update 2**, Signal Processing Toolbox and Image Processing Toolbox. ND2 import requires a separate one-time installation of OME Bio-Formats 8.5.0. See [environment and dependencies](ENVIRONMENT.md) for checks and platform details.

| Choose one | Launch Waveform Viewer |
| --- | --- |
| **MATLAB toolbox** | Open `Waveform_Viewer_1.0.0.mltbx` in MATLAB, install it and select **Waveform Viewer** in the Apps tab. |
| **Source folder** | Extract the source ZIP or clone the repository. Set MATLAB's Current Folder to the directory containing `start_Waveform_viewer.m` and run `start_Waveform_viewer`. Choose this route for the demo below. |

### Set up the ND2 reader

On first launch, choose **Install now** to download Bio-Formats from OME. Waveform Viewer checks the archive and reader files against pinned SHA-256 hashes. **Later** opens the viewer for saved projects. Starting an ND2 batch checks again.

**Offline or behind a firewall?** Download the [official 8.5.0 bfmatlab.zip](https://downloads.openmicroscopy.org/bio-formats/8.5.0/artifacts/bfmatlab.zip) on a connected computer. Copy it intact, choose **Use local ZIP...** and select the file. The installer uses the current MATLAB preferences folder. [Reader details and troubleshooting](THIRD_PARTY_NOTICES.md#ome-bio-formats-850)

For command-line installation, run one of the following from MATLAB.

```matlab
setup_bioformats                         % Download from OME
% setup_bioformats('path/to/bfmatlab.zip') % Offline alternative
```

Choose AP, Ca or **Open Existing Project** on the welcome page.

<p align="center">
  <img src="docs/images/welcome.png" width="640" alt="Waveform Viewer welcome page with Action potentials, Calcium transients and Open Existing Project">
</p>

## Quick start

### Try the demo without ND2 files

Run these commands from the source folder. The demo opens a completed AP project with four synthetic recordings in two groups.

```matlab
addpath('ND2_Viewer','examples','validation')
[project, results] = wv_demo("ap");
disp(results{1}.perBeat)
disp(project)
```

Select **Synthetic_Short_1** and **Synthetic_Long_3** in turn. Compare their aligned cycles and APD80 values. Run `wv_demo("calcium")` to repeat the comparison for Ca. The demo uses a placeholder image and skips interactive screening. [Follow the full walkthrough](examples/README.md)

### Analyze your own recordings

1. **Group.** Choose AP or Ca, open **Analysis workspace** and select **Add ND2 files**. Assign each recording to a final subgroup.
2. **Process.** In **Setup & processing**, check the region of interest, signal polarity and filtering limits. Verify the frame interval against the acquisition settings.
3. **Screen.** Choose **Cycle selection methods**. Review each subgroup and click a curve to change its inclusion. The default gives each file equal weight by averaging up to five complete cycles before screening.
4. **Export.** Choose **Export results** and keep **Complete project** checked. Use **Open session** to revisit selections or change figure colors without rereading the ND2 files.

### Compare historical measurements

Use **Review > Compare compiled measurements...** with legacy APD or CAL workbooks. Separate results show current measurements and a historical timing check. The AP activation rules differ. See the [file comparison guide](validation/COMPILED.md) before interpreting differences. For calcium recordings use **Review > Show Ca peak threshold** to inspect low peaks and **Review > Review Ca onsets...** to check ambiguous rises.

## Example analysis results

The figures above show normalized fluorescence from four experimental ND2 recordings. Each value is the mean ± sample SD of measurements on individual cycles **within one recording**. These examples illustrate waveform analysis. They do not establish a treatment effect.

| Signal | Condition | Recording | Cycles | Measurement | Mean ± SD |
| --- | --- | --- | ---: | --- | ---: |
| [AP](docs/images/optical-ap.png) | DMSO | 019 | 5 | APD80 | 242.9 ± 3.6 ms |
| AP | Yoda1 5 µM | 002 | 5 | APD80 | 405.0 ± 6.4 ms |
| [Ca](docs/images/calcium-transients.png) | Baseline | S2 · Baseline · 003 | 3 | Decay75 | 476.6 ± 5.8 ms |
| Ca | ISO 300 nM | S2 · ISO 300 nM · 003 | 3 | Decay75 | 446.5 ± 5.8 ms |

- **AP** traces align at the maximum upstroke slope. APD80 runs from activation to 80% repolarization.
- **Ca** traces align at 5% of the rising amplitude. Decay75 runs from the peak until the signal has fallen by 75% of its local range.

<details>
<summary><strong>Why do both calcium recordings have an SD of 5.8 ms?</strong></summary>

The two S2 recordings share the sequence number 003. The ISO recording
has an additional treatment label in its filename. Baseline is the recording
without that label. Both rows were recomputed from their own ND2 files
using the entire field, positive polarity and the default extraction settings.

| Recording | Decay75 intervals from peak to crossing | Median frame interval | Sample SD |
| --- | --- | ---: | ---: |
| S2 · Baseline · 003 | 48, 48, 47 | 9.9980 ms | 5.7724 ms |
| S2 · ISO 300 nM · 003 | 45, 44, 45 | 9.9968 ms | 5.7717 ms |

In both recordings two cycles have the same duration and one is shorter by
one frame. Both sample SDs round to 5.8 ms. The table uses unrounded
per-cycle measurements and the sample denominator of two.

</details>

The experimental ND2 files are excluded from the distribution. The [synthetic demo](#try-the-demo-without-nd2-files) exercises the workflow with separate, generated signals.

<details>
<summary><strong>Reproduce the synthetic demo results from exported CSV files</strong></summary>

Each demo generates four synthetic recordings at 200 Hz. The table shows the first recording in each group.

| Synthetic recording | Mean APD80 | Mean Ca Decay75 |
| --- | ---: | ---: |
| `Synthetic_Short_1` | 253.3 ms | 182.0 ms |
| `Synthetic_Long_3` | 380.7 ms | 301.0 ms |

Run each demo separately. In **Export results**, select **Model calibration** and save each export in its own folder. Set MATLAB's Current Folder to the export folder containing `Calibration`, then run the code below for each mode.

```matlab
folder = 'Calibration';
records = readtable(fullfile(folder,'recordings.csv'));
samples = readtable(fullfile(folder,'waveforms.csv'));
beats = readtable(fullfile(folder,'beats.csv'));

metric = 'APD80_ms';
if ismember('Decay75_ms',beats.Properties.VariableNames)
    metric = 'Decay75_ms';
end

figure
hold on
for id = [1 3]
    name = string(records.Recording(records.RecordingID == id));
    rows = samples.RecordingID == id & samples.Curve == 1;
    plot(samples.Time_ms(rows),samples.Signal(rows),'DisplayName',name)
    values = beats.(metric)(beats.RecordingID == id);
    fprintf('%s  %s  %.1f ms\n',name,metric,mean(values))
end
xlim([-100 600])
xlabel('Time from alignment (ms)')
ylabel('Normalized fluorescence')
legend show
```

The plot uses the demo's per-file means. Use `recordings.csv` to look up the recording IDs, alignment and units for other projects. See the [calibration data dictionary](CALIBRATION.md).

</details>

> **For research use only.** Normalized fluorescence is unitless. Absolute voltage and intracellular calcium concentration require independent calibration. Before reporting Ca UPD, confirm individual markers through **Review > Review Ca onsets**. Use only confirmed beats. See the [independent comparison protocol](validation/INDEPENDENT.md), [methods](METHODS.md) and [synthetic validation](validation/README.md).

## Documentation

| Resource | Contents |
| --- | --- |
| [User guide](USER_GUIDE.md) · [Demo](examples/README.md) | Group matching, filters, manual review, recovery and project import |
| [Measurement methods](METHODS.md) · [Data dictionary](DATA_DICTIONARY.md) · [Validation](validation/README.md) | Timing definitions, units, known limitations and synthetic test results |
| [Export formats](CALIBRATION.md) | Optical waveforms, source beats, quality flags and metadata for model calibration |
| [Environment](ENVIRONMENT.md) · [Build instructions](packaging/README.md) | MATLAB dependencies, reader checks and packaging |
| [Change log](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Verification and limitations](RELEASE_REVIEW.md) | Version history, contribution guidelines and release checks |

Every batch includes `Analysis_Report.pdf` and `Analysis_Report.json` with settings and recording decisions. Export figures as PNG, editable FIG or vector PDF. Grouped batch metrics include a CSV and an Excel workbook with one sheet per group. Keep the full batch private. The **Redacted** subfolder contains separate aggregate PDF, JSON and text summaries. Review small groups and sharing permissions first. See the [sharing guide](USER_GUIDE.md#7-review-a-summary-before-sharing).

<details>
<summary><strong>Run the automated tests and synthetic validation</strong></summary>

From the source folder, run the following in MATLAB.

```matlab
addpath('ND2_Viewer','validation')
tests = runtests('tests');
assertSuccess(tests)
destination = string(tempname);
[cases, measurements] = run_validation(destination);
disp(destination)
```

</details>

## Data availability

The [demo](examples/README.md) and [benchmarks](validation/README.md) use synthetic signals. The two figures above show experimental recordings shared with permission. The distribution excludes the original ND2 files, reference workbooks and saved laboratory sessions.

## How to Cite This Software

We strongly recommend citing Waveform Viewer in publications, preprints and presentations. Include the version you used.

> Bai, X., Marquez, E., Huebsch, N., Khokhlova, A., & Silva, J. (2026). *Waveform Viewer* (Version 1.0.0) [Computer software]. Silva Lab, Washington University in St. Louis.

Use [CITATION.cff](CITATION.cff), **Help → How to Cite** or the last page of the PDF analysis report. Citation is voluntary.

## Developers and acknowledgments

**Xiaofan Bai, Erica Marquez, Nathaniel Huebsch, Anastasia Khokhlova, and Jonathan Silva**  
Silva Lab · Department of Biomedical Engineering · Washington University in St. Louis

Waveform Viewer uses Bio-Formats from the Open Microscopy Environment to read Nikon ND2 files. See [third-party notices](THIRD_PARTY_NOTICES.md) for component versions and attribution.

## License

The original Waveform Viewer code is available under the **GNU General Public License, version 2 or later** ([GPL-2.0-or-later](LICENSE.md)). See the [full GPL v2 text](COPYING.txt). Third-party software and the Silva Lab logo retain their own terms.

The [provenance record](THIRD_PARTY_NOTICES.md) lists confirmed permissions and upstream notices. See the [build instructions](packaging/README.md) to reproduce a source package.
