# Environment and dependencies

## Tested configuration

Windows x64, MATLAB 25.2.0.3055257 (R2025b Update 2), Signal Processing
Toolbox 25.2 and Image Processing Toolbox 25.2. The three MathWorks products
were identified by source dependency analysis. Peak detection, filtering
and image operations require the corresponding toolboxes. The GUI and
Bio-Formats need graphics and a working Java virtual machine. Use the
official OME Bio-Formats 8.5.0 distribution installed via **Install now** or `setup_bioformats`. A previously loaded Java
version may take precedence. Restart MATLAB with a clean path if versions
differ. This is a tested configuration, not a lower release bound.

From the source root, check the local installation in a fresh MATLAB session.

```matlab
ver
assert(usejava('jvm'))
addpath('ND2_Viewer')
setup_bioformats
which -all ND2_Viewer
which -all bfGetReader
[ready,readerVersion] = bfCheckJavaPath()
[files,products] = matlab.codetools.requiredFilesAndProducts('start_Waveform_viewer.m');
disp({products.Name})
```

Use writable local results locations with enough space for intermediate
files, TIFF-sized image buffers, plots and complete MAT projects. Large
sessions keep multiple processing stages in memory. No minimum memory or
maximum batch size is established. Use consistent locale, toolbox builds,
Java class path and input order when comparing results. Record installed
versions and keep the original acquisition metadata.

MATLAB Compiler is optional for build hosts only. It was unavailable in
the test installation. Python 3.10 or later with its standard library is
used only to stage releases. See [packaging](packaging/README.md).
Local analysis works offline. The optional reader download requires access to downloads.openmicroscopy.org. For offline installation, see the [reader setup](README.md#set-up-the-nd2-reader).
Network-mounted files must be readable as regular local files. macOS,
Linux, other releases, alternate JVM configurations and standalone
Runtime execution require separate verification.

## Installation and platform checks

The configuration above describes one Windows host. A new preferences
directory on that host still shares the operating system, MATLAB installation,
drivers and license. Track independent systems separately.

| Target | Evidence and limits |
| --- | --- |
| Windows x64, R2025b Update 2 | Development and regression environment. Repeat the clean installation checklist on a second computer. |
| macOS and Linux | No test results for these platforms. Verify Java, file case, rendering, output permissions and the ND2 reader on each host. |
| Standalone Runtime | No executable or Runtime result. The MATLAB toolbox requires a MATLAB installation. |

### Repeat on a clean target

1. Start a fresh MATLAB profile with no previous viewer or reader on the
   path. Record OS and CPU architecture, MATLAB release, toolboxes and JVM.
   Check `which -all start_Waveform_viewer` and `which -all bfGetReader`.
2. Use one installation route. Extract the source ZIP into a new folder
   or install the toolbox and open it through Apps. For the GitHub build,
   run `setup_bioformats` or pass an intact official 8.5.0 archive.
3. Restart MATLAB. For the source edition return to its root folder.
   Confirm exactly one viewer. Run the following synthetic check.

```matlab
root = fileparts(which('start_Waveform_viewer'));
addpath(fullfile(root,'packaging'))
result = check_installation()
```

4. The check exercises both modes, saves and reloads synthetic projects and
   writes full and reduced reports under the system temporary folder. It
   does not test the reader. Separately open approved AP and Ca recordings.
   Confirm file selection, timing, ROI, filtering, screenshots, PDF display,
   spreadsheet values and reopening a saved project. Inspect the Redacted
   folder and check the local processing log stays outside it.
5. For the source ZIP, also run `assertSuccess(runtests('tests'))` from
   the source root. For the toolbox route, uninstall that test copy,
   restart MATLAB and verify that its launcher is gone. The separately
   installed Bio-Formats reader has its own lifecycle.
6. Record outcomes by machine and route, including failures and skipped
   checks. A passing synthetic check alone cannot establish compatibility
   with a camera, file type, another OS or an independent computer.
