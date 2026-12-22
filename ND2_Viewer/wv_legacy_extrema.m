function [peaks, minima] = wv_legacy_extrema(trace)
% Shared legacy extrema selection for calcium and historical AP comparisons.
% Method credit: Daniel Simmons and David Schuftan.
trace = trace(:)';
peaks = zeros(0, 1);
minima = zeros(0, 1);
traceMaximum = max(trace);
if isempty(trace) || ~isfinite(traceMaximum) || traceMaximum <= 0
    return
end
inverted = abs((trace / traceMaximum) - 1) * traceMaximum;
if exist('findpeaks', 'file') ~= 2
    error('CAND2:MissingSignalToolbox', ...
        'Legacy Ca peak detection requires MATLAB findpeaks.');
end
peakThreshold = 0.6 * traceMaximum;
minimumThreshold = 0.6 * max(inverted);
if hasLocalMaximumAbove(trace, peakThreshold)
    [~, candidatePeaks] = findpeaks(trace, ...
        'MinPeakHeight', peakThreshold);
else
    candidatePeaks = zeros(0, 1);
end
if minimumThreshold > 0 && ...
        hasLocalMaximumAbove(inverted, minimumThreshold)
    [~, candidateMinima] = findpeaks(inverted, ...
        'MinPeakHeight', minimumThreshold);
else
    candidateMinima = zeros(0, 1);
end
locations = [candidatePeaks(:); candidateMinima(:)];
types = [ones(numel(candidatePeaks), 1); -ones(numel(candidateMinima), 1)];
if isempty(locations)
    return
end
[locations, order] = sort(locations);
types = types(order);
keptLocations = zeros(0, 1);
keptTypes = zeros(0, 1);
runStart = 1;
while runStart <= numel(locations)
    runEnd = runStart;
    while runEnd < numel(locations) && types(runEnd + 1) == types(runStart)
        runEnd = runEnd + 1;
    end
    run = locations(runStart:runEnd);
    if types(runStart) > 0
        [~, selected] = max(trace(run));
    else
        [~, selected] = min(trace(run));
    end
    keptLocations(end + 1, 1) = run(selected); %#ok<AGROW>
    keptTypes(end + 1, 1) = types(runStart); %#ok<AGROW>
    runStart = runEnd + 1;
end
if ~isempty(keptTypes) && keptTypes(1) > 0
    keptTypes(1) = [];
    keptLocations(1) = [];
end
if ~isempty(keptTypes) && keptTypes(end) > 0
    keptTypes(end) = [];
    keptLocations(end) = [];
end
peaks = keptLocations(keptTypes > 0);
minima = keptLocations(keptTypes < 0);
if isempty(peaks) || numel(minima) < 2
    peaks = zeros(0, 1);
    minima = zeros(0, 1);
    return
end
completeCount = min(numel(peaks), max(0, numel(minima) - 1));
peaks = peaks(1:completeCount);
minima = minima(1:completeCount + 1);
end

function tf = hasLocalMaximumAbove(values, threshold)
values = values(:)';
tf = numel(values) >= 3 && any(values(2:end-1) >= values(1:end-2) & ...
    values(2:end-1) >= values(3:end) & values(2:end-1) > threshold);
end

