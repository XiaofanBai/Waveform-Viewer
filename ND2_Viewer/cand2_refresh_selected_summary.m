function result = cand2_refresh_selected_summary(result)
%CAND2_REFRESH_SELECTED_SUMMARY Rebuild Ca metrics from retained cycles.

if ~isfield(result, 'allDetectedSummary') || isempty(result.allDetectedSummary)
    result.allDetectedSummary = result.summary;
end
summary = result.allDetectedSummary;
nCycles = size(result.beatMatrix, 2);
validCycles = false(1, nCycles);
if nCycles > 0
    validCycles = all(isfinite(result.beatMatrix), 1);
end
selectedCycles = validCycles;
if isfield(result, 'selectedBeatMask') && ...
        numel(result.selectedBeatMask) == nCycles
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
summary.summaryPopulation = 'selected aligned Ca-transient cycles';
summary.summaryStatistic = 'mean';
normalizeFullTrace = isfield(result,'traceNormalizationEnabled') && ...
    logical(result.traceNormalizationEnabled);
summary.caAmplitude_RFU = selectedMean( ...
    result.perBeat, 'CaAmplitude_RFU', sourceBeatIndices);
if ~normalizeFullTrace
    summary.caAmplitude_RFU = round(summary.caAmplitude_RFU);
end
summary.amplitude_RFU = summary.caAmplitude_RFU;
summary.f0_RFU = fieldOrDefault(result, 'f0_RFU', ...
    fieldOrDefault(summary, 'f0_RFU', NaN));
if isfinite(summary.caAmplitude_RFU) && isfinite(summary.f0_RFU) && ...
        summary.f0_RFU ~= 0
    summary.deltaF_F0 = summary.caAmplitude_RFU / summary.f0_RFU;
    summary.amplitude_dFF_percent = 100 * summary.deltaF_F0;
else
    summary.deltaF_F0 = NaN;
    summary.amplitude_dFF_percent = NaN;
end
summary.decay30_ms = round(selectedMean(result.perBeat, ...
    'Decay30_ms', sourceBeatIndices));
summary.decay50_ms = round(selectedMean(result.perBeat, ...
    'Decay50_ms', sourceBeatIndices));
summary.decay75_ms = round(selectedMean(result.perBeat, ...
    'Decay75_ms', sourceBeatIndices));
summary.upstroke_ms = round(selectedMean(result.perBeat, ...
    'Upstroke_ms', sourceBeatIndices));
summary.auc_RFU_s = selectedMean(result.perBeat, ...
    'AUC_RFU_s', sourceBeatIndices);
if ~normalizeFullTrace
    summary.auc_RFU_s = round(summary.auc_RFU_s);
end
summary.max_dCadt_RFU_per_s = selectedMean(result.perBeat, ...
    'Max_dCadt_RFU_per_s', sourceBeatIndices);
summary.max_dFFdt_per_s = selectedMean(result.perBeat, ...
    'Max_dFFdt_per_s', sourceBeatIndices);
summary.totalWidth_frames = round(selectedMean(result.perBeat, ...
    'TotalWidth_frames', sourceBeatIndices));
summary.totalWidth_ms = selectedMean(result.perBeat, ...
    'TotalWidth_ms', sourceBeatIndices);
summary.peakTime_ms = round(selectedMean(result.perBeat, ...
    'PeakTime_ms', sourceBeatIndices));
result.summary = wv_ca_means(summary,result.perBeat,sourceBeatIndices);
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
