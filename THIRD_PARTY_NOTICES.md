# Third-party notices

## Silva Lab logo

The welcome page uses the supplied Silva Lab logo in ND2_Viewer/silva_lab.png.
The project maintainer confirmed permission for public GitHub use of the
Silva Lab logo, both README experimental plots and the laboratory AP and
Ca code. This scope covers the supplied assets. No raw ND2 data or
permission to reuse the logo as a separate brand is supplied.

## OME Bio-Formats 8.5.0

Waveform Viewer reads Nikon ND2 files through [OME Bio-Formats](https://www.openmicroscopy.org/bio-formats/).
The GitHub source ZIP and MATLAB toolbox exclude the OME JAR and MATLAB wrappers.
Choose **Install now** at startup or run `setup_bioformats` to install them separately. See [OME licensing information](https://www.openmicroscopy.org/licensing/),
[release sources](https://downloads.openmicroscopy.org/bio-formats/8.5.0/artifacts/bioformats-8.5.0.zip),
original wrapper headers and embedded notices for the reader and its components.
Please acknowledge OME Bio-Formats and report the version used.

- [Official MATLAB archive](https://downloads.openmicroscopy.org/bio-formats/8.5.0/artifacts/bfmatlab.zip)
- [OME SHA-256 list](https://downloads.openmicroscopy.org/bio-formats/8.5.0/artifacts/SHASUMS)
- Archive SHA-256 `7acc8148580685cc7bcac6fcd21e49e4e3a76cf5056ff6d5281a5eca42e47462`
- Reader SHA-256 `c6e60665d53a334b66e4d635340151f403dfe57a64704c573dd4c03b873befb9`

The installation is stored under `fullfile(prefdir,'WaveformViewer','BioFormats-8.5.0','bfmatlab')`.
Rerun setup to check all 15 files. An existing installation is never overwritten.
If verification fails, restart MATLAB, move that reader folder aside and reinstall.
Use a fresh MATLAB session without other reader versions. To uninstall, close MATLAB
and remove only the versioned reader directory if no other installation uses it.
Uninstalling the toolbox leaves this separately installed dependency intact.
Keep the dependency directory outside the source upload and release assets.

## Other software and method provenance

MATLAB, toolboxes, MATLAB Compiler and MATLAB Runtime are MathWorks
products under their own terms. No MathWorks installation or Runtime
is supplied. Confirm deployment permissions before distribution.

### Laboratory sources and published methods

- The current AP implementation in apnd2_measure_v1.m adapts the laboratory
  v1_process_folder.m, recipe 1.1.0. apnd2_v1_adapter.m supplies its inputs
  and maps measured values to viewer fields. The original script describes
  a MATLAB translation of a Python workflow. Its header does not establish
  individual authorship. The project records this as a lab contribution.
- The historical Calcium_time_avg_separate12_3.m and apd_time_avg_separate16_3.m
  headers include credits for Daniel Simmons and David Schuftan and cite
  earlier code by Laughner et al. (2012). The viewer preserves the legacy
  calcium methodology in cand2_analyze_trace.m. The current AP endpoint
  implementation follows the separate lab v1 recipe above. The optional historical AP diagnostic follows the earlier amplitude-based method. The shared legacy extrema routine is in wv_legacy_extrema.m.
- The spatial filtering and integer-pass convention in nd2_process.m follow CMOSconverter12_Auto.m.
- Vincent Mazet's [BACKCOR](https://www.mathworks.com/matlabcentral/fileexchange/27429-background-correction)
  provides the numerical baseline method adapted in both analyzers.
  The laboratory backcor.m matches the source in File Exchange 1.4.0
  (12 November 2012 revision). See the [original notice](docs/licenses/BACKCOR.txt)
  and Mazet, Carteret, Brie, Idier and Humbert (2005), *Background removal
  from spectra by designing and minimising a non-quadratic cost function*,
  Chemometrics and Intelligent Laboratory Systems 76(2).
- The AP recipe reproduces peak selection and tie ordering from
  [SciPy 1.13](https://github.com/scipy/scipy/tree/v1.13.0/scipy/signal)
  and ports sorting routines from [NumPy 1.26.4](https://github.com/numpy/numpy/tree/v1.26.4/numpy/core/src/npysort).
  The NumPy quicksort source credits Charles R. Harris for the original
  numarray sorting code. Retain the [NumPy notice](docs/licenses/NumPy.txt)
  and [SciPy notice](docs/licenses/SciPy.txt) with source and binary copies.

These credits identify method and code provenance. The software citation
is maintained separately. No vendor or institutional endorsement is implied.
