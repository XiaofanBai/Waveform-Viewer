function files = cand2_export_result( ...
        result, outputDirectory, imageBaseName, showCycleTraces, outputSelection)
%CAND2_EXPORT_RESULT Export one processed Ca recording as figures and data.

arguments
    result struct
    outputDirectory (1, 1) string
    imageBaseName (1, 1) string = ""
    showCycleTraces (1, 1) logical = true
    outputSelection struct = struct()
end

outputSelection = nd2_individual_export_options(outputSelection);
if ~any(cell2mat(struct2cell(outputSelection)))
    error('CAND2:NoIndividualOutputs', ...
        'Select at least one output for the individual ND2 export.');
end
if ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end
safeBaseName = regexprep(result.baseName, '[<>:"/\\|?*]', '_');
prefix = fullfile(char(outputDirectory), [safeBaseName '_Ca']);
if strlength(imageBaseName) == 0
    imageBaseName = string(safeBaseName) + "_Ca";
end
imageBaseName = nd2_sanitize_image_name(imageBaseName, ...
    string(safeBaseName) + "_Ca");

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
paths.traceWorkbook = [prefix '_Compiled CAL Data.xlsx'];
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
if outputSelection.traceCsv || outputSelection.beatsCsv
    normalizedTrace = isfield(result,'traceNormalizationEnabled') && ...
        logical(result.traceNormalizationEnabled);
end
if outputSelection.traceCsv
    [outputScale,~,~]=cand2_output_info(result);
    if normalizedTrace
        traceTable = table(result.time, result.preNormalizationRawRFU, ...
            result.raw, result.medianFiltered, result.smoothed, ...
            result.baseline, result.corrected, 100*result.dff, ...
            result.normalized, ...
            'VariableNames', {'Time_s','PreNormalizationRaw_RFU', ...
            'Raw_Normalized','MedianFiltered_Normalized', ...
            'LowpassFiltered_Normalized','Baseline_Normalized', ...
            'Corrected_Normalized','DeltaF_F0_percent','Ca_0_to_1'});
    else
        traceTable = table(result.time, result.raw, result.medianFiltered, ...
            result.smoothed, result.baseline, result.corrected, 100 * result.dff, ...
            result.normalized, ...
            'VariableNames', {'Time_s', 'Raw_RFU', 'MedianFiltered_RFU', ...
            'LowpassFiltered_RFU', 'Baseline_RFU', 'Corrected_RFU', ...
            'DeltaF_F0_percent', 'Normalized_Ca'});
    end
    if outputScale=="rfu" && normalizedTrace
        traceTable.Corrected_RFU=result.corrected*result.traceNormalizationScaleRFU;
    end
    writetable(traceTable, files.traceCsv);
end
if outputSelection.beatsCsv
    beatsTable = beatsExportTable(result);
    beatsTable.AlignmentMethod = repmat(string(cand2_alignment_info(result)),height(beatsTable),1);
    if normalizedTrace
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
    cand2_export_trace_workbook({result}, string(files.traceWorkbook));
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
        result, 'off', imageBaseName, showCycleTraces);
    cleanup = onCleanup(@() closeValidFigure(fig));
    if outputSelection.robustMeanCsv
        writeMeanCurveCsv(1000 * result.beatTime, cycleSummary.robustMean, ...
            files.robustMeanCsv,result);
    end
    saveAndCloseFigure(fig, paths.fig, paths.png, ...
        outputSelection.fig, outputSelection.png);
    clear cleanup
elseif outputSelection.robustMeanCsv
    robustMean = meanCurveWithoutFigure(result);
    writeMeanCurveCsv(1000 * result.beatTime, robustMean, files.robustMeanCsv,result);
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
    'Name', [result.baseName ' | Complete Ca trace'], 'NumberTitle', 'off', ...
    'Position', [55 90 1500 850]);
ax = axes(fig, 'Position', [0.075 0.12 0.88 0.76]);
yyaxis(ax, 'left');
normalizedTrace = isfield(result,'traceNormalizationEnabled') && ...
    logical(result.traceNormalizationEnabled);
rfuOutput=cand2_output_info(result)=="rfu";
displayScale=1;
if rfuOutput && normalizedTrace,displayScale=result.traceNormalizationScaleRFU;end
if normalizedTrace && ~rfuOutput
    filteredLabel = 'Filtered normalized GCaMP fluorescence';
    leftAxisLabel = 'Normalized fluorescence';
else
    filteredLabel = 'Filtered GCaMP RFU';
    leftAxisLabel = 'RFU';
end
filteredLine = plot(ax, result.time, result.smoothed*displayScale, ...
    'Color', [0.42 0.47 0.55], 'LineStyle', '-', 'LineWidth', 1.4, ...
    'DisplayName', filteredLabel);
hold(ax, 'on');
baselineLine = plot(ax, result.time, result.baseline*displayScale, ...
    'Color', [0.90 0.28 0.18], 'LineStyle', '-', 'LineWidth', 1.8, ...
    'DisplayName', 'Bleach baseline');
ylabel(ax, leftAxisLabel);
yyaxis(ax, 'right');
correctedValues=100*result.dff;correctedLabel='\DeltaF/F_0';
rightAxisLabel='\DeltaF/F_0 (%)';
if rfuOutput
    correctedValues=result.corrected*displayScale;
    correctedLabel='Filtered, baseline-corrected Ca';
    rightAxisLabel='Baseline-corrected RFU';
end
correctedLine = plot(ax, result.time, correctedValues, ...
    'Color', [0.08 0.58 0.24], 'LineStyle', '-', 'LineWidth', 2.0, ...
    'DisplayName', correctedLabel);
hold(ax, 'on');
if ~isempty(result.peakIndices)
    peakLine = plot(ax, result.peakTimes, ...
        correctedValues(result.peakIndices), 'o', ...
        'Color', [0.90 0.12 0.12], ...
        'MarkerFaceColor', [0.90 0.12 0.12], ...
        'MarkerSize', 5.5, 'DisplayName', 'Ca peaks');
    legendHandles = [filteredLine baselineLine correctedLine peakLine];
else
    legendHandles = [filteredLine baselineLine correctedLine];
end
ylabel(ax, rightAxisLabel);
xlabel(ax, 'Time (s)');
grid(ax, 'off');
box(ax, 'on');
set(ax, 'FontName', 'Arial', 'FontSize', 12, 'LineWidth', 1.1, ...
    'TickDir', 'in');
title(ax, sprintf('Complete Ca-transient trace: %d transients, %s bpm', ...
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
cycleMask = validSelectedMask(result);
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
        result, visibility, imageTitle, showCycleTraces)
cycles = outputCycles(result);
retainedCount = sum(validSelectedMask(result));
totalCount = size(result.beatMatrix, 2);
outputCount = size(cycles, 1);
[~, alignmentLabel] = cand2_alignment_info(result);
if nargin < 3 || strlength(string(imageTitle)) == 0
    heading = sprintf('ND2 Ca-Transient Comparison | %s | Alignment: %s', ...
        result.baseName, alignmentLabel);
else
    heading = char(string(imageTitle));
end
if strcmp(cycleOutputMode(result), 'per_file_mean')
    subtitle = sprintf(['%s-aligned Ca transients at %s bpm | %d/%d cycles ' ...
        'retained -> %d per-file mean curve'], ...
        alignmentLabel, formatNumber(result.summary.beatRate_bpm, 1), retainedCount, ...
        totalCount, outputCount);
else
    subtitle = sprintf(['%s-aligned Ca transients at %s bpm | %d/%d cycles ' ...
        'retained individually'], alignmentLabel, formatNumber(result.summary.beatRate_bpm, 1), ...
        retainedCount, totalCount);
end
[outputScale,axisLabel]=cand2_output_info(result);
plotStyle=nd2_export_plot_style(showCycleTraces);
plotStyle.YAxisLabel=axisLabel;
plotStyle.AutoYLimits=outputScale=="rfu";
[fig, cycleSummary] = nd2_make_cycle_figure( ...
    cycles, 1000 * result.beatTime, heading, subtitle, visibility, ...
    'Selected Ca-transient cycles', ...
    plotStyle);
end

function mask = validSelectedMask(result)
nCycles = size(result.beatMatrix, 2);
mask = false(1, nCycles);
if nCycles > 0
    mask = all(isfinite(result.beatMatrix), 1);
end
if isfield(result, 'selectedBeatMask') && ...
        numel(result.selectedBeatMask) == nCycles
    mask = mask & logical(result.selectedBeatMask(:)');
end
end

function mode = cycleOutputMode(result)
mode = char(string(fieldOrDefault(result, 'cycleOutputMode', 'individual')));
end

function value = fieldOrDefault(result, fieldName, defaultValue)
value = defaultValue;
if isfield(result, fieldName) && ~isempty(result.(fieldName))
    value = result.(fieldName);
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
cycles = cand2_cycle_output_matrix(result)';
if isfield(result, 'selectedBeatMatrix')
    cycles = result.selectedBeatMatrix';
end
end

function robustMean = meanCurveWithoutFigure(result)
cycles = double(outputCycles(result));
timeMs = double(result.beatTime(:)');
if size(cycles, 2) ~= numel(timeMs) && size(cycles, 1) == numel(timeMs)
    cycles = cycles';
end
if size(cycles, 2) ~= numel(timeMs)
    error('APND2:CycleSizeMismatch', ...
        'Each AP cycle must contain one value for every time point.');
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

function writeMeanCurveCsv(timeMs, robustMean, csvPath,result)
Time_ms = double(timeMs(:));
values = double(robustMean(:));
if numel(Time_ms) ~= numel(values)
    error('CAND2:MeanCurveSizeMismatch', ...
        'The final mean curve must contain one value for every time point.');
end
[~,~,suffix]=cand2_output_info(result);
curveTable = table(Time_ms, values,'VariableNames',{'Time_ms',char("RobustMean_"+suffix)});
writetable(curveTable, csvPath);
end

function closeValidFigure(fig)
if isgraphics(fig)
    close(fig);
end
end
