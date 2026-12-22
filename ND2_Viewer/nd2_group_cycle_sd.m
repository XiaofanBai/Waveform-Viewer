function [valuePercent, valueRFU, referenceAmplitudeRFU] = ...
        nd2_group_cycle_sd(beatMatrix)
%ND2_GROUP_CYCLE_SD Relative mean pointwise SD across fluorescence cycles.
%
% beatMatrix is N-time-points-by-N-cycles. The application passes
% baseline-subtracted, legacy minimum-to-minimum, non-amplitude-normalized RFU cycles.
% valueRFU is the mean pointwise sample SD. referenceAmplitudeRFU is the
% median peak-to-baseline amplitude across those original RFU cycles.
% valuePercent = 100 * valueRFU / referenceAmplitudeRFU. This converts the
% screening metric to percent without normalizing each AP cycle to 0-1.

beatMatrix = double(beatMatrix);
valueRFU = Inf;
referenceAmplitudeRFU = NaN;
valuePercent = Inf;
if isempty(beatMatrix)
    return
end
finiteCycles = all(isfinite(beatMatrix), 1);
beatMatrix = beatMatrix(:, finiteCycles);
if isempty(beatMatrix)
    return
end

cycleAmplitudes = max(beatMatrix, [], 1) - min(beatMatrix, [], 1);
cycleAmplitudes = cycleAmplitudes(isfinite(cycleAmplitudes) & cycleAmplitudes > eps);
if isempty(cycleAmplitudes)
    return
end
referenceAmplitudeRFU = median(cycleAmplitudes);

if size(beatMatrix, 2) == 1
    valueRFU = 0;
else
    pointwiseSD = std(beatMatrix, 0, 2);
    validPointwiseSD = pointwiseSD(isfinite(pointwiseSD));
    if isempty(validPointwiseSD)
        return
    end
    valueRFU = mean(validPointwiseSD);
end
valuePercent = 100 * valueRFU / referenceAmplitudeRFU;
if ~isfinite(valuePercent)
    valuePercent = Inf;
end
end
