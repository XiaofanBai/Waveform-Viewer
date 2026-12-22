function index = apnd2_alignment_onset(normalizedCycle, peakIndex, fraction)
%APND2_ALIGNMENT_ONSET Locate the final upward ampXX crossing before a peak.
%
% Unlike the legacy APD onset rule (global nearest value before the peak),
% this alignment-only rule cannot lock onto an earlier noise excursion that
% happens to be closer to the target amplitude.

arguments
    normalizedCycle (:, 1) double
    peakIndex (1, 1) double {mustBeInteger, mustBePositive}
    fraction (1, 1) double = 0.20
end

peakIndex = min(peakIndex, numel(normalizedCycle));
upstroke = normalizedCycle(1:peakIndex);
crossing = find(upstroke(1:end-1) <= fraction & ...
    upstroke(2:end) > fraction, 1, 'last');
if isempty(crossing)
    [~, index] = min(abs(upstroke - fraction));
    return
end
candidates = [crossing crossing + 1];
[~, nearest] = min(abs(upstroke(candidates) - fraction));
index = candidates(nearest);
end
