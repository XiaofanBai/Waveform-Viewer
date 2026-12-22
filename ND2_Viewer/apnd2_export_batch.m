function files = apnd2_export_batch( ...
        results, outputDirectory, allResults, imageBaseName, ...
        showCycleTraces, grouping, progressFcn, exportIndividualResults, ...
        individualShowCycleTraces, screenedResults, initialResults, ...
        stageProgressFcn, individualOutputs, outputSelection)
%APND2_EXPORT_BATCH Save selected combined data files and summary figures.

arguments
    results (1, :) cell
    outputDirectory (1, 1) string
    allResults (1, :) cell = results
    imageBaseName (1, 1) string = ""
    showCycleTraces (1, 1) logical = true
    grouping struct = struct()
    progressFcn = []
    exportIndividualResults (1, 1) logical = true
    individualShowCycleTraces = []
    screenedResults (1, :) cell = allResults
    initialResults (1, :) cell = allResults
    stageProgressFcn = []
    individualOutputs struct = struct()
    outputSelection struct = struct()
end

outputSelection = nd2_batch_export_options(outputSelection);
hasImages = outputSelection.images && (outputSelection.png || outputSelection.fig || outputSelection.pdf) && ...
    (outputSelection.withSubtitle || outputSelection.noSubtitle);
dataFields = {'finalWorkbook','initialWorkbook','meanCsv','metricsCsv', ...
    'assignmentsCsv','projectMat','batchMat','allProcessedMat','screeningCsv','errorsCsv','review','calibration'};
if ~hasImages && ~any(cellfun(@(key)outputSelection.(key),dataFields)) && ~exportIndividualResults
    error('ND2:NoBatchOutputs','Choose at least one image or data output.');
end
individualOutputs = nd2_individual_export_options(individualOutputs);
if exportIndividualResults && ~any(structfun(@logical,individualOutputs))
    error('APND2:NoIndividualOutputs', ...
        'Choose at least one per-ND2 file type, or disable individual export.');
end

if isempty(individualShowCycleTraces)
    individualShowCycleTraces = showCycleTraces;
else
    individualShowCycleTraces = logical(individualShowCycleTraces);
end

results = results(~cellfun(@isempty, results));
if isempty(results)
    error('APND2:NoResults', 'There are no AP results to export.');
end
recipes=string(cellfun(@apnd2_measurement_recipe,results,'UniformOutput',false));
if numel(unique(recipes))>1
    error('APND2:MixedMeasurementRecipe','Do not combine old amp20 and lab v1 AP measurements.');
end
if (~isfield(grouping, 'figureModes') || isempty(grouping.figureModes)) && ...
        (~isfield(grouping, 'figureMode') || isempty(grouping.figureMode))
    if showCycleTraces
        grouping.figureModes = nd2_export_figure_modes();
    else
        grouping.figureMode = "mean_only";
    end
end
grouping = normalizeBatchGrouping(grouping, results);
if ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end
notifyStageProgress(stageProgressFcn, 0.02, 'Preparing AP export files...');

files = struct();
if strlength(imageBaseName) == 0
    imageBaseName = "AP_all_traces";
end
imageBaseName = nd2_sanitize_image_name(imageBaseName, "AP_all_traces");
figureModes = groupingFigureModes(grouping);
if ~hasImages,figureModes=strings(1,0);end
[figureFigPaths, figurePngPaths, noSubtitleFigPaths, ...
    noSubtitlePngPaths] = summaryImagePaths( ...
    outputDirectory, imageBaseName, figureModes);
% Preserve the original scalar fields for callers that only need the first
% image, and expose every selected image through summaryFigureFiles.
pdfPaths=strings(numel(figureModes),1);
cleanPdfPaths=pdfPaths;
if outputSelection.pdf && outputSelection.withSubtitle
    pdfPaths=regexprep(figurePngPaths,'\.png$','.pdf');
end
if outputSelection.pdf && outputSelection.noSubtitle
    cleanPdfPaths=regexprep(noSubtitlePngPaths,'\.png$','.pdf');
end
if ~isempty(figureModes)
    if ~outputSelection.fig || ~outputSelection.withSubtitle,figureFigPaths(:)="";end
    if ~outputSelection.png || ~outputSelection.withSubtitle,figurePngPaths(:)="";end
    if ~outputSelection.fig || ~outputSelection.noSubtitle,noSubtitleFigPaths(:)="";end
    if ~outputSelection.png || ~outputSelection.noSubtitle,noSubtitlePngPaths(:)="";end
    if strlength(figureFigPaths(1))>0,files.fig=char(figureFigPaths(1));end
    if strlength(figurePngPaths(1))>0,files.png=char(figurePngPaths(1));end
    if strlength(noSubtitleFigPaths(1))>0,files.noSubtitleFig=char(noSubtitleFigPaths(1));end
    if strlength(noSubtitlePngPaths(1))>0,files.noSubtitlePng=char(noSubtitlePngPaths(1));end
end
files.summaryFigureFiles = table(figureModes(:), figureFigPaths(:), ...
    figurePngPaths(:), noSubtitleFigPaths(:), noSubtitlePngPaths(:), ...
    'VariableNames', {'FigureMode','FIG','PNG','NoSubtitleFIG','NoSubtitlePNG'});
if outputSelection.pdf
    files.summaryFigureFiles.PDF=pdfPaths;
    files.summaryFigureFiles.NoSubtitlePDF=cleanPdfPaths;
end
if outputSelection.calibration
    files.calibration=wv_calibration(results,grouping,outputDirectory,"ap");
end
if outputSelection.review
    files.review=wv_review(results,grouping,screenedResults,outputDirectory,"ap");
end
if outputSelection.meanCsv
    files.robustMeanCsv=fullfile(char(outputDirectory),char(imageBaseName+"_robust_mean.csv"));
end
if outputSelection.batchMat
    files.mat=fullfile(char(outputDirectory),'AP_batch_results.mat');
    notifyStageProgress(stageProgressFcn,0.06,'Saving AP batch MAT data...');
    software=wv_environment();
    save(files.mat,'results','grouping','software','-v7.3');
end
if outputSelection.metricsCsv
    files.csv=fullfile(char(outputDirectory),'AP_batch_metrics.csv');
    notifyStageProgress(stageProgressFcn,0.13,'Writing batch metrics...');
    metrics=batchMetricsTable(results);
    writetable(metrics,files.csv);
    files.groupedMetrics=wv_group_sheets(files.csv,metrics,grouping.labels);
end
if outputSelection.assignmentsCsv
    files.groupAssignmentsCsv=fullfile(char(outputDirectory),'AP_experimental_group_assignments.csv');
    files.groupedAssignments=writeGroupAssignments(results,grouping,files.groupAssignmentsCsv);
end
% Keep the two populations independent of the individual-ND2 save policy.
% The legacy filename is the final, screened summary. The second workbook
% freezes the first-pass metrics before whole-recording or manual screening.
if outputSelection.finalWorkbook
    notifyStageProgress(stageProgressFcn,0.22,'Writing final-screened Excel workbook...');
    files.traceWorkbook=fullfile(char(outputDirectory),'Compiled APD Data.xlsx');
    apnd2_export_trace_workbook(screenedResults,string(files.traceWorkbook),"selected");
end
if outputSelection.initialWorkbook
    notifyStageProgress(stageProgressFcn,0.28,'Writing initial-processing Excel workbook...');
    files.initialTraceWorkbook=fullfile(char(outputDirectory),'Compiled APD Data - Initial ND2 Processing.xlsx');
    apnd2_export_trace_workbook(initialResults,string(files.initialTraceWorkbook),"all_detected");
end
if ~hasImages && outputSelection.meanCsv
    notifyStageProgress(stageProgressFcn,0.38,'Computing mean trajectories without figures...');
    [~,cycleSummary,timeMs]=makeBatchFigure(results,imageBaseName,false,grouping,false);
    files.groupedMeans=wv_export_mean_trajectories(timeMs,cycleSummary,files.robustMeanCsv);
end

figureCount = numel(figureModes);
for figureIndex = 1:figureCount
    mode = figureModes(figureIndex);
    figureGrouping = grouping;
    figureGrouping.figureMode = mode;
    figureGrouping.figureModes = mode;
    buildFraction = 0.38 + 0.20 * (figureIndex - 1) / max(1, figureCount);
    notifyStageProgress(stageProgressFcn, buildFraction, sprintf( ...
        'Building summary figure %d/%d: %s...', figureIndex, ...
        figureCount, char(figureModeDisplayName(mode))));
    [fig, cycleSummary, timeMs] = makeBatchFigure( ...
        results, imageBaseName, ismember(mode,["median_traces","traces"]), figureGrouping);
    cleanup = onCleanup(@() closeValidFigure(fig));
    if figureIndex == 1 && outputSelection.meanCsv
        files.groupedMeans=wv_export_mean_trajectories(timeMs,cycleSummary,files.robustMeanCsv);
    end
    if strlength(figureFigPaths(figureIndex))>0,savefig(fig,char(figureFigPaths(figureIndex)));end
    if strlength(figurePngPaths(figureIndex))>0
        exportgraphics(fig,char(figurePngPaths(figureIndex)),'Resolution',180);
    end
    if strlength(pdfPaths(figureIndex))>0
        exportgraphics(fig,pdfPaths(figureIndex),'ContentType','vector','BackgroundColor','white');
    end
    if outputSelection.noSubtitle
        removeAxesSubtitle(fig);
        if strlength(cleanPdfPaths(figureIndex))>0
            exportgraphics(fig,cleanPdfPaths(figureIndex),'ContentType','vector','BackgroundColor','white');
        end
        if strlength(noSubtitleFigPaths(figureIndex))>0,savefig(fig,char(noSubtitleFigPaths(figureIndex)));end
        if strlength(noSubtitlePngPaths(figureIndex))>0
            exportgraphics(fig,char(noSubtitlePngPaths(figureIndex)),'Resolution',180);
        end
    end
    clear cleanup
end
if figureCount>0
    imageFileCount=nnz(strlength([figureFigPaths,figurePngPaths, ...
        noSubtitleFigPaths,noSubtitlePngPaths,pdfPaths,cleanPdfPaths])>0);
    notifyStageProgress(stageProgressFcn,0.60,sprintf( ...
        'Saved %d selected summary image file(s).',imageFileCount));
end
files.individualResultsExported = exportIndividualResults;
if exportIndividualResults
    notifyStageProgress(stageProgressFcn, 0.62, ...
        'Exporting individual ND2 result packages...');
    individualProgress = @(currentIndex,totalCount,recording,status) ...
        relayIndividualProgress(progressFcn, stageProgressFcn, ...
        currentIndex, totalCount, recording, status);
    [files.individualResultsDirectory, files.individualExportReport, ...
        files.individualExportFailureCount] = ...
        apnd2_export_individual_results(allResults, outputDirectory, "", ...
        individualShowCycleTraces, individualProgress, individualOutputs);
else
    notifyStageProgress(stageProgressFcn, 0.95, ...
        'Individual ND2 package export was not requested.');
    files.individualResultsDirectory = "";
    files.individualExportFailureCount = 0;
    files.individualExportReport = table(zeros(0, 1), strings(0, 1), ...
        strings(0, 1), strings(0, 1), strings(0, 1), strings(0, 1), ...
        'VariableNames', {'SourceIndex', 'Recording', 'File', 'Status', ...
        'ErrorMessage', 'OutputFolder'});
end
files.individualExportSkippedCount = nnz(files.individualExportReport.Status == "SKIPPED");
notifyStageProgress(stageProgressFcn, 1, 'AP export complete.');
end

function relayIndividualProgress(progressFcn, stageProgressFcn, ...
        currentIndex, totalCount, recording, status)
if ~isempty(progressFcn)
    progressFcn(currentIndex, totalCount, recording, status);
end
if status == "STARTING"
    completedCount = currentIndex - 1;
    verb = 'Exporting';
elseif status == "EXPORTED"
    completedCount = currentIndex;
    verb = 'Exported';
elseif status == "SKIPPED"
    completedCount = currentIndex;
    verb = 'Skipped';
else
    completedCount = currentIndex;
    verb = 'Failed';
end
fraction = 0.62 + 0.33 * completedCount / max(1, totalCount);
message = sprintf('%s individual ND2 %d/%d: %s', ...
    verb, currentIndex, totalCount, char(recording));
notifyStageProgress(stageProgressFcn, fraction, message);
end

function notifyStageProgress(progressFcn, fraction, message)
if isempty(progressFcn)
    return
end
progressFcn(max(0, min(1, fraction)), message);
end

function removeAxesSubtitle(fig)
axesHandles = findall(fig, 'Type', 'axes');
for index = 1:numel(axesHandles)
    titleHandle = get(axesHandles(index), 'Title');
    if isgraphics(titleHandle)
        set(titleHandle, 'String', '');
    end
end
end

function metrics = batchMetricsTable(results)
n = numel(results);
file = strings(n, 1);
recording = strings(n, 1);
frames = nan(n, 1);
frameInterval_ms = nan(n, 1);
roiPercent = nan(n, 1);
beats = nan(n, 1);
selectedCycles = nan(n, 1);
outputCurves = nan(n, 1);
cycleOutputMode = strings(n, 1);
cycleAggregationMethod = strings(n, 1);
apdStd_ms = nan(n, 4);
apdMeanForScreen_ms = nan(n, 4);
apdRelativeStd = nan(n, 4);
maximumAPDRelativeStd = nan(n, 4);
beatRate_bpm = nan(n, 1);
amplitude_RFU = nan(n, 1);
amplitude_dFF_percent = nan(n, 1);
f0_RFU = nan(n, 1);
deltaF_F0 = nan(n, 1);
APD30_ms = nan(n, 1);
APD50_ms = nan(n, 1);
APD80_ms = nan(n, 1);
APD90_ms = nan(n, 1);
upstroke10_90_ms = nan(n, 1);
max_dFFdt_per_s = nan(n, 1);
max_dFdt_RFU_per_s = nan(n, 1);
totalWidth_frames = nan(n, 1);
totalWidth_ms = nan(n, 1);
peakTime_ms = nan(n, 1);
traceNormalized = false(n, 1);
traceNormalizationScale_RFU = ones(n, 1);
fluorescenceUnits = repmat("RFU", n, 1);
for k = 1:n
    r = results{k};
    file(k) = string(r.filePath);
    recording(k) = string(r.baseName);
    frames(k) = r.info.frames;
    frameInterval_ms(k) = 1000 * r.frameIntervalSeconds;
    roiPercent(k) = r.info.roiPercent;
    beats(k) = r.summary.beatsDetected;
    selectedCycles(k) = retainedCycleCount(r);
    outputCurves(k) = size(r.beatMatrix, 2);
    if isfield(r, 'selectedBeatMatrix')
        outputCurves(k) = size(r.selectedBeatMatrix, 2);
    end
    cycleOutputMode(k) = string(fieldOrDefault(r, ...
        'cycleOutputMode', 'individual'));
    cycleAggregationMethod(k) = string(fieldOrDefault(r, ...
        'cycleAggregationMethod', 'retained cycles kept individually'));
    [apdStd_ms(k, :), apdMeanForScreen_ms(k, :), apdRelativeStd(k, :)] = ...
        apnd2_apd_std_metrics(r, false);
    maximumAPDRelativeStd(k, :) = [ ...
        fieldOrDefault(r, 'groupFilterMaximumAPD30RelativeStd', NaN), ...
        fieldOrDefault(r, 'groupFilterMaximumAPD50RelativeStd', NaN), ...
        fieldOrDefault(r, 'groupFilterMaximumAPD80RelativeStd', NaN), ...
        fieldOrDefault(r, 'groupFilterMaximumAPD90RelativeStd', NaN)];
    beatRate_bpm(k) = r.summary.beatRate_bpm;
    amplitude_RFU(k) = r.summary.amplitude_RFU;
    amplitude_dFF_percent(k) = r.summary.amplitude_dFF_percent;
    f0_RFU(k) = r.summary.f0_RFU;
    deltaF_F0(k) = r.summary.deltaF_F0;
    APD30_ms(k) = r.summary.APD30_ms;
    APD50_ms(k) = r.summary.APD50_ms;
    APD80_ms(k) = r.summary.APD80_ms;
    APD90_ms(k) = r.summary.APD90_ms;
    upstroke10_90_ms(k) = r.summary.upstroke10_90_ms;
    max_dFFdt_per_s(k) = r.summary.max_dFFdt_per_s;
    max_dFdt_RFU_per_s(k) = r.summary.max_dFdt_RFU_per_s;
    totalWidth_frames(k) = r.summary.totalWidth_frames;
    totalWidth_ms(k) = r.summary.totalWidth_ms;
    peakTime_ms(k) = r.summary.peakTime_ms;
    if isfield(r,'traceNormalizationEnabled') && r.traceNormalizationEnabled
        traceNormalized(k) = true;
        traceNormalizationScale_RFU(k) = r.traceNormalizationScaleRFU;
        fluorescenceUnits(k) = "normalized units";
    end
end
apdRelativeStdUnits = repmat("ratio", n, 1);
apdRelativeStdStage = repmat("before interactive cycle screening", n, 1);
apdRelativeStdMethod = repmat( ...
    "within-recording sample SD divided by mean APD", n, 1);
summaryPopulation = repmat("selected aligned AP cycles", n, 1);
summaryStatistic = repmat("mean", n, 1);
metrics = table(recording, file, frames, frameInterval_ms, roiPercent, beats, ...
    selectedCycles, outputCurves, cycleOutputMode, cycleAggregationMethod, ...
    apdMeanForScreen_ms(:, 1), apdMeanForScreen_ms(:, 2), ...
    apdMeanForScreen_ms(:, 3), apdMeanForScreen_ms(:, 4), ...
    apdStd_ms(:, 1), apdStd_ms(:, 2), apdStd_ms(:, 3), apdStd_ms(:, 4), ...
    apdRelativeStd(:, 1), apdRelativeStd(:, 2), ...
    apdRelativeStd(:, 3), apdRelativeStd(:, 4), ...
    maximumAPDRelativeStd(:, 1), maximumAPDRelativeStd(:, 2), ...
    maximumAPDRelativeStd(:, 3), maximumAPDRelativeStd(:, 4), ...
    beatRate_bpm, amplitude_RFU, f0_RFU, deltaF_F0, amplitude_dFF_percent, ...
    APD30_ms, APD50_ms, APD80_ms, APD90_ms, upstroke10_90_ms, ...
    max_dFFdt_per_s, max_dFdt_RFU_per_s, totalWidth_frames, totalWidth_ms, peakTime_ms, ...
    summaryPopulation, summaryStatistic, apdRelativeStdUnits, ...
    apdRelativeStdStage, apdRelativeStdMethod, ...
    traceNormalized, traceNormalizationScale_RFU, fluorescenceUnits, ...
    'VariableNames', {'Recording', 'File', 'Frames', 'FrameInterval_ms', ...
    'ROIPercent', 'Beats', 'SelectedCycles', 'OutputCurves', ...
    'CycleOutputMode', 'CycleAggregationMethod', ...
    'ScreenMeanAPD30_ms', 'ScreenMeanAPD50_ms', ...
    'ScreenMeanAPD80_ms', 'ScreenMeanAPD90_ms', ...
    'APD30_SD_ms', 'APD50_SD_ms', 'APD80_SD_ms', 'APD90_SD_ms', ...
    'APD30_STD_over_mean_APD30', 'APD50_STD_over_mean_APD50', ...
    'APD80_STD_over_mean_APD80', 'APD90_STD_over_mean_APD90', ...
    'MaximumAPD30_STD_over_mean_APD30', ...
    'MaximumAPD50_STD_over_mean_APD50', ...
    'MaximumAPD80_STD_over_mean_APD80', ...
    'MaximumAPD90_STD_over_mean_APD90', ...
    'BeatRate_bpm', 'Amplitude_RFU', 'F0_RFU', 'DeltaF_F0', ...
    'Amplitude_dFF_percent', 'APD30_ms', 'APD50_ms', 'APD80_ms', ...
    'APD90_ms', 'Upstroke10_90_ms', 'Max_dFFdt_per_s', ...
    'Max_dFdt_RFU_per_s', 'TotalWidth_frames', 'TotalWidth_ms', ...
    'PeakTime_ms', 'SummaryPopulation', 'SummaryStatistic', ...
    'APDRelativeStdUnits', 'APDRelativeStdStage', ...
    'APDRelativeStdMethod', 'TraceNormalized', ...
    'TraceNormalizationScale_RFU', 'FluorescenceUnits'});
metrics.MeasurementRecipe=string(cellfun(@apnd2_measurement_recipe,results,'UniformOutput',false))';
metrics.AlignmentMethod=string(cellfun(@(r)r.alignmentMethod,results,'UniformOutput',false))';
metrics.UPD_ms=metrics.Upstroke10_90_ms;
end

function [fig, cycleSummary, timeMs] = makeBatchFigure( ...
        results, imageTitle, showCycleTraces, grouping, buildFigure)
if nargin<5,buildFigure=true;end
n = numel(results);
alignmentLabel=apnd2_alignment_label(results{1});
cycleBlocks = cell(0, 1);
timeBlocks = cell(0, 1);
groupBlocks = cell(0, 1);
totalCount = 0;
retainedCount = 0;
for k = 1:n
    r = results{k};
    totalCount = totalCount + size(r.beatMatrix, 2);
    retainedCount = retainedCount + retainedCycleCount(r);
    cycles = r.beatMatrix';
    if isfield(r, 'selectedBeatMatrix')
        cycles = r.selectedBeatMatrix';
    end
    if isempty(cycles)
        continue
    end
    cycleBlocks{end+1, 1} = cycles; %#ok<AGROW>
    timeBlocks{end+1, 1} = r.beatTime(:); %#ok<AGROW>
    groupBlocks{end+1, 1} = repmat(grouping.labels(k), ...
        size(cycles, 1), 1); %#ok<AGROW>
end
if isempty(cycleBlocks)
    error('APND2:NoSelectedCycles', ...
        'No AP cycles survived screening, so the summary figure cannot be created.');
end
commonStart = max(cellfun(@(values) values(1), timeBlocks));
commonEnd = min(cellfun(@(values) values(end), timeBlocks));
if ~isfinite(commonStart) || ~isfinite(commonEnd) || commonEnd <= commonStart
    error('APND2:NoCommonCycleTime', ...
        'The aligned cycle time ranges do not overlap.');
end
commonTime = linspace(commonStart, commonEnd, 1001)';
cycleGroups = vertcat(groupBlocks{:});
allCycles = zeros(numel(cycleGroups),numel(commonTime));
nextRow=1;
for blockIndex = 1:numel(cycleBlocks)
    cycles = interp1(timeBlocks{blockIndex}, cycleBlocks{blockIndex}', ...
        commonTime, 'linear')';
    lastRow=nextRow+size(cycles,1)-1;
    allCycles(nextRow:lastRow,:)=cycles;
    nextRow=lastRow+1;
end
timeMs = 1000 * commonTime;
if ~buildFigure
    fig=[];cycleSummary=nd2_grouped_mean_data(allCycles,cycleGroups,grouping);return
end
if nargin < 2 || strlength(string(imageTitle)) == 0
    heading = sprintf(['ND2 Optical AP Cycle Comparison | Waveform Viewer ' ...
        'alignment: %s | %d recordings'], apnd2_alignment_label(results{1}),n);
else
    heading = char(string(imageTitle));
end
if all(cellfun(@(r) strcmp(cycleOutputMode(r), 'per_file_mean'), results))
    outputDescription = 'per-file mean curves';
elseif all(cellfun(@(r) strcmp(cycleOutputMode(r), 'individual'), results))
    outputDescription = 'individual retained cycles';
else
    outputDescription = 'mixed cycle output';
end
if startsWith(grouping.figureMode,"median_")
    if grouping.meanMode == "per_group"
        summaryDescription = 'bold: closest trace to each group median';
    else
        summaryDescription = 'bold: closest trace to the pooled median';
    end
elseif grouping.meanMode == "per_group"
    summaryDescription = sprintf('%d colored group means', ...
        numel(unique(cycleGroups, 'stable')));
else
    summaryDescription = 'one pooled mean across all groups';
end
subtitle = sprintf(['%s-aligned optical AP | %d/%d cycles retained | ' ...
    '%d %s | %s'], alignmentLabel,retainedCount, totalCount, size(allCycles, 1), ...
    outputDescription, summaryDescription);
[fig, cycleSummary] = nd2_make_grouped_cycle_figure( ...
    allCycles, timeMs, cycleGroups, grouping, heading, subtitle, ...
    'off', showCycleTraces);
end

function grouping = normalizeBatchGrouping(grouping, results)
n = numel(results);
figureModes = groupingFigureModes(grouping);
figureMode = figureModes(1);
if ~isfield(grouping, 'labels') || numel(grouping.labels) ~= n
    grouping = struct( ...
        'labels', repmat("All recordings", n, 1), ...
        'groupNumbers', ones(n, 1), ...
        'groupNames', "All recordings", ...
        'groupColors', [0.0000 0.4470 0.7410], ...
        'meanMode', "pooled", ...
        'showTraceCountInLegend', true, ...
        'figureMode', figureMode, 'figureModes', figureModes);
    return
end

labels = strip(string(grouping.labels(:)));
labels(ismissing(labels) | strlength(labels) == 0) = "Group 1";
observedNames = unique(labels, 'stable');
groupNames = observedNames;
if isfield(grouping, 'groupNames')
    suppliedOrder = string(grouping.groupNames(:));
    suppliedOrder = suppliedOrder(ismember(suppliedOrder, observedNames));
    suppliedOrder = unique(suppliedOrder, 'stable');
    remainingNames = observedNames(~ismember(observedNames, suppliedOrder));
    groupNames = [suppliedOrder; remainingNames];
end
palette = lines(max(7, numel(groupNames)));
groupColors = palette(1:numel(groupNames), :);
if isfield(grouping, 'groupNames') && isfield(grouping, 'groupColors')
    suppliedNames = string(grouping.groupNames(:));
    suppliedColors = double(grouping.groupColors);
    if size(suppliedColors, 1) == numel(suppliedNames) && ...
            size(suppliedColors, 2) == 3
        for groupNumber = 1:numel(groupNames)
            source = find(suppliedNames == groupNames(groupNumber), 1, 'first');
            if ~isempty(source)
                groupColors(groupNumber, :) = suppliedColors(source, :);
            end
        end
    end
end
meanMode = "per_group";
if isfield(grouping, 'meanMode') && ...
        ismember(lower(string(grouping.meanMode)), ["per_group", "pooled"])
    meanMode = lower(string(grouping.meanMode));
end
showTraceCountInLegend = true;
if isfield(grouping, 'showTraceCountInLegend') && ...
        ~isempty(grouping.showTraceCountInLegend)
    showTraceCountInLegend = logical(grouping.showTraceCountInLegend);
end
[~, groupNumbers] = ismember(labels, groupNames);
grouping = struct('labels', labels, 'groupNumbers', groupNumbers, ...
    'groupNames', groupNames, ...
    'groupColors', min(1, max(0, groupColors)), 'meanMode', meanMode, ...
    'showTraceCountInLegend', showTraceCountInLegend, ...
    'figureMode', figureMode, 'figureModes', figureModes);
end

function modes = groupingFigureModes(grouping)
[medianModes,meanModes] = nd2_export_figure_modes();
validModes = [medianModes meanModes];
modes = strings(1,0);
if isfield(grouping, 'figureModes') && ~isempty(grouping.figureModes)
    candidates = lower(string(grouping.figureModes(:)'));
    modes = unique(candidates(ismember(candidates, validModes)), 'stable');
end
if isempty(modes) && isfield(grouping, 'figureMode') && ...
        ~isempty(grouping.figureMode)
    candidate = lower(string(grouping.figureMode));
    if isscalar(candidate) && ismember(candidate, validModes)
        modes = candidate;
    end
end
if isempty(modes)
    modes = medianModes;
end
end

function [figPaths, pngPaths, noSubtitleFigPaths, ...
        noSubtitlePngPaths] = summaryImagePaths( ...
        outputDirectory, imageBaseName, figureModes)
figureCount = numel(figureModes);
figPaths = strings(figureCount, 1);
pngPaths = strings(figureCount, 1);
noSubtitleFigPaths = strings(figureCount, 1);
noSubtitlePngPaths = strings(figureCount, 1);
for index = 1:figureCount
    if figureCount == 1
        stem = imageBaseName;
    else
        stem = imageBaseName + "_" + figureModeFileSuffix(figureModes(index));
    end
    figPaths(index) = string(fullfile(char(outputDirectory), char(stem + ".fig")));
    pngPaths(index) = string(fullfile(char(outputDirectory), char(stem + ".png")));
    noSubtitleFigPaths(index) = string(fullfile(char(outputDirectory), ...
        char(stem + "_no_subtitle.fig")));
    noSubtitlePngPaths(index) = string(fullfile(char(outputDirectory), ...
        char(stem + "_no_subtitle.png")));
end
end

function suffix = figureModeFileSuffix(mode)
switch string(mode)
    case "median_traces"
        suffix = "median_bold_traces";
    case {"median_only","median_population_envelope","median_population_envelope_simple","median_std"}
        suffix = mode;
    case "traces"
        suffix = "mean_and_traces";
    case "mean_only"
        suffix = "mean_only";
    case "population_envelope"
        suffix = "population_envelope";
    case "population_envelope_simple"
        suffix = "population_envelope_simple";
    case "mean_std"
        suffix = "mean_plus_std";
    otherwise
        suffix = "figure";
end
end

function displayName = figureModeDisplayName(mode)
switch string(mode)
    case "median_traces"
        displayName = "Traces + bold closest to median";
    case "median_only"
        displayName = "Bold closest to median only";
    case "median_population_envelope"
        displayName = "Bold closest to median + population envelope";
    case "median_population_envelope_simple"
        displayName = "Bold closest to median + simple population envelope";
    case "median_std"
        displayName = "Bold closest to median + STD";
    case "traces"
        displayName = "Mean + traces";
    case "mean_only"
        displayName = "Mean only";
    case "population_envelope"
        displayName = "Population envelope";
    case "population_envelope_simple"
        displayName = "Population envelope (simple)";
    case "mean_std"
        displayName = "Mean + STD";
    otherwise
        displayName = "Summary";
end
end

function groupedPath=writeGroupAssignments(results, grouping, csvPath)
n = numel(results);
Recording = strings(n, 1);
File = strings(n, 1);
ExperimentalGroup = grouping.labels(:);
ExperimentalGroupNumber = grouping.groupNumbers(:);
ColorHex = strings(n, 1);
Color_R = nan(n, 1);
Color_G = nan(n, 1);
Color_B = nan(n, 1);
OutputCurves = nan(n, 1);
FinalMeanMode = repmat(grouping.meanMode, n, 1);
for index = 1:n
    result = results{index};
    Recording(index) = string(result.baseName);
    File(index) = string(result.filePath);
    groupNumber = find(grouping.groupNames == ExperimentalGroup(index), ...
        1, 'first');
    color = grouping.groupColors(groupNumber, :);
    Color_R(index) = color(1);
    Color_G(index) = color(2);
    Color_B(index) = color(3);
    ColorHex(index) = rgbToHex(color);
    cycles = result.beatMatrix;
    if isfield(result, 'selectedBeatMatrix')
        cycles = result.selectedBeatMatrix;
    end
    OutputCurves(index) = size(cycles, 2);
end
assignmentTable = table(Recording, File, ExperimentalGroupNumber, ...
    ExperimentalGroup, ColorHex, Color_R, Color_G, Color_B, ...
    OutputCurves, FinalMeanMode);
writetable(assignmentTable, csvPath);
groupedPath=wv_group_sheets(csvPath,assignmentTable,grouping.labels);
end

function hex = rgbToHex(rgb)
rgb255 = round(255 * min(1, max(0, double(rgb(:)'))));
hex = string(sprintf('#%02X%02X%02X', rgb255(1), rgb255(2), rgb255(3)));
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
mode = char(string(fieldOrDefault(result, 'cycleOutputMode', 'individual')));
end

function value = fieldOrDefault(result, fieldName, defaultValue)
value = defaultValue;
if isfield(result, fieldName) && ~isempty(result.(fieldName))
    value = result.(fieldName);
end
end

function closeValidFigure(fig)
if isgraphics(fig)
    close(fig);
end
end
