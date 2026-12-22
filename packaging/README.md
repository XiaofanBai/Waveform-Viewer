# Build procedure

Use a reviewed checkout and a fresh output directory outside the source
tree. This procedure never publishes or installs the application.

1. Review packaging/files.txt and each permitted source file. The README
   includes two experimental waveform plots in docs/images. Check permission
   to share these figures before publication. Keep original ND2 recordings
   and private analysis files outside the distribution. Example data and
   validation results use synthetic signals.
   The release excludes the Bio-Formats JAR and wrappers. Run `setup_bioformats` before reader tests. The script checks common local
   path and address patterns in staged files. Inspect all assets
   manually, including nested metadata, before distribution.
2. From the source root run `python packaging/stage_release.py ../build`.
   The standard-library script creates Waveform_Viewer_1.0.0 and a ZIP.
   It uses fixed ZIP entry times for repeatability. Verify SHA256SUMS.txt
   against the staged files. Build only from a clean, freshly verified stage.
3. Change the MATLAB current folder to the staged root. Run the commands below.

```matlab
addpath('packaging')
output = build_app()
```

The [toolbox packaging API](https://www.mathworks.com/help/matlab/ref/matlab.addons.toolbox.packagetoolbox.html)
produces an MLTBX with the mode chooser registered through
[AppGalleryFiles](https://www.mathworks.com/help/matlab/ref/matlab.addons.toolbox.toolboxoptions.html).
On an authorized test machine, open the MLTBX in MATLAB and install it.
Launch Waveform Viewer from Apps or run start_Waveform_viewer. Verify
the guide, Java reader, examples, writable output location and uninstall
in a clean profile. Avoid duplicate source trees on the MATLAB path.
Only the source ZIP is intended as the editable archive.

## Experimental standalone target

The standalone prototype requires a separate build tree containing the reader, licenses and a distribution review. The GitHub edition lacks these build inputs. This calls [standaloneApplication](https://www.mathworks.com/help/compiler/compiler.build.standaloneapplication.html).
The build is unverified. Inspect dependency reports, relative paths within
ctfroot, JAR visibility, GUI lifetime, Excel output, Help content and
installation permissions. Include all required notices and review
distribution rights. Do not copy a MATLAB installation into the archive.

For an independently installed [MATLAB Runtime](https://www.mathworks.com/help/compiler/matlab-runtime.html)
use the release corresponding to the compiler and the same or a later
update. Run on a separate host without MATLAB, testing both modes on
authorized ND2 recordings and complete projects. Retain build logs,
installer version and checksums. No standalone executable is supplied.

## Publication checklist

- Keep the repository root at the level containing `start_Waveform_viewer.m`. Use Python 3.10 or newer for staging.
- Check author order, affiliations, citation metadata, notices and redistribution permissions for any new material.
- Run the [test suite](../README.md) and [installation checks](../ENVIRONMENT.md#installation-and-platform-checks). Record the tested commit and platform.
- Verify the staged file list and archive contents. The in-tree SHA256SUMS.txt covers the source files. The release asset SHA256SUMS.txt covers the separately built ZIP and MLTBX.
- Publish only approved artifacts from the tagged revision. Add a DOI to the citation only after one has been assigned.
