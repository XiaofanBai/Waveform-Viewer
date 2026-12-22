function [fig, summary] = nd2_make_grouped_cycle_figure( ...
        cycles, timeMs, cycleGroups, grouping, heading, subtitle, ...
        visibility, showCycleTraces)
%ND2_MAKE_GROUPED_CYCLE_FIGURE Plot grouped traces and summary curves.

arguments
    cycles double
    timeMs double
    cycleGroups string
    grouping struct
    heading
    subtitle
    visibility = 'off'
    showCycleTraces (1, 1) logical = true
end

cycles = double(cycles);
timeMs = double(timeMs(:)');
cycleGroups = string(cycleGroups(:));
if size(cycles, 2) ~= numel(timeMs) && size(cycles, 1) == numel(timeMs)
    cycles = cycles';
end
if size(cycles, 2) ~= numel(timeMs) || size(cycles, 1) ~= numel(cycleGroups)
    error('APND2:GroupedCycleSizeMismatch', ...
        'Each AP cycle must have one group label and one value per time point.');
end
finiteRows = all(isfinite(cycles), 2);
cycles = cycles(finiteRows, :);
cycleGroups = cycleGroups(finiteRows);
if isempty(cycles)
    error('APND2:NoCycles', 'There are no finite AP cycles to plot.');
end

[groupNames, groupColors, meanMode, showTraceCount] = ...
    validateGrouping(grouping, cycleGroups);
displayMode = resolveDisplayMode(grouping, showCycleTraces);
[medianModes, meanModes] = nd2_export_figure_modes();
[boldMedian, styleIndex] = ismember(displayMode, medianModes);
plotMode = displayMode;
summaryTag = '';
pooledRepresentative = false(size(cycleGroups));
if boldMedian
    plotMode = meanModes(styleIndex);
    summaryTag = 'medianRepresentativeTrace';
end
if boldMedian && meanMode == "pooled"
    pooledRepresentative(nd2_closest_to_median(cycles)) = true;
end
present = arrayfun(@(name) any(cycleGroups == name), groupNames);
groupNames = groupNames(present);
groupColors = groupColors(present, :);
groupFileCounts = nan(numel(groupNames), 1);
if isfield(grouping, 'labels')
    recordingGroups = string(grouping.labels(:));
    for groupNumber = 1:numel(groupNames)
        groupFileCounts(groupNumber) = sum( ...
            recordingGroups == groupNames(groupNumber));
    end
end

fig = figure('Visible', char(visibility), 'Color', 'w', ...
    'Name', char(string(heading)), 'NumberTitle', 'off', ...
    'Position', [35 35 1500 1000]);
ax = axes(fig, 'Position', [0.075 0.105 0.88 0.79]);
hold(ax, 'on');

groupTraceHandles = gobjects(numel(groupNames), 1);
groupSummaryHandles = gobjects(numel(groupNames), 1);
groupCounts = zeros(numel(groupNames), 1);
groupMeans = nan(numel(timeMs), numel(groupNames));
groupSEMs = nan(numel(timeMs), numel(groupNames));
groupWeights=cell(numel(groupNames),1);
groupSTDs = nan(numel(timeMs), numel(groupNames));
groupP10 = nan(numel(timeMs), numel(groupNames));
groupP25 = nan(numel(timeMs), numel(groupNames));
groupP75 = nan(numel(timeMs), numel(groupNames));
groupP90 = nan(numel(timeMs), numel(groupNames));

for groupNumber = 1:numel(groupNames)
    groupMask = cycleGroups == groupNames(groupNumber);
    groupCycles = cycles(groupMask, :);
    groupCounts(groupNumber) = size(groupCycles, 1);
    [groupMean, groupSEM, groupWeights{groupNumber}] = nd2_robust_cycle_summary(groupCycles, 0.20);
    groupMeans(:, groupNumber) = groupMean;
    groupSEMs(:, groupNumber) = groupSEM;
    groupSTDs(:, groupNumber) = std(groupCycles, 0, 1)';
    ordered=sort(double(groupCycles),1);
    groupP10(:, groupNumber) = pointwisePercentile(ordered, 10);
    groupP25(:, groupNumber) = pointwisePercentile(ordered, 25);
    groupP75(:, groupNumber) = pointwisePercentile(ordered, 75);
    groupP90(:, groupNumber) = pointwisePercentile(ordered, 90);
    color = groupColors(groupNumber, :);

    groupCenter = groupMean;
    groupLabel = groupMeanLabel(groupNames(groupNumber), ...
        groupFileCounts(groupNumber), groupCounts(groupNumber), showTraceCount);
    traceMask = ~pooledRepresentative(groupMask);
    if boldMedian && meanMode == "per_group"
        representativeIndex = nd2_closest_to_median(groupCycles);
        groupCenter = groupCycles(representativeIndex,:)';
        traceMask(representativeIndex) = false;
        groupLabel = traceLegendLabel(groupNames(groupNumber), ...
            groupCounts(groupNumber), showTraceCount);
    end

    if plotMode == "traces"
        if ~boldMedian
            upper = (groupMean + groupSEM)';
            lower = (groupMean - groupSEM)';
            fill(ax, [timeMs fliplr(timeMs)], [upper fliplr(lower)], ...
                color, 'FaceAlpha', 0.10, 'EdgeColor', 'none', ...
                'HandleVisibility', 'off');
        end
        if any(traceMask)
            traceLines = plot(ax, timeMs, groupCycles(traceMask,:)', ...
                'Color', [color 0.38], 'LineWidth', 1.25, 'HandleVisibility', 'off');
            if meanMode == "pooled"
                set(traceLines(1), 'HandleVisibility', 'on', ...
                    'DisplayName', traceLegendLabel(groupNames(groupNumber), ...
                    groupCounts(groupNumber), showTraceCount));
                groupTraceHandles(groupNumber) = traceLines(1);
            end
        end
    end

    if meanMode == "per_group"
        drawDistribution(ax, timeMs, groupCenter, ...
            groupSTDs(:, groupNumber), groupP10(:, groupNumber), ...
            groupP25(:, groupNumber), groupP75(:, groupNumber), ...
            groupP90(:, groupNumber), color, plotMode);
        groupSummaryHandles(groupNumber) = plot(ax, timeMs, groupCenter, ...
            'Color', color, 'LineWidth', 4.0, 'Tag', summaryTag, 'DisplayName', groupLabel);
    end
end

if meanMode == "pooled"
    groupTraceHandles = groupTraceHandles(isgraphics(groupTraceHandles));
    [pooledMean, pooledSEM, pooledWeights] = ...
        nd2_robust_cycle_summary(cycles, 0.20);
    pooledSTD = std(cycles, 0, 1)';
    ordered=sort(double(cycles),1);
    pooledP10 = pointwisePercentile(ordered, 10);
    pooledP25 = pointwisePercentile(ordered, 25);
    pooledP75 = pointwisePercentile(ordered, 75);
    pooledP90 = pointwisePercentile(ordered, 90);
    meanCurves = pooledMean;
    semCurves = pooledSEM;
    stdCurves = pooledSTD;
    percentile10 = pooledP10;
    percentile25 = pooledP25;
    percentile75 = pooledP75;
    percentile90 = pooledP90;
    meanLabels = "All groups pooled";
    meanColors = [0 0 0];
    pooledCenter = pooledMean;
    pooledColor = [0 0 0];
    distributionColor = [0.20 0.20 0.20];
    pooledLabel = pooledMeanLabel(sum(groupFileCounts, 'omitnan'), ...
        size(cycles, 1), showTraceCount);
    if boldMedian
        pooledCenter = cycles(pooledRepresentative,:)';
        representativeGroup = cycleGroups(pooledRepresentative);
        pooledColor = groupColors(groupNames == representativeGroup,:);
        distributionColor = pooledColor;
        pooledLabel = traceLegendLabel("Closest to pooled median (" + representativeGroup + ")", ...
            size(cycles,1),showTraceCount);
    end
    drawDistribution(ax, timeMs, pooledCenter, pooledSTD, pooledP10, ...
        pooledP25, pooledP75, pooledP90, distributionColor, plotMode);
    pooledTrace = plot(ax, timeMs, pooledCenter, 'Color', pooledColor, ...
        'LineWidth', 4.0, 'Tag', summaryTag, 'DisplayName', pooledLabel);
    legendHandles = [groupTraceHandles(:); pooledTrace];
    weights = {pooledWeights};
else
    meanCurves = groupMeans;
    semCurves = groupSEMs;
    stdCurves = groupSTDs;
    percentile10 = groupP10;
    percentile25 = groupP25;
    percentile75 = groupP75;
    percentile90 = groupP90;
    meanLabels = groupNames;
    meanColors = groupColors;
    legendHandles = groupSummaryHandles(isgraphics(groupSummaryHandles));
    weights = groupWeights;
end

if ~isempty(legendHandles)
    uistack(legendHandles, 'top');
end
grid(ax, 'off');
box(ax, 'on');
set(ax, 'FontName', 'Arial', 'FontSize', 12, 'LineWidth', 1.1, ...
    'TickDir', 'in', 'XMinorTick', 'off', 'YMinorTick', 'off');
xlabel(ax, 'Time (ms)', 'FontSize', 13);
axisLabel='Normalized fluorescence';
if isfield(grouping,'yAxisLabel'),axisLabel=grouping.yAxisLabel;end
ylabel(ax, axisLabel, 'FontSize', 13);
xlim(ax, [timeMs(1) timeMs(end)]);
if isfield(grouping,'autoYLimits') && grouping.autoYLimits
    ylim(ax,'auto');
else
    bounds=ylim(ax);
    ylim(ax,[min(-0.15,bounds(1)) max(1.15,bounds(2))]);
end
title(ax, char(string(subtitle)), 'Interpreter', 'none', 'FontSize', 15, ...
    'FontWeight', 'normal');
sgtitle(fig, char(string(heading)), 'Interpreter', 'none', 'FontSize', 17, ...
    'FontWeight', 'normal');
if ~isempty(legendHandles)
    legend(ax, legendHandles, 'Location', 'northeast', ...
        'FontSize', 10, 'Box', 'on', 'Interpreter', 'none');
end

summary = struct( ...
    'robustMean', meanCurves, ...
    'robustSEM', semCurves, ...
    'meanCurves', meanCurves, ...
    'semCurves', semCurves, ...
    'stdCurves', stdCurves, ...
    'percentile10', percentile10, ...
    'percentile25', percentile25, ...
    'percentile75', percentile75, ...
    'percentile90', percentile90, ...
    'meanLabels', meanLabels, ...
    'meanColors', meanColors, ...
    'meanMode', meanMode, ...
    'groupNames', groupNames, 'groupMeans', groupMeans, ...
    'groupColors', groupColors, ...
    'groupFileCounts', groupFileCounts, ...
    'groupCounts', groupCounts, ...
    'displayMode', displayMode, ...
    'showTraceCountInLegend', showTraceCount, ...
    'weights', {weights});
end

function mode = resolveDisplayMode(grouping, showCycleTraces)
if showCycleTraces
    mode = "traces";
else
    mode = "mean_only";
end
if isfield(grouping, 'figureMode') && ~isempty(grouping.figureMode)
    candidate = lower(string(grouping.figureMode));
    [medianModes,meanModes] = nd2_export_figure_modes();
    if ismember(candidate, [medianModes meanModes])
        mode = candidate;
    end
end
end

function drawDistribution(ax, timeMs, center, standardDeviation, ...
        percentile10, percentile25, percentile75, percentile90, ...
        color, displayMode)
if ismember(displayMode,["population_envelope","population_envelope_simple"])
    if displayMode == "population_envelope"
        fill(ax, [timeMs fliplr(timeMs)], ...
            [percentile90' fliplr(percentile10')], color, ...
            'FaceAlpha', 0.12, 'EdgeColor', 'none', ...
            'HandleVisibility', 'off', 'Tag', 'populationEnvelope10_90');
    end
    fill(ax, [timeMs fliplr(timeMs)], ...
        [percentile75' fliplr(percentile25')], color, ...
        'FaceAlpha', 0.28, 'EdgeColor', 'none', ...
        'HandleVisibility', 'off', 'Tag', 'populationEnvelope25_75');
elseif displayMode == "mean_std"
    upper = center + standardDeviation;
    fill(ax, [timeMs fliplr(timeMs)], ...
        [upper' fliplr(center')], color, ...
        'FaceAlpha', 0.15, 'EdgeColor', 'none', ...
        'HandleVisibility', 'off', 'Tag', 'meanStdEnvelope');
    plot(ax, timeMs, upper, 'Color', 0.72 * color, ...
        'LineWidth', 1.25, 'HandleVisibility', 'off', ...
        'Tag', 'meanStdUpper');
end
end

function values = pointwisePercentile(samples, percentile)
% The four percentile levels share one column-wise sort.
sampleCount = size(samples, 1);
if sampleCount == 1
    values = samples(1, :)';
    return
end
position = 1 + (sampleCount - 1) * percentile / 100;
lowerIndex = floor(position);
upperIndex = ceil(position);
fraction = position - lowerIndex;
values = ((1 - fraction) * samples(lowerIndex, :) + ...
    fraction * samples(upperIndex, :))';
end

function label = groupMeanLabel(groupName, fileCount, curveCount, showCount)
if isempty(showCount)
    if isfinite(fileCount)
        label = sprintf('%s mean (%d files, %d curves)', ...
            char(groupName), fileCount, curveCount);
    else
        label = sprintf('%s mean (%d curves)', char(groupName), curveCount);
    end
elseif showCount
    label = sprintf('%s (n=%d)', char(groupName), curveCount);
else
    label = char(groupName);
end
end

function label = traceLegendLabel(groupName, curveCount, showCount)
if ~isempty(showCount) && showCount
    label = sprintf('%s (n=%d)', char(groupName), curveCount);
else
    label = char(groupName);
end
end

function label = pooledMeanLabel(fileCount, curveCount, showCount)
if isempty(showCount) && isfinite(fileCount) && fileCount > 0
    label = sprintf('Pooled mean (%d files, %d curves)', ...
        fileCount, curveCount);
elseif isempty(showCount)
    label = sprintf('Pooled mean (%d curves)', curveCount);
elseif showCount
    label = sprintf('Pooled mean (n=%d)', curveCount);
else
    label = 'Pooled mean';
end
end

function [groupNames, groupColors, meanMode, showTraceCount] = ...
        validateGrouping(grouping, cycleGroups)
showTraceCount = [];
requiredFields = {'groupNames', 'groupColors', 'meanMode'};
hasFields = all(isfield(grouping, requiredFields));
if ~hasFields
    groupNames = unique(cycleGroups, 'stable');
    groupColors = lines(max(7, numel(groupNames)));
    groupColors = groupColors(1:numel(groupNames), :);
    meanMode = "pooled";
    return
end

groupNames = string(grouping.groupNames(:));
groupColors = double(grouping.groupColors);
meanMode = lower(string(grouping.meanMode));
if isfield(grouping, 'showTraceCountInLegend') && ...
        ~isempty(grouping.showTraceCountInLegend)
    showTraceCount = logical(grouping.showTraceCountInLegend);
end
if size(groupColors, 1) ~= numel(groupNames) || size(groupColors, 2) ~= 3
    error('APND2:BadGroupColors', ...
        'There must be one RGB color for every experimental group.');
end
if ~ismember(meanMode, ["per_group", "pooled"])
    error('APND2:BadGroupMeanMode', ...
        'Group mean mode must be per_group or pooled.');
end
unknownGroups = setdiff(unique(cycleGroups), groupNames);
if ~isempty(unknownGroups)
    error('APND2:UnknownCycleGroup', ...
        'Every AP cycle group must be present in the group configuration.');
end
groupColors = min(1, max(0, groupColors));
end
