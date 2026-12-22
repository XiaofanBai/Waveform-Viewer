function files = cand2_export_batch( ...
        results, outputDirectory, allResults, imageBaseName, ...
        showCycleTraces, grouping, progressFcn, stageProgressFcn, ...
        exportIndividualResults, individualShowCycleTraces, ...
        screenedResults, initialResults, individualOutputs, outputSelection)
%CAND2_EXPORT_BATCH Save selected Ca data files and grouped summary figures.

arguments
    results (1, :) cell
    outputDirectory (1, 1) string
    allResults (1, :) cell = results
    imageBaseName (1, 1) string = ""
    showCycleTraces (1, 1) logical = true
    grouping struct = struct()
    progressFcn = []
    stageProgressFcn = []
    exportIndividualResults (1, 1) logical = true
    individualShowCycleTraces = []
    screenedResults (1, :) cell = allResults
    initialResults (1, :) cell = allResults
    individualOutputs struct = struct()
    outputSelection struct = struct()
end

outputSelection=nd2_batch_export_options(outputSelection);
hasImages=outputSelection.images && (outputSelection.png || outputSelection.fig || outputSelection.pdf) && ...
    (outputSelection.withSubtitle || outputSelection.noSubtitle);
dataFields={'finalWorkbook','initialWorkbook','meanCsv','metricsCsv', ...
    'assignmentsCsv','projectMat','batchMat','allProcessedMat','screeningCsv','errorsCsv','review','calibration'};
if ~hasImages && ~any(cellfun(@(key)outputSelection.(key),dataFields)) && ~exportIndividualResults
    error('ND2:NoBatchOutputs','Choose at least one image or data output.');
end
individualOutputs = nd2_individual_export_options(individualOutputs);
if exportIndividualResults && ~any(structfun(@logical,individualOutputs))
    error('CAND2:NoIndividualOutputs', ...
        'Choose at least one per-ND2 file type, or disable individual export.');
end

if isempty(individualShowCycleTraces)
    individualShowCycleTraces = showCycleTraces;
end

results = results(~cellfun(@isempty, results));
if isempty(results)
    error('CAND2:NoResults', 'There are no Ca-transient results to export.');
end
if hasImages || outputSelection.meanCsv
    scales=string(cellfun(@cand2_output_info,results,'UniformOutput',false));
    if numel(unique(scales))>1
        error('CAND2:MixedOutputScale', ...
            'RFU and normalized Ca curves cannot share a final mean. Choose matching output units.');
    end
    methods=string(cellfun(@cand2_alignment_info,results,'UniformOutput',false));
    if numel(unique(methods))>1
        error('CAND2:MixedAlignment', ...
            ['Ca curves with different alignment methods cannot share a final mean. ' ...
            'Reprocess the recordings with the same cycle alignment first.']);
    end
end
grouping = normalizeBatchGrouping(grouping, results);
if ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end
notifyStageProgress(stageProgressFcn, 0.02, 'Preparing Ca-transient export files...');

files=struct();
if strlength(imageBaseName) == 0
    imageBaseName = "Ca_all_traces";
end
imageBaseName = nd2_sanitize_image_name(imageBaseName, "Ca_all_traces");
figureModes = groupingFigureModes(grouping);
if ~hasImages,figureModes=strings(1,0);end
[figureFigPaths, figurePngPaths, noSubtitleFigPaths, ...
    noSubtitlePngPaths] = summaryImagePaths( ...
    outputDirectory, imageBaseName, figureModes);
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
    files.calibration=wv_calibration(results,grouping,outputDirectory,"calcium");
end
if outputSelection.review
    files.review=wv_review(results,grouping,screenedResults,outputDirectory,"calcium");
end
if outputSelection.meanCsv
    files.robustMeanCsv=fullfile(char(outputDirectory),char(imageBaseName+"_robust_mean.csv"));
end
if outputSelection.batchMat
    files.mat=fullfile(char(outputDirectory),'Ca_batch_results.mat');
    notifyStageProgress(stageProgressFcn,0.08,'Saving Ca-transient batch MAT data...');
    software=wv_environment();
    save(files.mat,'results','grouping','software','-v7.3');
end
if outputSelection.metricsCsv
    files.csv=fullfile(char(outputDirectory),'Ca_batch_metrics.csv');
    notifyStageProgress(stageProgressFcn,0.16,'Writing batch metrics...');
    metrics=batchMetricsTable(results);
    writetable(metrics,files.csv);
    files.groupedMetrics=wv_group_sheets(files.csv,metrics,grouping.labels);
end
if outputSelection.assignmentsCsv
    files.groupAssignmentsCsv=fullfile(char(outputDirectory),'Ca_experimental_group_assignments.csv');
    files.groupedAssignments=writeGroupAssignments(results,grouping,files.groupAssignmentsCsv);
end
if outputSelection.finalWorkbook
    notifyStageProgress(stageProgressFcn,0.25,'Writing final-screened Ca Excel workbook...');
    files.traceWorkbook=fullfile(char(outputDirectory),'Compiled CAL Data.xlsx');
    cand2_export_trace_workbook(screenedResults,string(files.traceWorkbook));
end
if outputSelection.initialWorkbook
    notifyStageProgress(stageProgressFcn,0.30,'Writing initial-processing Ca Excel workbook...');
    files.initialTraceWorkbook=fullfile(char(outputDirectory),'Compiled CAL Data - Initial ND2 Processing.xlsx');
    cand2_export_trace_workbook(initialResults,string(files.initialTraceWorkbook));
end
if ~hasImages && outputSelection.meanCsv
    notifyStageProgress(stageProgressFcn,0.38,'Computing mean trajectories without figures...');
    [~,cycleSummary,timeMs]=makeBatchFigure(results,imageBaseName,false,grouping,false);
    files.groupedMeans=wv_export_mean_trajectories(timeMs,cycleSummary,files.robustMeanCsv);
end

for figureIndex = 1:numel(figureModes)
    mode = figureModes(figureIndex);
    figureGrouping = grouping;
    figureGrouping.figureMode = mode;
    figureGrouping.figureModes = mode;
    notifyStageProgress(stageProgressFcn, ...
        0.40 + 0.18*(figureIndex-1)/numel(figureModes), ...
        sprintf('Building Ca summary figure %d/%d...', ...
        figureIndex, numel(figureModes)));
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
files.individualResultsExported = exportIndividualResults;
if exportIndividualResults
    notifyStageProgress(stageProgressFcn, 0.62, ...
        'Exporting individual ND2 result packages...');
    individualProgress = @(currentIndex,totalCount,recording,status) ...
        relayIndividualProgress(progressFcn, stageProgressFcn, ...
        currentIndex, totalCount, recording, status);
    [files.individualResultsDirectory, files.individualExportReport, ...
        files.individualExportFailureCount] = ...
        cand2_export_individual_results(allResults, outputDirectory, "", ...
        individualShowCycleTraces, individualProgress, individualOutputs);
else
    files.individualResultsDirectory = "";
    files.individualExportFailureCount = 0;
    files.individualExportReport = table(zeros(0,1),strings(0,1), ...
        strings(0,1),strings(0,1),strings(0,1),strings(0,1), ...
        'VariableNames', {'SourceIndex','Recording','File','Status', ...
        'ErrorMessage','OutputFolder'});
end
files.individualExportSkippedCount = nnz(files.individualExportReport.Status == "SKIPPED");
notifyStageProgress(stageProgressFcn, 1, 'Ca-transient export complete.');
end

function removeAxesSubtitle(fig)
axesHandles = findall(fig, 'Type', 'axes');
for index = 1:numel(axesHandles)
    subtitle(axesHandles(index), '');
end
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

function metrics = batchMetricsTable(results)
n = numel(results);
recording = strings(n, 1);
file = strings(n, 1);
frames = nan(n, 1);
frameInterval_ms = nan(n, 1);
roiPercent = nan(n, 1);
beats = nan(n, 1);
selectedCycles = nan(n, 1);
outputCurves = nan(n, 1);
cycleOutputMode = strings(n, 1);
cycleAggregationMethod = strings(n, 1);
groupCycleSD_percent = nan(n, 1);
groupCycleSD_RFU = nan(n, 1);
referenceAmplitude_RFU = nan(n, 1);
beatRate_bpm = nan(n, 1);
caAmplitude_RFU = nan(n, 1);
amplitude_dFF_percent = nan(n, 1);
f0_RFU = nan(n, 1);
deltaF_F0 = nan(n, 1);
decay30_ms = nan(n, 1);
decay50_ms = nan(n, 1);
decay75_ms = nan(n, 1);
upstroke_ms = nan(n, 1);
auc_RFU_s = nan(n, 1);
max_dCadt_RFU_per_s = nan(n, 1);
max_dFFdt_per_s = nan(n, 1);
totalWidth_frames = nan(n, 1);
totalWidth_ms = nan(n, 1);
peakTime_ms = nan(n, 1);
traceNormalized = false(n,1);
traceNormalizationScale_RFU = ones(n,1);
fluorescenceUnits = repmat("RFU",n,1);
decaySD=nan(n,2);decayMean=nan(n,2);decayRelativeStd=nan(n,2);
for k = 1:n
    r = results{k};
    s = r.summary;
    [decaySD(k,:),decayMean(k,:),decayRelativeStd(k,:)]=cand2_decay_std_metrics(r,false);
    recording(k) = string(r.baseName);
    file(k) = string(r.filePath);
    frames(k) = r.info.frames;
    frameInterval_ms(k) = 1000 * r.frameIntervalSeconds;
    roiPercent(k) = r.info.roiPercent;
    beats(k) = s.beatsDetected;
    selectedCycles(k) = retainedCycleCount(r);
    outputCurves(k) = size(r.beatMatrix, 2);
    if isfield(r, 'selectedBeatMatrix')
        outputCurves(k) = size(r.selectedBeatMatrix, 2);
    end
    cycleOutputMode(k) = string(fieldOrDefault(r, ...
        'cycleOutputMode', 'individual'));
    cycleAggregationMethod(k) = string(fieldOrDefault(r, ...
        'cycleAggregationMethod', 'retained cycles kept individually'));
    if isfield(r, 'beatMatrixUnnormalized')
        [groupCycleSD_percent(k), groupCycleSD_RFU(k), ...
            referenceAmplitude_RFU(k)] = ...
            nd2_group_cycle_sd(r.beatMatrixUnnormalized);
    elseif isfield(r, 'groupCycleSDPercent')
        groupCycleSD_percent(k) = r.groupCycleSDPercent;
        groupCycleSD_RFU(k) = r.groupCycleSD_RFU;
        referenceAmplitude_RFU(k) = r.groupCycleSDReferenceAmplitude_RFU;
    end
    beatRate_bpm(k) = s.beatRate_bpm;
    caAmplitude_RFU(k) = s.caAmplitude_RFU;
    amplitude_dFF_percent(k) = s.amplitude_dFF_percent;
    f0_RFU(k) = s.f0_RFU;
    deltaF_F0(k) = s.deltaF_F0;
    decay30_ms(k) = s.decay30_ms;
    decay50_ms(k) = s.decay50_ms;
    decay75_ms(k) = s.decay75_ms;
    upstroke_ms(k) = s.upstroke_ms;
    auc_RFU_s(k) = s.auc_RFU_s;
    max_dCadt_RFU_per_s(k) = s.max_dCadt_RFU_per_s;
    max_dFFdt_per_s(k) = s.max_dFFdt_per_s;
    totalWidth_frames(k) = s.totalWidth_frames;
    totalWidth_ms(k) = s.totalWidth_ms;
    peakTime_ms(k) = s.peakTime_ms;
    if isfield(r,'traceNormalizationEnabled') && ...
            r.traceNormalizationEnabled
        traceNormalized(k) = true;
        traceNormalizationScale_RFU(k) = r.traceNormalizationScaleRFU;
        fluorescenceUnits(k) = "normalized units";
    end
end
summaryPopulation = repmat("selected aligned Ca-transient cycles", n, 1);
summaryStatistic = repmat("mean", n, 1);
groupCycleSDUnits = repmat("% of median Ca-transient amplitude", n, 1);
groupCycleSDStage = repmat("pre-normalization", n, 1);
metrics = table(recording, file, frames, frameInterval_ms, roiPercent, ...
    beats, selectedCycles, outputCurves, cycleOutputMode, ...
    cycleAggregationMethod, groupCycleSD_percent, groupCycleSD_RFU, ...
    referenceAmplitude_RFU, beatRate_bpm, caAmplitude_RFU, f0_RFU, ...
    deltaF_F0, amplitude_dFF_percent, decay30_ms, decay50_ms, decay75_ms, ...
    upstroke_ms, auc_RFU_s, max_dCadt_RFU_per_s, max_dFFdt_per_s, ...
    totalWidth_frames, totalWidth_ms, peakTime_ms, summaryPopulation, ...
    summaryStatistic, groupCycleSDUnits, groupCycleSDStage);
metrics.TraceNormalized = traceNormalized;
metrics.TraceNormalizationScale_RFU = traceNormalizationScale_RFU;
metrics.FluorescenceUnits = fluorescenceUnits;
metrics.AlignmentMethod = string(cellfun(@cand2_alignment_info,results,'UniformOutput',false))';
metrics.CurveOutputScale = string(cellfun(@cand2_output_info,results,'UniformOutput',false))';
metrics.InitialMeanDecay30_ms=decayMean(:,1);metrics.InitialMeanDecay75_ms=decayMean(:,2);
metrics.InitialDecay30_SD_ms=decaySD(:,1);metrics.InitialDecay75_SD_ms=decaySD(:,2);
metrics.InitialDecay30_STD_over_mean_Decay30=decayRelativeStd(:,1);
metrics.InitialDecay75_STD_over_mean_Decay75=decayRelativeStd(:,2);
for key=wv_ca_metrics()
    name=key{1};
    metrics.(name)=cellfun(@(r)fieldOrDefault(r.summary,name,NaN),results(:));
    count=[name '_N'];
    metrics.(count)=cellfun(@(r)fieldOrDefault(r.summary,count,0),results(:));
end
metrics.KineticsReview_N=cellfun(@(r)fieldOrDefault(r.summary,'KineticsReview_N',NaN),results(:));
end

function [fig, cycleSummary, timeMs] = makeBatchFigure( ...
        results, imageTitle, showCycleTraces, grouping, buildFigure)
if nargin<5,buildFigure=true;end
n = numel(results);
[~, alignmentLabel] = cand2_alignment_info(results{1});
[outputScale,axisLabel,csvSuffix]=cand2_output_info(results{1});
cycleBlocks = cell(0, 1);
timeBlocks = cell(0, 1);
groupBlocks = cell(0, 1);
totalCount = 0;
retainedCount = 0;
for k = 1:n
    r = results{k};
    totalCount = totalCount + size(r.beatMatrix, 2);
    retainedCount = retainedCount + retainedCycleCount(r);
    if isfield(r, 'selectedBeatMatrix')
        cycles = r.selectedBeatMatrix';
    else
        cycles = cand2_cycle_output_matrix(r)';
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
    error('CAND2:NoSelectedCycles', ...
        'No Ca-transient cycles survived screening, so the summary Figure cannot be created.');
end
commonStart = max(cellfun(@(values) values(1), timeBlocks));
commonEnd = min(cellfun(@(values) values(end), timeBlocks));
if ~isfinite(commonStart) || ~isfinite(commonEnd) || commonEnd <= commonStart
    error('CAND2:NoCommonCycleTime', ...
        'The aligned Ca-cycle time ranges do not overlap.');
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
    fig=[];cycleSummary=nd2_grouped_mean_data(allCycles,cycleGroups,grouping);
    cycleSummary.outputUnitSuffix=csvSuffix;return
end
if nargin < 2 || strlength(string(imageTitle)) == 0
    heading = sprintf(['ND2 Ca-Transient Comparison | Waveform Viewer ' ...
        'alignment: %s | %d recordings'], alignmentLabel, n);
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
subtitle = sprintf(['%s-aligned Ca transients | %d/%d cycles retained | ' ...
    '%d %s | %s'], alignmentLabel, retainedCount, totalCount, size(allCycles, 1), ...
    outputDescription, summaryDescription);
grouping.yAxisLabel=axisLabel;
grouping.autoYLimits=outputScale=="rfu";
[fig, cycleSummary] = nd2_make_grouped_cycle_figure( ...
    allCycles, timeMs, cycleGroups, grouping, heading, subtitle, ...
    'off', showCycleTraces);
cycleSummary.outputUnitSuffix=csvSuffix;
end

function grouping = normalizeBatchGrouping(grouping, results)
n = numel(results);
figureModes = groupingFigureModes(grouping);
figureMode = figureModes(1);
if ~isfield(grouping, 'labels') || numel(grouping.labels) ~= n
    grouping = struct( ...
        'labels', repmat("All recordings", n, 1), ...
        'groupNumbers', ones(n,1), ...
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
if isfield(grouping,'groupNames')
    suppliedOrder = string(grouping.groupNames(:));
    suppliedOrder = unique(suppliedOrder(ismember(suppliedOrder,observedNames)), ...
        'stable');
    groupNames = [suppliedOrder; observedNames(~ismember(observedNames,suppliedOrder))];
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
showTraceCount = true;
if isfield(grouping,'showTraceCountInLegend') && ...
        ~isempty(grouping.showTraceCountInLegend)
    showTraceCount = logical(grouping.showTraceCountInLegend);
end
[~,groupNumbers] = ismember(labels,groupNames);
grouping = struct('labels', labels, 'groupNumbers', groupNumbers, ...
    'groupNames', groupNames, ...
    'groupColors', min(1, max(0, groupColors)), 'meanMode', meanMode, ...
    'showTraceCountInLegend', showTraceCount, ...
    'figureMode', figureMode, 'figureModes', figureModes);
end

function modes = groupingFigureModes(grouping)
[medianModes,meanModes] = nd2_export_figure_modes();
validModes = [medianModes meanModes];
modes = strings(1,0);
if isfield(grouping,'figureModes') && ~isempty(grouping.figureModes)
    candidates = lower(string(grouping.figureModes(:)'));
    modes = unique(candidates(ismember(candidates,validModes)),'stable');
end
if isempty(modes) && isfield(grouping, 'figureMode') && ...
        ~isempty(grouping.figureMode)
    candidate = lower(string(grouping.figureMode));
    if isscalar(candidate) && ismember(candidate,validModes)
        modes = candidate;
    end
end
if isempty(modes), modes = medianModes; end
end

function [figPaths,pngPaths,noSubtitleFigPaths,noSubtitlePngPaths] = ...
        summaryImagePaths(outputDirectory,imageBaseName,figureModes)
count = numel(figureModes);
figPaths = strings(count,1); pngPaths = strings(count,1);
noSubtitleFigPaths = strings(count,1); noSubtitlePngPaths = strings(count,1);
for index = 1:count
    if count == 1
        stem = imageBaseName;
    else
        switch figureModes(index)
            case "median_traces", suffix = "median_bold_traces";
            case {"median_only","median_population_envelope","median_population_envelope_simple","median_std"}
                suffix = figureModes(index);
            case "traces", suffix = "mean_and_traces";
            case "mean_only", suffix = "mean_only";
            case "population_envelope", suffix = "population_envelope";
            case "population_envelope_simple", suffix = "population_envelope_simple";
            case "mean_std", suffix = "mean_plus_std";
        end
        stem = imageBaseName + "_" + suffix;
    end
    figPaths(index) = string(fullfile(char(outputDirectory),char(stem+".fig")));
    pngPaths(index) = string(fullfile(char(outputDirectory),char(stem+".png")));
    noSubtitleFigPaths(index) = string(fullfile(char(outputDirectory), ...
        char(stem+"_no_subtitle.fig")));
    noSubtitlePngPaths(index) = string(fullfile(char(outputDirectory), ...
        char(stem+"_no_subtitle.png")));
end
end

function groupedPath=writeGroupAssignments(results, grouping, csvPath)
n = numel(results);
Recording = strings(n, 1);
File = strings(n, 1);
ExperimentalGroup = grouping.labels(:);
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
assignmentTable = table(Recording, File, ExperimentalGroup, ColorHex, ...
    Color_R, Color_G, Color_B, OutputCurves, FinalMeanMode);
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
