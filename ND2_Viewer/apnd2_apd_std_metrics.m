function [values, meanValues, relativeValues] = ...
        apnd2_apd_std_metrics(result, selectedOnly)
%APND2_APD_STD_METRICS APD mean, sample SD and SD/mean within one ND2.
%
% values is [APD30_SD_ms APD50_SD_ms APD80_SD_ms APD90_SD_ms].
% meanValues contains the matching mean APDs in milliseconds.
% relativeValues contains SD/mean APD as dimensionless ratios.
% By default every finite detected/aligned AP cycle is used. When
% selectedOnly is true, selectedBeatMask is applied before the per-beat APD
% values are collected.

arguments
    result struct
    selectedOnly (1, 1) logical = false
end

values = nan(1, 4);
meanValues = nan(1, 4);
relativeValues = nan(1, 4);
requiredVariables = {'APD30_ms', 'APD50_ms', 'APD80_ms', 'APD90_ms'};
if ~isfield(result, 'perBeat') || ~istable(result.perBeat) || ...
        ~all(ismember(requiredVariables, result.perBeat.Properties.VariableNames))
    return
end

nCycles = size(result.beatMatrix, 2);
cycleMask = false(1, nCycles);
if nCycles > 0
    cycleMask = all(isfinite(result.beatMatrix), 1);
end
if selectedOnly && isfield(result, 'selectedBeatMask') && ...
        numel(result.selectedBeatMask) == nCycles
    cycleMask = cycleMask & logical(result.selectedBeatMask(:)');
end

sourceBeatIndices = (1:nCycles)';
if isfield(result, 'alignmentBeatIndices') && ...
        numel(result.alignmentBeatIndices) == nCycles
    sourceBeatIndices = round(result.alignmentBeatIndices(:));
end
sourceBeatIndices = sourceBeatIndices(cycleMask);
sourceBeatIndices = sourceBeatIndices(isfinite(sourceBeatIndices) & ...
    sourceBeatIndices >= 1 & sourceBeatIndices <= height(result.perBeat));
sourceBeatIndices = unique(sourceBeatIndices, 'stable');

for metricIndex = 1:numel(requiredVariables)
    metricValues = result.perBeat.(requiredVariables{metricIndex})(sourceBeatIndices);
    metricValues = double(metricValues(isfinite(metricValues)));
    if ~isempty(metricValues)
        meanValues(metricIndex) = mean(metricValues);
        values(metricIndex) = std(metricValues, 0);
        if isfinite(meanValues(metricIndex)) && meanValues(metricIndex) > 0
            relativeValues(metricIndex) = ...
                values(metricIndex) / meanValues(metricIndex);
        end
    end
end
end
