# Waveform Viewer 1.0.0 | Verification and limitations

## Supported workflow

The source ZIP and MATLAB toolbox use the same analysis functions. The tested environment is Windows x64 with MATLAB R2025b Update 2, Signal Processing Toolbox and Image Processing Toolbox. ND2 import requires a JVM and OME Bio-Formats 8.5.0. See [installation and platform checks](ENVIRONMENT.md#installation-and-platform-checks).

| Check | Evidence and limits |
| --- | --- |
| Software regression | The [test suite](tests) covers signal processing, group assignment, review, recovery, reports and exports. It uses synthetic fixtures. |
| Analytic waveforms | In [72 synthetic traces](validation/README.md), all 576 expected peaks matched. Ca onset-to-peak errors reached at least 100 ms in 70 of 288 beats. Inspect onsets before interpreting UPD. |
| Historical reference tables | A local comparison matched 39 AP and 20 Ca recordings by filename. Different activation and timing rules affect agreement. See the [comparison procedure](validation/COMPILED.md). |
| Experimental Ca kinetics | [CK1](validation/CA_KINETICS.md) reports interpolated CaTD and rise time, plus a fitted decay time constant. Noise, missing crossings and rejected fits can change the set of observations contributing to a summary. |
| Installation | An isolated MATLAB profile tests installation on the same host. Independent verification on other systems, macOS, Linux and standalone MATLAB Runtime deployment remains open. |

The [independent comparison protocol](validation/INDEPENDENT.md) describes how to evaluate new recordings using blinded annotations and predefined limits. These checks do not establish clinical or biological accuracy.

## Practical limits

- AP detection requires at least 550 ms between peaks and a full 850 ms post-peak window. Inspect fast pacing and recording boundaries.
- Ca measurements use a uniform clock. Inspect irregular timing warnings and the original acquisition log.
- If the OME download fails, select **Use local ZIP...** with the intact official archive. The [setup instructions](README.md#set-up-the-nd2-reader) cover both routes.
- Test representative batches on your hardware. Large projects retain several processing stages in memory. No maximum batch size has been established.

## Sharing results

Full reports, project files and recovery logs may contain file paths or experimental identifiers. Review aggregate reports in the Redacted folder for small groups and identifying information before sharing. See the [sharing guide](USER_GUIDE.md#7-review-a-summary-before-sharing), [third-party notices](THIRD_PARTY_NOTICES.md) and [development tooling disclosure](CONTRIBUTING.md#review-tooling).
