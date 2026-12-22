function files = apnd2_export_result( ...
        result, outputDirectory, imageBaseName, showCycleTraces, outputSelection)
%APND2_EXPORT_RESULT Export one processed recording as FIG, PNG, MAT and CSV.

arguments
    result struct
    outputDirectory (1, 1) string
    imageBaseName (1, 1) string = ""
    showCycleTraces (1, 1) logical = true
    outputSelection struct = struct()
end

outputSelection = nd2_individual_export_options(outputSelection);
if ~any(cell2mat(struct2cell(outputSelection)))
    error('APND2:NoIndividualOutputs', ...
        'Select at least one output for the individual ND2 export.');
end
if ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end
safeBaseName = regexprep(result.baseName, '[<>:"/\\|?*]', '_');
prefix = fullfile(char(outputDirectory), [safeBaseName '_AP']);
if strlength(imageBaseName) == 0
    imageBaseName = string(safeBaseName) + "_AP";
end
imageBaseName = nd2_sanitize_image_name(imageBaseName, ...
    string(safeBaseName) + "_AP");
if showCycleTraces
    figureMode = "traces";
else
    figureMode = "mean_only";
end

paths.mat = [prefix '_result.mat'];
paths.traceCsv = [prefix '_trace.csv'];
paths.beatsCsv = [prefix '_beats.csv'];
paths.roiFig = [prefix '_01_ROI.fig'];
paths.roiPng = [prefix '_01_ROI.png'];
paths.traceFig = [prefix '_02_Complete_Trace.fig'];
paths.tracePng = [prefix '_02_Complete_Trace.png'];
paths.fig = fullfile(char(outputDirectory), char(imageBaseName + ".fig"));
paths.png = fullfile(char(outputDirectory), char(imageBaseName + ".png"));
paths.robustMeanCsv = fullfile(char(outputDirectory), ...
    char(imageBaseName + "_robust_mean.csv"));
paths.traceWorkbook = [prefix '_Compiled APD Data.xlsx'];
files = struct();
outputNames = fieldnames(paths);
for outputIndex = 1:numel(outputNames)
    outputName = outputNames{outputIndex};
    if outputSelection.(outputName)
        files.(outputName) = paths.(outputName);
    end
end

if outputSelection.mat
    save(files.mat, 'result', '-v7.3');
end
if outputSelection.traceCsv
    if isfield(result,'traceNormalizationEnabled') && result.traceNormalizationEnabled
        traceTable = table(result.time, result.preNormalizationRawRFU, ...
            result.raw, result.baseline, result.corrected, ...
            100 * result.dff, result.normalized, ...
            'VariableNames', {'Time_s', 'PreNormalizationRaw_RFU', ...
            'Raw_Normalized', 'Baseline_Normalized', 'Corrected_Normalized', ...
            'DeltaF_F0_percent', 'AP_0_to_1'});
    else
        traceTable = table(result.time, result.raw, result.baseline, result.corrected, ...
            100 * result.dff, result.normalized, ...
            'VariableNames', {'Time_s', 'Raw_RFU', 'Baseline_RFU', 'Corrected_RFU', ...
            'DeltaF_F0_percent', 'Normalized_AP'});
    end
    writetable(traceTable, files.traceCsv);
end
if outputSelection.beatsCsv
    beatsTable = beatsExportTable(result);
    if isfield(result,'traceNormalizationEnabled') && result.traceNormalizationEnabled
        beatsTable.FluorescenceUnits = repmat("normalized units",height(beatsTable),1);
        beatsTable.TraceNormalizationScale_RFU = repmat( ...
            result.traceNormalizationScaleRFU,height(beatsTable),1);
    end
    if ~ismember('FluorescenceUnits',beatsTable.Properties.VariableNames)
        beatsTable.FluorescenceUnits = repmat("RFU",height(beatsTable),1);
    end
    writetable(beatsTable, files.beatsCsv);
end
if outputSelection.traceWorkbook
    apnd2_export_trace_workbook({result}, string(files.traceWorkbook));
end

if outputSelection.roiFig || outputSelection.roiPng
    fig = makeROIFigure(result, 'off');
    saveAndCloseFigure(fig, paths.roiFig, paths.roiPng, ...
        outputSelection.roiFig, outputSelection.roiPng);
end

if outputSelection.traceFig || outputSelection.tracePng
    fig = makeTraceFigure(result, 'off');
    saveAndCloseFigure(fig, paths.traceFig, paths.tracePng, ...
        outputSelection.traceFig, outputSelection.tracePng);
end

if outputSelection.fig || outputSelection.png
    [fig, cycleSummary] = makeResultFigure( ...
        result, 'off', imageBaseName, figureMode);
    cleanup = onCleanup(@() closeValidFigure(fig));
    if outputSelection.robustMeanCsv
        writeMeanCurveCsv(1000 * result.beatTime, cycleSummary.robustMean, ...
            files.robustMeanCsv);
    end
    saveAndCloseFigure(fig, paths.fig, paths.png, ...
        outputSelection.fig, outputSelection.png);
    clear cleanup
elseif outputSelection.robustMeanCsv
    robustMean = meanCurveWithoutFigure(result);
    writeMeanCurveCsv(1000 * result.beatTime, robustMean, files.robustMeanCsv);
end
end

function fig = makeROIFigure(result, visibility)
fig = figure('Visible', visibility, 'Color', 'w', ...
    'Name', [result.baseName ' | ROI'], 'NumberTitle', 'off', ...
    'Position', [80 80 1050 900]);
ax = axes(fig, 'Position', [0.08 0.08 0.84 0.82]);
imagesc(ax, result.preview);
axis(ax, 'image', 'off');
colormap(ax, gray(256));
hold(ax, 'on');
nd2_draw_roi_outline(ax, result.roiMask, 2.0);
if strcmpi(result.info.roiMode, 'full')
    roiTitle = sprintf('Legacy entire field: %.1f%% of pixels', ...
        result.info.roiPercent);
else
    roiTitle = sprintf('Optional automatic ROI: %.1f%% of pixels', ...
        result.info.roiPercent);
end
title(ax, roiTitle, 'Interpreter', 'none', 'FontSize', 14, ...
    'FontWeight', 'normal');
sgtitle(fig, result.baseName, 'Interpreter', 'none', 'FontSize', 17, ...
    'FontWeight', 'normal');
end

function fig = makeTraceFigure(result, visibility)
fig = figure('Visible', visibility, 'Color', 'w', ...
    'Name', [result.baseName ' | Complete AP trace'], 'NumberTitle', 'off', ...
    'Position', [55 90 1500 850]);
ax = axes(fig, 'Position', [0.075 0.12 0.88 0.76]);
yyaxis(ax, 'left');
normalizedTrace = isfield(result,'traceNormalizationEnabled') && ...
    result.traceNormalizationEnabled;
if normalizedTrace
    rawLabel = 'Normalized raw fluorescence';
    leftAxisLabel = 'Normalized fluorescence';
else
    rawLabel = 'Raw RFU';
    leftAxisLabel = 'RFU';
end
rawLine = plot(ax, result.time, result.raw, ...
    'Color', [0.42 0.47 0.55], 'LineStyle', '-', 'LineWidth', 1.2, ...
    'DisplayName', rawLabel);
hold(ax, 'on');
baselineLine = plot(ax, result.time, result.baseline, ...
    'Color', [0.90 0.28 0.18], 'LineStyle', '-', 'LineWidth', 1.8, ...
    'DisplayName', 'Bleach baseline');
ylabel(ax, leftAxisLabel);
yyaxis(ax, 'right');
correctedLine = plot(ax, result.time, 100 * result.dff, ...
    'Color', [0.04 0.40 0.88], 'LineStyle', '-', 'LineWidth', 2.0, ...
    'DisplayName', '\DeltaF/F_0');
hold(ax, 'on');
if ~isempty(result.peakIndices)
    peakLine = plot(ax, result.peakTimes, ...
        100 * result.dff(result.peakIndices), 'o', ...
        'Color', [0.90 0.12 0.12], ...
        'MarkerFaceColor', [0.90 0.12 0.12], ...
        'MarkerSize', 5.5, 'DisplayName', 'AP peaks');
    legendHandles = [rawLine baselineLine correctedLine peakLine];
else
    legendHandles = [rawLine baselineLine correctedLine];
end
ylabel(ax, '\DeltaF/F_0 (%)');
xlabel(ax, 'Time (s)');
grid(ax, 'off');
box(ax, 'on');
set(ax, 'FontName', 'Arial', 'FontSize', 12, 'LineWidth', 1.1, ...
    'TickDir', 'in');
title(ax, sprintf('Complete AP trace: %d beats, %s bpm', ...
    result.summary.beatsDetected, ...
    formatNumber(result.summary.beatRate_bpm, 1)), ...
    'Interpreter', 'none', 'FontSize', 14, 'FontWeight', 'normal');
sgtitle(fig, result.baseName, 'Interpreter', 'none', 'FontSize', 17, ...
    'FontWeight', 'normal');
legend(ax, legendHandles, 'Location', 'best', 'FontSize', 10, 'Box', 'on');
end

function beatsTable = beatsExportTable(result)
beatsTable = result.perBeat;
selected = false(height(beatsTable), 1);
nCycles = size(result.beatMatrix, 2);
cycleMask = false(1, nCycles);
if nCycles > 0
    cycleMask = all(isfinite(result.beatMatrix), 1);
end
if isfield(result, 'selectedBeatMask') && numel(result.selectedBeatMask) == nCycles
    cycleMask = cycleMask & logical(result.selectedBeatMask(:)');
end
sourceBeatIndices = (1:nCycles)';
if isfield(result, 'alignmentBeatIndices') && ...
        numel(result.alignmentBeatIndices) == nCycles
    sourceBeatIndices = round(result.alignmentBeatIndices(:));
end
sourceBeatIndices = sourceBeatIndices(cycleMask);
sourceBeatIndices = sourceBeatIndices(isfinite(sourceBeatIndices) & ...
    sourceBeatIndices >= 1 & sourceBeatIndices <= height(beatsTable));
selected(unique(sourceBeatIndices)) = true;
groupIncluded = true;
if isfield(result, 'groupIncluded')
    groupIncluded = logical(result.groupIncluded);
end
beatsTable.SelectedAfterCycleScreen = selected;
beatsTable.IncludedInFinalAnalysis = selected & groupIncluded;
end

function [fig, cycleSummary] = makeResultFigure( ...
        result, visibility, imageTitle, figureMode)
cycles = outputCycles(result);
totalCount = size(result.beatMatrix, 2);
selectedCount = retainedCycleCount(result);
outputCount = size(cycles, 1);
alignmentLabel=apnd2_alignment_label(result);
if nargin < 3 || strlength(string(imageTitle)) == 0
    heading = sprintf('ND2 Optical AP Cycle Comparison | %s | Alignment: %s', ...
        result.baseName, alignmentLabel);
else
    heading = char(string(imageTitle));
end
if strcmp(cycleOutputMode(result), 'per_file_mean')
    subtitle = sprintf(['%s-aligned optical AP at %s bpm | %d/%d cycles ' ...
        'retained -> %d per-file mean curve'], ...
        alignmentLabel,formatNumber(result.summary.beatRate_bpm, 1), selectedCount, ...
        totalCount, outputCount);
else
    subtitle = sprintf(['%s-aligned optical AP at %s bpm | %d/%d cycles ' ...
        'retained individually'], alignmentLabel,formatNumber(result.summary.beatRate_bpm, 1), ...
        selectedCount, totalCount);
end
cycleGroups = repmat("Recording", size(cycles, 1), 1);
grouping = struct('labels', string(result.baseName), ...
    'groupNumbers', 1, 'groupNames', "Recording", ...
    'groupColors', [0.122 0.467 0.706], 'meanMode', "pooled", ...
    'showTraceCountInLegend', false, 'figureMode', string(figureMode));
[fig, cycleSummary] = nd2_make_grouped_cycle_figure( ...
    cycles, 1000 * result.beatTime, cycleGroups, grouping, ...
    heading, subtitle, visibility, string(figureMode) == "traces");
end

function count = retainedCycleCount(result)
nCycles = size(result.beatMatrix, 2);
validMask = false(1, nCycles);
if nCycles > 0
    validMask = all(isfinite(result.beatMatrix), 1);
end
selectedMask = validMask;
if isfield(result, 'selectedBeatMask') && ...
        numel(result.selectedBeatMask) == nCycles
    selectedMask = validMask & logical(result.selectedBeatMask(:)');
end
count = sum(selectedMask);
end

function mode = cycleOutputMode(result)
mode = 'individual';
if isfield(result, 'cycleOutputMode') && ~isempty(result.cycleOutputMode)
    mode = char(string(result.cycleOutputMode));
end
end

function textValue = formatNumber(value, decimals)
if isfinite(value)
    textValue = sprintf(['%.' num2str(decimals) 'f'], value);
else
    textValue = 'N/A';
end
end

function cycles = outputCycles(result)
cycles = result.beatMatrix';
if isfield(result, 'selectedBeatMatrix')
    cycles = result.selectedBeatMatrix';
end
end

function robustMean = meanCurveWithoutFigure(result)
cycles = outputCycles(result);
cycleCount = size(cycles, 1);
cycles = double(cycles);
timeMs = double(result.beatTime(:)');
if size(cycles, 2) ~= numel(timeMs) && size(cycles, 1) == numel(timeMs)
    cycles = cycles';
end
if size(cycles, 2) ~= numel(timeMs) || size(cycles, 1) ~= cycleCount
    error('APND2:GroupedCycleSizeMismatch', ...
        'Each AP cycle must have one group label and one value per time point.');
end
cycles = cycles(all(isfinite(cycles), 2), :);
if isempty(cycles)
    error('APND2:NoCycles', 'There are no finite AP cycles to plot.');
end
robustMean = nd2_robust_cycle_summary(cycles, 0.20);
end

function saveAndCloseFigure(fig, figPath, pngPath, saveFig, savePng)
cleanup = onCleanup(@() closeValidFigure(fig));
if saveFig
    savefig(fig, figPath);
end
if savePng
    exportgraphics(fig, pngPath, 'Resolution', 180);
end
clear cleanup
end

function writeMeanCurveCsv(timeMs, robustMean, csvPath)
Time_ms = double(timeMs(:));
RobustMean_NormalizedFluorescence = double(robustMean(:));
if numel(Time_ms) ~= numel(RobustMean_NormalizedFluorescence)
    error('APND2:MeanCurveSizeMismatch', ...
        'The final mean curve must contain one value for every time point.');
end
curveTable = table(Time_ms, RobustMean_NormalizedFluorescence);
writetable(curveTable, csvPath);
end

function closeValidFigure(fig)
if isgraphics(fig)
    close(fig);
end
end
