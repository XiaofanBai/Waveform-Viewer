function [cleanCycles, keepMask, audit] = nd2_select_cycles(cycles, timeMs, label, profile)
%ND2_SELECT_CYCLES Interactive aligned-cycle screening GUI.
%
% The AP profile offers five optional screening stages. A Ca profile can
% supply a different metric function and duration fields while retaining
% the identical quality-control interface. Available AP stages are:
%   1. Correlation, MSE-IQR, pre-upstroke, and tail filters
%   2. Roughness filter
%   3. APD30 lower and upper limits
%   4. APD50 lower and upper limits
%   5. APD80 lower and upper limits
% profile.EnabledMethods optionally enables the four step-1 controls,
% roughness, and the three APD ranges independently (eight flags total).
% All methods default to off. With none enabled, all input cycles pass
% through and an audit is returned without opening any screening windows.
%
% Sliders update the selection live. Individual AP lines can also be
% toggled by clicking them. The thick line is the accepted trace closest
% to the pointwise median.

if nargin < 3
    label = '';
end
if nargin < 4 || isempty(profile)
    profile = defaultProfile();
else
    profile = completeProfile(profile);
end
timeMs = timeMs(:)';
originalCount = size(cycles, 1);
indices = (1:originalCount)';
cycleMetrics = profile.MetricsFunction(cycles, timeMs(:));
if isfield(profile,'MeasuredAPD') && istable(profile.MeasuredAPD) && ...
        height(profile.MeasuredAPD)==originalCount
    for field=string(profile.MeasuredAPD.Properties.VariableNames)
        cycleMetrics.(field)=profile.MeasuredAPD.(field);
    end
end
audit = addvars(cycleMetrics, (1:originalCount)', ...
    repmat("PENDING", originalCount, 1), strings(originalCount, 1), ...
    'Before', 1, 'NewVariableNames', {'Cycle', 'Status', 'RemovalStage'});

if originalCount==0
    cleanCycles=cycles;
    keepMask=false(0,1);
    return
end
currentCycles = cycles;
stepIndex = 0;
if any(profile.EnabledMethods(1:4))
    stepIndex = stepIndex + 1;
    [currentCycles, localKeep, reasons, review] = runStep1Quality(currentCycles, timeMs, ...
        label, cycleMetrics, stepIndex, profile.StepTotal, ...
        profile.EnabledMethods(1:4));
    audit=recordReview(audit,indices,review,stepIndex);
    audit.RemovalStage(indices(~localKeep)) = sprintf('Step %d - ',stepIndex) + reasons(~localKeep);
    indices = indices(localKeep);
    cycleMetrics = cycleMetrics(localKeep, :);
    if isempty(currentCycles)
        cleanCycles = cycles([],:);
        keepMask = false(originalCount, 1);
        audit = finalizeAudit(audit, keepMask);
        return
    end
end

if profile.EnabledMethods(5)
    stepIndex = stepIndex + 1;
    [currentCycles, localKeep, reasons, review] = runStep2Roughness(currentCycles, ...
        timeMs, label, cycleMetrics, stepIndex, profile.StepTotal);
    audit=recordReview(audit,indices,review,stepIndex);
    audit.RemovalStage(indices(~localKeep)) = sprintf('Step %d - ',stepIndex) + reasons(~localKeep);
    indices = indices(localKeep);
    cycleMetrics = cycleMetrics(localKeep, :);
    if isempty(currentCycles)
        cleanCycles = cycles([],:);
        keepMask = false(originalCount, 1);
        audit = finalizeAudit(audit, keepMask);
        return
    end
end

for durationIndex = 1:numel(profile.DurationPercentages)
    if ~profile.EnabledMethods(5+durationIndex),continue;end
    percentage = profile.DurationPercentages(durationIndex);
    stepIndex = stepIndex + 1;
    metricName = sprintf('%s%d', profile.DurationPrefix, percentage);
    groupTitle = sprintf('%s Range Filter', metricName);
    controlNumber = 6 + 2 * (durationIndex - 1);
    [currentCycles, localKeep, reasons, review] = runStepDurationRange( ...
        currentCycles, timeMs, label, stepIndex, profile.StepTotal, ...
        percentage, profile.DurationPrefix, groupTitle, ...
        sprintf('%d. %s lower', controlNumber, metricName), ...
        sprintf('%d. %s upper', controlNumber + 1, metricName), ...
        durationColor(durationIndex), cycleMetrics);
    audit=recordReview(audit,indices,review,stepIndex);
    audit.RemovalStage(indices(~localKeep)) = sprintf('Step %d - ',stepIndex) + reasons(~localKeep);
    indices = indices(localKeep);
    cycleMetrics = cycleMetrics(localKeep, :);
    if isempty(currentCycles)
        cleanCycles = cycles([],:);
        keepMask = false(originalCount, 1);
        audit = finalizeAudit(audit, keepMask);
        return
    end
end

cleanCycles = currentCycles;
keepMask = false(originalCount, 1);
keepMask(indices) = true;
audit = finalizeAudit(audit, keepMask);
end

function [output, finalKeep, reasons, review] = runStep1Quality(cycles, timeMs, label, ...
        cycleMetrics, stepIndex, stepTotal, enabledMethods)
correlations = cycleMetrics.Correlation;
meanSquaredErrors = cycleMetrics.MSE;
correlations(~isfinite(correlations)) = 0;
meanSquaredErrors = fillNonfinite(meanSquaredErrors, safeMax(meanSquaredErrors) * 10);

q1MSE = percentile(meanSquaredErrors, 25);
q3MSE = percentile(meanSquaredErrors, 75);
iqrMSE = q3MSE - q1MSE;
correlationMinimum = 0.88;
iqrMultiplier = 1.5;

preLevel = cycleMetrics.PreUpstrokeLevel;
tailLevel = cycleMetrics.TailLevel;
preLevel = fillNonfinite(preLevel, safeMax(preLevel) * 10);
tailLevel = fillNonfinite(tailLevel, safeMax(tailLevel) * 10);
[q1Pre, q3Pre] = iqrBounds(preLevel);
[q1Tail, q3Tail] = iqrBounds(tailLevel);
preDefault = max(0.02, min(q3Pre + 1.5 * (q3Pre - q1Pre), median(preLevel) * 3));
tailDefault = max(0.02, min(q3Tail + 1.5 * (q3Tail - q1Tail), median(tailLevel) * 3));
preMaximum = max(safeMax(preLevel) * 1.1, 0.5);
tailMaximum = max(safeMax(tailLevel) * 1.1, 0.5);

definitions = makeDefinitions(4);
definitions(1) = makeDefinition('1. Corr min', 'Min correlation', correlations, ...
    [0.30 0.55 0.85], '%.3f', max(0, min(correlations)-0.05), 1, @(v) v, ...
    ['Similarity to the median cycle. Higher values require a closer ' ...
    'shape match.']);
definitions(2) = makeDefinition('2. IQR k (MSE <= Q3 + k*IQR)', 'IQR multiplier k', ...
    meanSquaredErrors, [0.30 0.55 0.85], '%.2f', 0, 8, ...
    @(v) q3MSE + v * iqrMSE, ...
    ['Shape-error outlier limit. Lower k removes cycles farther from ' ...
    'the median.']);
definitions(3) = makeDefinition('3. Pre-upstroke max', 'Max pre-level', preLevel, ...
    [0.55 0.25 0.75], '%.3f', 0, preMaximum, @(v) v, ...
    ['Maximum normalized signal before the upstroke. Lower values reject ' ...
    'elevated or noisy baselines.']);
definitions(4) = makeDefinition('4. Tail level max', 'Max tail level', tailLevel, ...
    [0.10 0.55 0.65], '%.3f', 0, tailMaximum, @(v) v, ...
    ['Maximum normalized signal at cycle end. Lower values reject ' ...
    'incomplete repolarization.']);

defaults = [correlationMinimum iqrMultiplier preDefault tailDefault];
selectAllValues = [definitions(1).min definitions(2).max preMaximum tailMaximum];
active=find(enabledMethods(:)');
definitions=definitions(active);
defaults=defaults(active);
selectAllValues=selectAllValues(active);
passFunctions = {@(v) correlations >= v, @(v) meanSquaredErrors <= q3MSE + v * iqrMSE, ...
    @(v) preLevel <= v, @(v) tailLevel <= v};
reasonLabels = ["Correlation to median cycle below minimum", ...
    "Shape error (MSE / IQR) above limit", "Pre-upstroke level above maximum", ...
    "End-of-cycle tail level above maximum"];
[output, finalKeep, reasons, review] = runFilterScreen(cycles, timeMs, label, stepIndex, stepTotal, ...
    'Quality + Boundary Filters', definitions, defaults, selectAllValues, ...
    passFunctions(active), reasonLabels(active));
end

function [output, finalKeep, reasons, review] = runStep2Roughness(cycles, timeMs, label, ...
        cycleMetrics, stepIndex, stepTotal)
roughness = cycleMetrics.Roughness;
roughness = fillNonfinite(roughness, safeMax(roughness) * 10);
[q1Rough, q3Rough] = iqrBounds(roughness);
roughDefault = max(1e-9, min(q3Rough + 1.5 * (q3Rough - q1Rough), median(roughness) * 3));
roughMaximum = safeMax(roughness) * 1.05;
if roughMaximum <= 0
    roughMaximum = 1e-3;
end

definitions = makeDefinitions(1);
definitions(1) = makeDefinition('5. Roughness max', 'Max roughness', roughness, ...
    [0.20 0.65 0.30], '%.5f', 0, roughMaximum, @(v) v);
[output, finalKeep, reasons, review] = runFilterScreen(cycles, timeMs, label, stepIndex, stepTotal, ...
    'Roughness Filter', definitions, roughDefault, roughMaximum, ...
    {@(v) roughness <= v}, "Roughness above maximum");
end

function [output, finalKeep, reasons, review] = runStepDurationRange(cycles, timeMs, label, ...
        stepIndex, stepTotal, percentage, durationPrefix, groupTitle, ...
        lowerTitle, upperTitle, color, cycleMetrics)
durationValues = cycleMetrics.(sprintf('%s%d_ms', durationPrefix, percentage));
missingCount=nnz(~isfinite(durationValues));
durationValues = fillNaN(durationValues);
durationMaximum = safeMax(durationValues) * 1.05;
if durationMaximum <= 0
    durationMaximum = 1000;
end
definitions = makeDefinitions(2);
definitions(1) = makeDefinition(lowerTitle, 'Lower limit (ms)', durationValues, color, ...
    '%.1f', 0, durationMaximum, @(v) v);
definitions(2) = makeDefinition(upperTitle, 'Upper limit (ms)', durationValues, color, ...
    '%.1f', 0, durationMaximum, @(v) v);
if missingCount>0
    definitions(1).explanation=sprintf('%d missing durations. Review substituted values (median, or zero if all missing).',missingCount);
end
defaults = [0 durationMaximum];
selectAllValues = defaults;
passFunctions = {@(v) durationValues >= v, @(v) durationValues <= v};
metric = string(durationPrefix) + percentage;
reasonLabels = [metric + " below lower limit", metric + " above upper limit"];
landmarkPercentage=NaN;
if strcmpi(durationPrefix,'APD') && ismember(percentage,[30 50 80])
    landmarkPercentage=percentage;
end
[output, finalKeep, reasons, review] = runFilterScreen(cycles, timeMs, label, stepIndex, stepTotal, ...
    groupTitle, definitions, defaults, selectAllValues, passFunctions, reasonLabels, ...
    landmarkPercentage,cycleMetrics);
end

function [output, finalKeep, reasons, review] = runFilterScreen(cycles, timeMs, label, ...
        stepIndex, stepTotal, groupTitle, definitions, defaults, selectAllValues, ...
        passFunctions, reasonLabels, landmarkPercentage,landmarkRows)
if nargin<12,landmarkPercentage=NaN;end
if nargin<13,landmarkRows=table();end
showAPDLandmarks=isfinite(landmarkPercentage);
n = size(cycles, 1);
columnCount = numel(definitions);
values = defaults(:)';
for index = 1:columnCount
    values(index) = min(max(values(index), definitions(index).min), definitions(index).max);
    defaults(index) = values(index);
    selectAllValues(index) = min(max(selectAllValues(index), definitions(index).min), ...
        definitions(index).max);
end
passes = evaluateFilters();
keep = all(passes,2);
manualOverrides = zeros(n, 1, 'int8');

screen = get(groot, 'ScreenSize');
theme = nd2_ui_theme();
figureWidth = min(1540, screen(3) - 60);
figureHeight = min(900, screen(4) - 100);
leftMargin = 0.035;
rightMargin = 0.035;
columnGap = 0.028;
columnWidth = (1 - leftMargin - rightMargin - (columnCount - 1) * columnGap) / columnCount;
columnX = leftMargin + (0:columnCount-1) * (columnWidth + columnGap);
spanWidth = columnX(end) + columnWidth - columnX(1);

yStatus = 0.015; hStatus = 0.030;
yButton = 0.058; hButton = 0.040;
yCount = 0.110; hCount = 0.024;
ySlider = 0.142; hSlider = 0.024;
yLabel = 0.178; hLabel = 0.028;
yHistogram = 0.242; hHistogram = 0.087;
yExplanation = 0.335; hExplanation = 0.039;
yHistogramTitle = 0.378; hHistogramTitle = 0.025;
yGroup = 0.411; hGroup = 0.028;
yAP = yGroup + hGroup + 0.060; hAP = 0.460;
background = theme.background;

fig = figure('Name', sprintf('Step %d/%d - %s (%s)', ...
    stepIndex, stepTotal, label, groupTitle), ...
    'Position', [(screen(3)-figureWidth)/2, (screen(4)-figureHeight)/2, ...
    figureWidth, figureHeight], 'NumberTitle', 'off', 'Color', background, ...
    'MenuBar', 'none', 'ToolBar', 'none', 'CloseRequestFcn', @onClose);
set(fig, 'DefaultUicontrolFontName', theme.font, 'DefaultAxesFontName', theme.font);

apAxes = axes('Parent', fig, 'Position', [columnX(1) yAP spanWidth hAP]);
hold(apAxes, 'on');
box(apAxes, 'on');
ylabel(apAxes, 'Normalized fluorescence', 'FontSize', 10);
xlabel(apAxes, 'Time (ms)', 'FontSize', 9);
xlim(apAxes, [min(timeMs) max(timeMs)]);
ylim(apAxes, [-0.25 1.35]);
set(apAxes, 'FontSize', 11.5, 'LineWidth', 1.0, ...
    'Color', theme.surface, 'Box', 'off');

pageSize = 150;
pageCount = ceil(n / pageSize);
pageIndex = 1;
pageStart = 1;
visibleIndices = 1:min(n, pageSize);
cycleLines = gobjects(numel(visibleIndices), 1);
cycleLineWidth = 1.2;
hoverLineWidth = 3.0;
hoveredCycle = 0;
for initialSlot = 1:numel(visibleIndices)
    cycleIndex = visibleIndices(initialSlot);
    cycleLines(initialSlot) = plot(apAxes, timeMs, cycles(cycleIndex,:), ...
        'LineWidth', cycleLineWidth, 'Color', cycleColor(keep(cycleIndex)), ...
        'ButtonDownFcn', {@toggleCycle, cycleIndex}, ...
        'HitTest', 'on', 'PickableParts', 'visible', ...
        'Tag', sprintf('selectableCycle%d', cycleIndex));
end
finiteRows = all(isfinite(cycles),2);
representativeIndex = [];
representativeLine = plot(apAxes, timeMs, nan(size(timeMs)), ...
    'Color', [0 0 0], 'LineWidth', 3.5, ...
    'HitTest', 'off', 'PickableParts', 'none', 'Tag', 'screeningRepresentativeTrace');

% A constant number of non-pickable artists: never one overlay per cycle.
apdArtists=gobjects(0);
if showAPDLandmarks
    metricLabel=sprintf('APD%d',landmarkPercentage);
    tagPrefix=sprintf('apd%d',landmarkPercentage);
    remainingPercentage=100-landmarkPercentage;
    accent=[0.66 0.36 0.04];neutral=[0.45 0.48 0.52];
    apdThreshold=line(apAxes,NaN,NaN,'Color',neutral,'LineStyle','--', ...
        'LineWidth',1,'Tag',[tagPrefix 'Threshold']);
    apdStartGuide=line(apAxes,NaN,NaN,'Color',neutral,'LineStyle',':', ...
        'Tag',[tagPrefix 'StartGuide']);
    apdEndGuide=line(apAxes,NaN,NaN,'Color',neutral,'LineStyle',':', ...
        'Tag',[tagPrefix 'EndGuide']);
    apdOnset=plot(apAxes,NaN,NaN,'s','Color',accent,'MarkerFaceColor',theme.surface, ...
        'MarkerSize',6,'LineWidth',1.4,'Tag',[tagPrefix 'OnsetMarker']);
    apdEnd=plot(apAxes,NaN,NaN,'o','Color',accent,'MarkerFaceColor',accent, ...
        'MarkerSize',7,'Tag',[tagPrefix 'RepolarizationMarker']);
    apdSpan=line(apAxes,NaN,NaN,'Color',accent,'LineWidth',1.4,'Tag',[tagPrefix 'DurationSpan']);
    apdLeft=plot(apAxes,NaN,NaN,'<','Color',accent,'MarkerFaceColor',accent,'MarkerSize',5);
    apdRight=plot(apAxes,NaN,NaN,'>','Color',accent,'MarkerFaceColor',accent,'MarkerSize',5);
    apdDuration=text(apAxes,NaN,NaN,'','FontSize',10,'Color',accent, ...
        'HorizontalAlignment','center','VerticalAlignment','top','Interpreter','none', ...
        'Tag',[tagPrefix 'DurationLabel']);
    apdLevelLabel=text(apAxes,NaN,NaN,sprintf('%d%% amplitude remaining',remainingPercentage), ...
        'FontSize',9,'Color',neutral,'HorizontalAlignment','right', ...
        'VerticalAlignment','bottom','Tag',[tagPrefix 'LevelLabel']);
    apdInfo=text(apAxes,0.015,0.97,'','Units','normalized','FontSize',10, ...
        'Color',theme.text,'VerticalAlignment','top','Interpreter','none', ...
        'Tag',[tagPrefix 'LandmarkInfo']);
    apdArtists=[apdThreshold apdStartGuide apdEndGuide apdOnset ...
        apdEnd apdSpan apdLeft apdRight apdDuration apdLevelLabel];
    set([apdArtists apdInfo],'HitTest','off','PickableParts','none','HandleVisibility','off');
end
titleHandle = title(apAxes, makeTitle(label, keep, n), 'FontSize', 12);
set(fig, 'WindowButtonMotionFcn', @hoverCycle);

uicontrol(fig, 'Style', 'text', 'String', sprintf('STEP %d OF %d  |  %s', stepIndex, stepTotal, groupTitle), ...
    'Units', 'normalized', 'Position', [columnX(1) yGroup spanWidth hGroup], ...
        'FontSize', 11.5, 'FontWeight', 'bold', ...
    'BackgroundColor', theme.tint, 'ForegroundColor', theme.primary);

thresholdLines = gobjects(columnCount, 1);
valueText = gobjects(columnCount, 1);
sliders = gobjects(columnCount, 1);
countText = gobjects(columnCount, 1);
for column = 1:columnCount
    titleControl = uicontrol(fig, 'Style', 'text', 'String', definitions(column).title, ...
        'Units', 'normalized', 'Position', [columnX(column) yHistogramTitle columnWidth hHistogramTitle], ...
        'FontSize', 10, 'FontWeight', 'bold', 'BackgroundColor', background, ...
        'HorizontalAlignment', 'center');
    if strlength(string(definitions(column).explanation)) > 0
        explanationControl = uicontrol(fig, 'Style', 'text', ...
            'String', definitions(column).explanation, 'Units', 'normalized', ...
            'Position', [columnX(column) yExplanation columnWidth hExplanation], ...
            'FontSize', 9.5, 'BackgroundColor', background, ...
            'ForegroundColor', theme.muted, 'HorizontalAlignment', 'center', ...
            'Tag', sprintf('filterExplanation%d', column));
        set([titleControl explanationControl], 'TooltipString', ...
            definitions(column).explanation);
    end
    histogramAxes = axes('Parent', fig, ...
        'Position', [columnX(column) yHistogram columnWidth hHistogram]);
    histogram(histogramAxes, definitions(column).data, 40, ...
        'FaceColor', definitions(column).color, 'EdgeColor', 'none');
    hold(histogramAxes, 'on');
    thresholdLines(column) = xline(histogramAxes, ...
        definitions(column).lineFunction(values(column)), 'r-', 'LineWidth', 1.5);
    ylabel(histogramAxes, 'Count', 'FontSize', 9);
    set(histogramAxes, 'FontSize', 10.5, 'LineWidth', 1.0, 'Box', 'off');

    uicontrol(fig, 'Style', 'text', 'String', [definitions(column).label ':'], ...
        'Units', 'normalized', 'Position', [columnX(column) yLabel columnWidth*0.60 hLabel], ...
        'FontSize', 10.5, 'BackgroundColor', background, 'HorizontalAlignment', 'left');
    valueText(column) = uicontrol(fig, 'Style', 'text', ...
        'String', sprintf(definitions(column).format, values(column)), ...
        'Units', 'normalized', ...
        'Position', [columnX(column)+columnWidth*0.62 yLabel columnWidth*0.36 hLabel], ...
        'FontSize', 10.5, 'BackgroundColor', background, 'HorizontalAlignment', 'left');
    sliders(column) = uicontrol(fig, 'Style', 'slider', ...
        'Min', definitions(column).min, 'Max', definitions(column).max, ...
        'Value', values(column), 'Units', 'normalized', ...
        'Position', [columnX(column) ySlider columnWidth hSlider], ...
        'Callback', {@sliderChanged, column});
    countText(column) = uicontrol(fig, 'Style', 'text', ...
        'String', countString(nnz(~passes(:,column))), ...
        'Units', 'normalized', ...
        'Position', [columnX(column) yCount columnWidth hCount], ...
        'FontSize', 10, 'ForegroundColor', theme.danger, ...
        'BackgroundColor', background, 'HorizontalAlignment', 'center');
end

buttonWidth = 0.105;
buttonGap = 0.010;
buttonX = columnX(1);
uicontrol(fig, 'Style', 'pushbutton', 'String', 'Select All', ...
    'Units', 'normalized', 'Position', [buttonX yButton buttonWidth hButton], ...
    'FontSize', 10.5, 'Callback', @selectAll);
buttonX = buttonX + buttonWidth + buttonGap;
uicontrol(fig, 'Style', 'pushbutton', 'String', 'Reset Sliders', ...
    'Units', 'normalized', 'Position', [buttonX yButton buttonWidth hButton], ...
    'FontSize', 10.5, 'Callback', @resetSliders);
buttonX = buttonX + buttonWidth + buttonGap;
uicontrol(fig, 'Style', 'pushbutton', 'String', 'Invert', ...
    'Units', 'normalized', 'Position', [buttonX yButton buttonWidth hButton], ...
    'FontSize', 10.5, 'Callback', @invertSelection);

previousPageButton = uicontrol(fig, 'Style', 'pushbutton', 'String', '<', ...
    'Units', 'normalized', 'Position', [0.405 yButton 0.045 hButton], ...
    'FontSize', 10.5, 'Callback', @(~,~) changePage(-1), ...
    'Tag', 'selectorPreviousPage');
pageText = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.455 yButton 0.19 hButton], 'FontSize', 9.5, ...
    'BackgroundColor', background, 'HorizontalAlignment', 'center', ...
    'Tag', 'selectorPage');
nextPageButton = uicontrol(fig, 'Style', 'pushbutton', 'String', '>', ...
    'Units', 'normalized', 'Position', [0.650 yButton 0.045 hButton], ...
    'FontSize', 10.5, 'Callback', @(~,~) changePage(1), ...
    'Tag', 'selectorNextPage');

doneWidth = 0.19;
if stepIndex < stepTotal
    doneLabel = sprintf('Continue to step %d', stepIndex + 1);
    doneColor = theme.primary;
else
    doneLabel = 'Finish cycle selection';
    doneColor = theme.primary;
end
uicontrol(fig, 'Style', 'pushbutton', 'String', doneLabel, ...
    'Units', 'normalized', ...
    'Position', [columnX(end)+columnWidth-doneWidth yButton doneWidth hButton], ...
    'FontSize', 11.5, 'FontWeight', 'bold', 'BackgroundColor', doneColor, ...
    'ForegroundColor', 'w', 'Callback', @finishStep);

statusWidth = columnX(end) + columnWidth - doneWidth - columnX(1) - 0.012;
statusText = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [columnX(1) yStatus statusWidth hStatus], 'FontSize', 10, ...
    'BackgroundColor', background, 'HorizontalAlignment', 'left', ...
    'String', sprintf(['Step %d: %s - filters apply to all curves; use pages to inspect and click individual curves. ' ...
    'Manual choices persist. Then %s.'], ...
    stepIndex, groupTitle, doneLabel));

nd2_style_window(fig);
updatePageControls();
refreshAll();
uiwait(fig);
finalKeep = keep;
review=struct('controls',{ {definitions.title} },'values',values, ...
    'thresholds',arrayfun(@(k)definitions(k).lineFunction(values(k)),1:columnCount), ...
    'manual',manualOverrides,'autoPass',all(passes,2),'kept',keep);
output = cycles(keep,:);
reasons = strings(n,1);
for rejectedIndex = find(~keep & manualOverrides == 0)'
    reasons(rejectedIndex) = join(reasonLabels(~passes(rejectedIndex,:)), ' + ');
end
reasons(~keep & manualOverrides < 0) = "Manually deselected (" + string(groupTitle) + ")";
if isgraphics(fig)
    delete(fig);
end

    function sliderChanged(source, ~, index)
        values(index) = get(source, 'Value');
        set(valueText(index), 'String', sprintf(definitions(index).format, values(index)));
        set(thresholdLines(index), 'Value', definitions(index).lineFunction(values(index)));
        reapplyFilters();
    end

    function toggleCycle(~, ~, cycleIndex)
        keep(cycleIndex) = ~keep(cycleIndex);
        manualOverrides(cycleIndex) = int8(2 * keep(cycleIndex) - 1);
        selectedSlot = cycleIndex - pageStart + 1;
        if selectedSlot >= 1 && selectedSlot <= numel(cycleLines)
            set(cycleLines(selectedSlot), 'Color', cycleColor(keep(cycleIndex)));
        end
        updateRepresentativeTrace();
        set(statusText, 'String', sprintf('Cycle %d -> %s | %d/%d kept', ...
            cycleIndex, chooseText(keep(cycleIndex), 'KEPT', 'REMOVED'), sum(keep), n));
    end

    function selectAll(~, ~)
        values = selectAllValues(:)';
        passes = evaluateFilters();
        applyValuesToControls();
        manualOverrides(:) = 0;
        keep(:) = true;
        refreshAll();
        set(statusText, 'String', 'All cycles selected.');
    end

    function resetSliders(~, ~)
        values = defaults(:)';
        applyValuesToControls();
        reapplyFilters();
        set(statusText, 'String', 'Sliders reset to defaults.');
    end

    function invertSelection(~, ~)
        keep = ~keep;
        manualOverrides(:) = int8(2 * keep - 1);
        refreshAll();
        set(statusText, 'String', sprintf('Inverted: %d/%d kept', sum(keep), n));
    end

    function finishStep(~, ~)
        uiresume(fig);
    end

    function onClose(~, ~)
        uiresume(fig);
        if isgraphics(fig)
            delete(fig);
        end
    end

    function reapplyFilters()
        passes = evaluateFilters();
        keep = all(passes,2);
        keep(manualOverrides > 0) = true;
        keep(manualOverrides < 0) = false;
        refreshAll();
    end

    function currentPasses = evaluateFilters()
        currentPasses = false(n,columnCount);
        for filterIndex = 1:columnCount
            currentPasses(:,filterIndex) = passFunctions{filterIndex}(values(filterIndex));
        end
    end

    function hoverCycle(~, ~)
        if ~isgraphics(fig)
            return
        end
        target = hittest(fig);
        newHoveredCycle = find(cycleLines == target, 1, 'first');
        if isempty(newHoveredCycle)
            newHoveredCycle = 0;
        end
        if newHoveredCycle == hoveredCycle
            return
        end
        if hoveredCycle > 0 && isgraphics(cycleLines(hoveredCycle))
            set(cycleLines(hoveredCycle), 'LineWidth', cycleLineWidth);
        end
        hoveredCycle = newHoveredCycle;
        if hoveredCycle > 0
            set(cycleLines(hoveredCycle), 'LineWidth', hoverLineWidth);
            set(fig, 'Pointer', 'hand');
        else
            set(fig, 'Pointer', 'arrow');
        end
        if showAPDLandmarks
            styleAPDHover();
            updateAPDLandmarks();
        end
    end

    function changePage(direction)
        newPage = min(pageCount, max(1, pageIndex + direction));
        if newPage == pageIndex
            return
        end
        pageIndex = newPage;
        pageStart = (pageIndex - 1) * pageSize + 1;
        visibleIndices = pageStart:min(n, pageStart + pageSize - 1);
        hoveredCycle = 0;
        set(fig, 'Pointer', 'arrow');
        for pageSlot = 1:numel(cycleLines)
            if pageSlot <= numel(visibleIndices)
                cycleIndex = visibleIndices(pageSlot);
                set(cycleLines(pageSlot), 'YData', cycles(cycleIndex,:), ...
                    'Color', cycleColor(keep(cycleIndex)), ...
                    'ButtonDownFcn', {@toggleCycle, cycleIndex}, ...
                    'Tag', sprintf('selectableCycle%d', cycleIndex), ...
                    'LineWidth', cycleLineWidth, 'Visible', 'on');
            else
                set(cycleLines(pageSlot), 'Visible', 'off');
            end
        end
        updatePageControls();
        if showAPDLandmarks
            styleAPDHover();
            updateAPDLandmarks();
        end
    end

    function updatePageControls()
        set(pageText, 'String', sprintf('Page %d/%d  |  %d-%d of %d', ...
            pageIndex, pageCount, visibleIndices(1), visibleIndices(end), n));
        if pageIndex > 1
            set(previousPageButton, 'Enable', 'on');
        else
            set(previousPageButton, 'Enable', 'off');
        end
        if pageIndex < pageCount
            set(nextPageButton, 'Enable', 'on');
        else
            set(nextPageButton, 'Enable', 'off');
        end
    end

    function refreshAll()
        for visibleSlot = 1:numel(visibleIndices)
            set(cycleLines(visibleSlot), 'Color', ...
                cycleColor(keep(visibleIndices(visibleSlot))));
        end
        updateRepresentativeTrace();
        for countIndex = 1:columnCount
            set(countText(countIndex), 'String', countString(nnz(~passes(:,countIndex))));
        end
    end

    function updateRepresentativeTrace()
        retainedRows = find(keep & finiteRows);
        representativeIndex = [];
        waveform = nan(size(timeMs));
        if ~isempty(retainedRows)
            representativeIndex = retainedRows(nd2_closest_to_median(cycles(retainedRows,:)));
            waveform = cycles(representativeIndex,:);
        end
        set(representativeLine,'YData',waveform);
        if showAPDLandmarks
            styleAPDHover();
            updateAPDLandmarks();
        else
            set(titleHandle,'String',makeTitle(label,keep,n,representativeIndex));
        end
    end

    function styleAPDHover()
        for slot=1:numel(visibleIndices)
            color=cycleColor(keep(visibleIndices(slot)));
            width=cycleLineWidth;
            if hoveredCycle>0
                color(4)=0.09;
                if slot==hoveredCycle,color=color(1:3);width=hoverLineWidth;end
            end
            set(cycleLines(slot),'Color',color,'LineWidth',width);
        end
        if hoveredCycle>0
            set(representativeLine,'Color',[0.3 0.3 0.3 0.25],'LineWidth',1.5);
            uistack(cycleLines(hoveredCycle),'top');
            hoverTitle = sprintf('%s | highlighted = cycle %d', ...
                makeTitle(label,keep,n),visibleIndices(hoveredCycle));
            if ~isempty(representativeIndex)
                hoverTitle = [hoverTitle '; gray = closest to median'];
            end
            set(titleHandle,'String',hoverTitle);
        else
            set(representativeLine,'Color',[0 0 0],'LineWidth',3.5);
            uistack(representativeLine,'top');
            set(titleHandle,'String',makeTitle(label,keep,n,representativeIndex));
        end
    end

    function updateAPDLandmarks()
        if hoveredCycle>0
            cycleIndex=visibleIndices(hoveredCycle);
            subject=sprintf('Cycle %d (%s)',cycleIndex,chooseText(keep(cycleIndex),'KEPT','REMOVED'));
        elseif ~isempty(representativeIndex)
            cycleIndex=representativeIndex;
            subject=sprintf('Cycle %d (closest to median)',cycleIndex);
        else
            set(apdArtists,'Visible','off');
            set(apdInfo,'String',[metricLabel ' unavailable: no finite retained trace. Hover a cycle to inspect it.']);
            return
        end
        if ismember([metricLabel '_FinishTime_ms'],landmarkRows.Properties.VariableNames)
            row=landmarkRows(cycleIndex,:);
            duration=row.([metricLabel '_ms']);
            points=struct('onsetTime_ms',row.([metricLabel '_OnsetTime_ms']), ...
                'finishTime_ms',row.([metricLabel '_FinishTime_ms']), ...
                'onsetValue',row.([metricLabel '_OnsetValue']), ...
                'finishValue',row.([metricLabel '_Threshold']), ...
                'threshold',row.([metricLabel '_Threshold']));
        else
            [duration,points]=apnd2_duration_landmarks(cycles(cycleIndex,:),timeMs,landmarkPercentage);
        end
        if ~isfinite(duration)
            set(apdArtists,'Visible','off');
            set(apdInfo,'String',[subject ' | ' metricLabel ' unavailable: no valid threshold crossing.']);
            return
        end
        set(apdArtists,'Visible','on');
        arrowY=-0.10;
        set(apdThreshold,'XData',[timeMs(1) timeMs(end)],'YData',[points.threshold points.threshold]);
        set(apdStartGuide,'XData',[points.onsetTime_ms points.onsetTime_ms], ...
            'YData',[arrowY points.onsetValue]);
        set(apdEndGuide,'XData',[points.finishTime_ms points.finishTime_ms], ...
            'YData',[arrowY points.finishValue]);
        set(apdOnset,'XData',points.onsetTime_ms,'YData',points.onsetValue);
        set(apdEnd,'XData',points.finishTime_ms,'YData',points.finishValue);
        set(apdSpan,'XData',[points.onsetTime_ms points.finishTime_ms],'YData',[arrowY arrowY]);
        set(apdLeft,'XData',points.onsetTime_ms,'YData',arrowY);
        set(apdRight,'XData',points.finishTime_ms,'YData',arrowY);
        set(apdDuration,'Position',[(points.onsetTime_ms+points.finishTime_ms)/2 -0.14 0], ...
            'String',sprintf('%s = %.1f ms',metricLabel,duration));
        set(apdLevelLabel,'Position',[timeMs(end)-0.01*(timeMs(end)-timeMs(1)) points.threshold 0]);
        set(apdInfo,'String',{sprintf('%s | %s = %.1f ms',subject,metricLabel,duration), ...
            sprintf(['max dV/dt start -> linear crossing at %d%% amplitude. ' ...
            'Hover a cycle for its screening value.'],remainingPercentage)});
        uistack([apdArtists apdInfo],'top');
    end

    function applyValuesToControls()
        for controlIndex = 1:columnCount
            values(controlIndex) = min(max(values(controlIndex), definitions(controlIndex).min), ...
                definitions(controlIndex).max);
            set(sliders(controlIndex), 'Value', values(controlIndex));
            set(valueText(controlIndex), 'String', ...
                sprintf(definitions(controlIndex).format, values(controlIndex)));
            set(thresholdLines(controlIndex), 'Value', ...
                definitions(controlIndex).lineFunction(values(controlIndex)));
        end
    end
end

function audit=recordReview(audit,indices,review,step)
% Store numeric cutoffs with full precision, including the derived MSE limit.
prefix=sprintf('Step%d_',step);
settings=rmfield(review,{'manual','autoPass','kept'});
column=strings(height(audit),1);
column(indices)=string(jsonencode(settings));
audit.([prefix 'Settings'])=column;
for key={'manual','autoPass','kept'}
    values=nan(height(audit),1);
    values(indices)=double(review.(key{1}));
    audit.([prefix key{1}])=values;
end
end

function audit = finalizeAudit(audit, keepMask)
audit.Status(:) = "REMOVED";
audit.Status(keepMask) = "KEPT";
audit.RemovalStage(keepMask) = "";
unlabelled = ~keepMask & strlength(audit.RemovalStage) == 0;
audit.RemovalStage(unlabelled) = "Cycle screening";
end

function profile = defaultProfile()
profile = struct( ...
    'MetricsFunction', @apnd2_cycle_metrics, ...
    'DurationPrefix', 'APD', ...
    'DurationPercentages', [30 50 80]);
profile = completeProfile(profile);
end

function profile = completeProfile(profile)
if ~isfield(profile, 'MetricsFunction') || isempty(profile.MetricsFunction)
    profile.MetricsFunction = @apnd2_cycle_metrics;
end
if ~isfield(profile, 'DurationPrefix') || isempty(profile.DurationPrefix)
    profile.DurationPrefix = 'APD';
end
if ~isfield(profile, 'DurationPercentages') || ...
        isempty(profile.DurationPercentages)
    profile.DurationPercentages = [30 50 80];
end
profile.DurationPrefix = char(string(profile.DurationPrefix));
profile.DurationPercentages = double(profile.DurationPercentages(:)');
if strcmpi(profile.DurationPrefix, 'APD') && ...
        isequal(profile.DurationPercentages, [30 50 70 90])
    % Recognize the former built-in AP profile even for direct callers.
    profile.DurationPercentages = [30 50 80];
end
requiredCount = 5 + numel(profile.DurationPercentages);
methods = [];
if isfield(profile, 'EnabledMethods'), methods = profile.EnabledMethods; end
if strcmpi(profile.DurationPrefix, 'APD') && ...
        isequal(profile.DurationPercentages, [30 50 80])
    profile.EnabledMethods = nd2_cycle_selection_flags(methods, "ap");
elseif strcmpi(profile.DurationPrefix, 'Decay') && ...
        isequal(profile.DurationPercentages, [30 50 75])
    profile.EnabledMethods = nd2_cycle_selection_flags(methods, "calcium");
else
    % Custom metric profiles can still supply their own duration fields.
    % Require an explicit valid flag per method; absent/invalid choices
    % must never enable a screening window accidentally.
    profile.EnabledMethods = false(1, requiredCount);
    if (isnumeric(methods) || islogical(methods)) && isvector(methods) && ...
            isreal(methods) && numel(methods) == requiredCount && ...
            all(isfinite(methods(:))) && all(methods(:) == 0 | methods(:) == 1)
        profile.EnabledMethods = logical(methods(:)');
    end
end
profile.StepTotal = double(any(profile.EnabledMethods(1:4))) + ...
    double(profile.EnabledMethods(5)) + ...
    sum(profile.EnabledMethods(6:requiredCount));
end

function color = durationColor(index)
colors = [0.92 0.70 0.12; 0.85 0.50 0.10; ...
    0.75 0.20 0.15; 0.55 0.25 0.20];
index = min(size(colors, 1), max(1, index));
color = colors(index, :);
end

function definitions = makeDefinitions(n)
emptyDefinition = makeDefinition('', '', [], [0 0 0], '%.3f', 0, 1, @(v) v);
definitions = repmat(emptyDefinition, 1, n);
end

function definition = makeDefinition(titleText, labelText, data, color, ...
        formatText, minimum, maximum, lineFunction, explanation)
if nargin < 9
    explanation = '';
end
definition = struct('title', titleText, 'label', labelText, 'data', data(:), ...
    'color', color, 'format', formatText, 'min', minimum, 'max', maximum, ...
    'lineFunction', lineFunction, 'explanation', explanation);
end

function color = cycleColor(keep)
if keep
    color = [0.05 0.38 0.78 0.30];
else
    color = [0.88 0.12 0.08 0.38];
end
end

function text = makeTitle(label, keep, total, representativeIndex)
text = sprintf('%s - %d / %d cycles kept (%.0f%% removed)', ...
    label, sum(keep), total, 100 * (1 - sum(keep) / total));
if nargin>=4 && ~isempty(representativeIndex)
    text = [text ' | bold = closest to median'];
end
end

function text = countString(removed)
if removed == 0
    text = '-- none removed';
else
    text = sprintf('%d removed', removed);
end
end

function text = chooseText(condition, trueText, falseText)
if condition
    text = trueText;
else
    text = falseText;
end
end

function [q1, q3] = iqrBounds(values)
values = values(isfinite(values));
if isempty(values)
    q1 = 0;
    q3 = 0;
else
    q1 = percentile(values, 25);
    q3 = percentile(values, 75);
end
end

function values = fillNaN(values)
finiteValues = values(isfinite(values));
if isempty(finiteValues)
    values(~isfinite(values)) = 0;
else
    values(~isfinite(values)) = median(finiteValues);
end
end

function values = fillNonfinite(values, replacement)
if ~isfinite(replacement)
    replacement = 0;
end
values(~isfinite(values)) = replacement;
end

function maximum = safeMax(values)
values = values(isfinite(values));
if isempty(values)
    maximum = 0;
else
    maximum = max(values);
end
end

function value = percentile(values, percentage)
values = sort(double(values(isfinite(values))));
if isempty(values)
    value = NaN;
    return
end
position = 1 + (numel(values) - 1) * percentage / 100;
low = floor(position);
high = ceil(position);
if low == high
    value = values(low);
else
    value = values(low) + (position-low) * (values(high)-values(low));
end
end
