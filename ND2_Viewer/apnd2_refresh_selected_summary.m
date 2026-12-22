function result = apnd2_refresh_selected_summary(result)
%APND2_REFRESH_SELECTED_SUMMARY Rebuild final metrics from selected cycles.
%
% Recording-level beat count and BPM continue to describe the complete ND2
% trace. Amplitude, APD, upstroke, dF/dt, TotalWidth, and PeakTime are
% recalculated from the aligned cycles selected for final analysis. This
% keeps the viewer, batch CSV, per-recording export, and compiled workbook
% on the same population of AP cycles.

if ~isfield(result, 'allDetectedSummary') || isempty(result.allDetectedSummary)
    result.allDetectedSummary = result.summary;
end
summary = result.allDetectedSummary;
isV1=apnd2_measurement_recipe(result)=="lab_v1_1_0";

nCycles = size(result.beatMatrix, 2);
validCycles = false(1, nCycles);
if nCycles > 0
    validCycles = all(isfinite(result.beatMatrix), 1);
end
selectedCycles = validCycles;
if isfield(result, 'selectedBeatMask') && numel(result.selectedBeatMask) == nCycles
    selectedCycles = validCycles & logical(result.selectedBeatMask(:)');
end

sourceBeatIndices = (1:nCycles)';
if isfield(result, 'alignmentBeatIndices') && ...
        numel(result.alignmentBeatIndices) == nCycles
    sourceBeatIndices = round(result.alignmentBeatIndices(:));
end
sourceBeatIndices = sourceBeatIndices(selectedCycles);
sourceBeatIndices = sourceBeatIndices(isfinite(sourceBeatIndices) & ...
    sourceBeatIndices >= 1 & sourceBeatIndices <= height(result.perBeat));
sourceBeatIndices = unique(sourceBeatIndices, 'stable');

summary.cyclesAvailable = sum(validCycles);
summary.cyclesSelected = numel(sourceBeatIndices);
summary.summaryPopulation = 'selected aligned AP cycles';
summary.summaryStatistic = 'mean';

summary.amplitude_RFU = selectedMean(result.perBeat, 'Amplitude_RFU', sourceBeatIndices);
summary.f0_RFU = fieldOrDefault(result, 'f0_RFU', ...
    fieldOrDefault(summary, 'f0_RFU', NaN));
if isfinite(summary.amplitude_RFU) && isfinite(summary.f0_RFU) && ...
        summary.f0_RFU ~= 0
    if isV1 || (isfield(result,'traceNormalizationEnabled') && ...
            result.traceNormalizationEnabled)
        % Do not round a sub-unit normalized amplitude to zero.
        summary.deltaF_F0 = summary.amplitude_RFU / summary.f0_RFU;
    else
        % Preserve the legacy integer-RFU convention when normalization is off.
        summary.deltaF_F0 = round(summary.amplitude_RFU) / summary.f0_RFU;
    end
    summary.amplitude_dFF_percent = 100 * summary.deltaF_F0;
else
    summary.deltaF_F0 = NaN;
    summary.amplitude_dFF_percent = NaN;
end
summary.APD30_ms = selectedMean(result.perBeat, 'APD30_ms', sourceBeatIndices);
summary.APD50_ms = selectedMean(result.perBeat, 'APD50_ms', sourceBeatIndices);
summary.APD80_ms = selectedMean(result.perBeat, 'APD80_ms', sourceBeatIndices);
summary.APD90_ms = selectedMean(result.perBeat, 'APD90_ms', sourceBeatIndices);
summary.upstroke10_90_ms = selectedMean(result.perBeat, ...
    'Upstroke10_90_ms', sourceBeatIndices);
summary.max_dFFdt_per_s = selectedMean(result.perBeat, ...
    'Max_dFFdt_per_s', sourceBeatIndices);
summary.max_dFdt_RFU_per_s = selectedMean(result.perBeat, ...
    'Max_dFdt_RFU_per_s', sourceBeatIndices);
summary.totalWidth_frames = selectedMean(result.perBeat, ...
    'TotalWidth_frames', sourceBeatIndices);
summary.totalWidth_ms = selectedMean(result.perBeat, ...
    'TotalWidth_ms', sourceBeatIndices);
summary.peakTime_ms = selectedMean(result.perBeat, ...
    'PeakTime_ms', sourceBeatIndices);

result.summary = summary;
end

function value = fieldOrDefault(input, fieldName, defaultValue)
value = defaultValue;
if isstruct(input) && isfield(input, fieldName) && ~isempty(input.(fieldName))
    value = input.(fieldName);
end
end

function value = selectedMean(perBeat, variableName, rowIndices)
value = NaN;
if isempty(rowIndices) || ~istable(perBeat) || ...
        ~ismember(variableName, perBeat.Properties.VariableNames)
    return
end
values = perBeat.(variableName)(rowIndices);
values = values(isfinite(values));
if ~isempty(values)
    value = mean(values);
end
end
