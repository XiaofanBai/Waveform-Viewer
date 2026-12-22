function [fig, summary] = nd2_make_cycle_figure(cycles, timeMs, heading, subtitle, visibility, cycleLabel, plotStyle)
%ND2_MAKE_CYCLE_FIGURE Plot screened cycles and their arithmetic mean.

if nargin < 5 || isempty(visibility)
    visibility = 'off';
end
if nargin < 6 || isempty(cycleLabel)
    cycleLabel = 'Selected AP cycles';
end
if nargin < 7 || isempty(plotStyle)
    plotStyle = struct();
end
plotStyle = completePlotStyle(plotStyle);
cycles = double(cycles);
timeMs = double(timeMs(:)');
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

[robustMean, robustSEM, weights] = nd2_robust_cycle_summary(cycles, 0.20);
fig = figure('Visible', visibility, 'Color', 'w', ...
    'Name', char(heading), 'NumberTitle', 'off', ...
    'Position', [35 35 1500 1000]);
ax = axes(fig, 'Position', [0.075 0.105 0.88 0.79]);
hold(ax, 'on');

upper = (robustMean + robustSEM)';
lower = (robustMean - robustSEM)';
if plotStyle.ShowSEM
    fill(ax, [timeMs fliplr(timeMs)], [upper fliplr(lower)], ...
        [0.122 0.467 0.706], 'FaceAlpha', plotStyle.SEMFaceAlpha, ...
        'EdgeColor', 'none', 'HandleVisibility', 'off');
end

cycleLines = gobjects(0);
if plotStyle.ShowCycleTraces
    cycleLines = plot(ax, timeMs, cycles', 'Color', plotStyle.CycleColor, ...
        'LineWidth', plotStyle.CycleLineWidth);
    set(cycleLines, 'HandleVisibility', 'off');
    set(cycleLines(1), 'HandleVisibility', 'on', ...
        'DisplayName', char(cycleLabel));
end

[apd50X, apd50Level] = repolarizationCrossing(timeMs, robustMean, 50);
[apd90X, apd90Level] = repolarizationCrossing(timeMs, robustMean, 90);
if plotStyle.ShowLandmarks
    drawLandmark(ax, apd50X, apd50Level, '--');
    drawLandmark(ax, apd90X, apd90Level, '-.');
end

meanLine = plot(ax, timeMs, robustMean, 'Color', [0 0 0], ...
    'LineWidth', plotStyle.MeanLineWidth, 'DisplayName', 'Arithmetic mean');
uistack(meanLine, 'top');

if plotStyle.ShowGrid
    grid(ax, 'on');
else
    grid(ax, 'off');
end
box(ax, 'on');
set(ax, 'FontName', 'Arial', 'FontSize', 12, ...
    'LineWidth', plotStyle.AxesLineWidth, ...
    'TickDir', 'in', 'XMinorTick', 'off', 'YMinorTick', 'off');
xlabel(ax, 'Time (ms)', 'FontSize', 13);
ylabel(ax, plotStyle.YAxisLabel, 'FontSize', 13);
xlim(ax, [timeMs(1) timeMs(end)]);
if plotStyle.AutoYLimits,ylim(ax,'auto');else,ylim(ax,[-0.15 1.15]);end
title(ax, char(subtitle), 'Interpreter', 'none', 'FontSize', 15, ...
    'FontWeight', 'normal');
sgtitle(fig, char(heading), 'Interpreter', 'none', 'FontSize', 17, ...
    'FontWeight', 'normal');
if plotStyle.ShowCycleTraces
    legendHandles = [cycleLines(1) meanLine];
else
    legendHandles = meanLine;
end
legend(ax, legendHandles, 'Location', 'northeast', ...
    'FontSize', 11, 'Box', 'on');

summary = struct('robustMean', robustMean, 'robustSEM', robustSEM, ...
    'weights', weights, 'APD50_crossing_ms', apd50X, ...
    'APD90_crossing_ms', apd90X);
end

function plotStyle = completePlotStyle(plotStyle)
defaults = struct( ...
    'ShowLandmarks', true, ...
    'ShowGrid', true, ...
    'ShowCycleTraces', true, ...
    'ShowSEM', true, ...
    'YAxisLabel', 'Normalized fluorescence', ...
    'AutoYLimits', false, ...
    'CycleLineWidth', 0.7, ...
    'CycleColor', [0.122 0.467 0.706 0.13], ...
    'MeanLineWidth', 2.5, ...
    'SEMFaceAlpha', 0.15, ...
    'AxesLineWidth', 0.9);
names = fieldnames(defaults);
for idx = 1:numel(names)
    name = names{idx};
    if ~isfield(plotStyle, name) || isempty(plotStyle.(name))
        plotStyle.(name) = defaults.(name);
    end
end
end

function [crossingX, level] = repolarizationCrossing(timeMs, waveform, percent)
preCount = max(1, min(numel(waveform), round(0.10 * numel(waveform))));
baseline = median(waveform(1:preCount), 'omitnan');
[peak, peakIndex] = max(waveform);
level = baseline + (1 - percent / 100) * (peak - baseline);
crossingX = NaN;
afterPeak = waveform(peakIndex:end);
relativeIndex = find(afterPeak <= level, 1, 'first');
if isempty(relativeIndex) || relativeIndex == 1
    return
end
rightIndex = peakIndex + relativeIndex - 1;
leftIndex = rightIndex - 1;
y1 = waveform(leftIndex);
y2 = waveform(rightIndex);
if abs(y2 - y1) <= eps
    crossingX = timeMs(rightIndex);
else
    fraction = (level - y1) / (y2 - y1);
    crossingX = timeMs(leftIndex) + fraction * ...
        (timeMs(rightIndex) - timeMs(leftIndex));
end
end

function drawLandmark(ax, crossingX, level, lineStyle)
if ~isfinite(crossingX) || ~isfinite(level)
    return
end
yline(ax, level, lineStyle, 'Color', [0.48 0.48 0.48], ...
    'LineWidth', 0.9, 'HandleVisibility', 'off');
xline(ax, crossingX, lineStyle, 'Color', [0.48 0.48 0.48], ...
    'LineWidth', 0.9, 'HandleVisibility', 'off');
end
