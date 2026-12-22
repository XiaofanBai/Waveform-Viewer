function [outputTimeMs, outputCurves, details] = ...
        nd2_densify_upstroke(timeMs, meanCurves, densityFactor)
%ND2_DENSIFY_UPSTROKE Add CSV points around a transient rising phase.
%
% Original mean-curve samples and their values are preserved exactly. Extra
% samples use linear interpolation, matching the interpolation already used
% to place recordings on the common batch time axis. This increases plotting
% resolution without implying that the camera acquired additional frames.

arguments
    timeMs double
    meanCurves double
    densityFactor (1, 1) double {mustBeInteger, mustBeGreaterThanOrEqual(densityFactor, 1)} = 10
end

timeMs = double(timeMs(:));
if size(meanCurves, 1) ~= numel(timeMs) && ...
        size(meanCurves, 2) == numel(timeMs)
    meanCurves = meanCurves';
end
if size(meanCurves, 1) ~= numel(timeMs)
    error('APND2:MeanCurveSizeMismatch', ...
        'Every mean curve must contain one value for every time point.');
end
if any(~isfinite(timeMs)) || any(diff(timeMs) <= 0)
    error('APND2:BadMeanCurveTime', ...
        'Mean-curve time values must be finite and strictly increasing.');
end

outputTimeMs = timeMs;
outputCurves = meanCurves;
details = struct('wasDensified', false, 'densityFactor', densityFactor, ...
    'depolarizationStart_ms', NaN, 'depolarizationEnd_ms', NaN, ...
    'originalPointCount', numel(timeMs), 'outputPointCount', numel(timeMs));
if densityFactor == 1 || numel(timeMs) < 3 || isempty(meanCurves)
    return
end

typicalStepMs = median(diff(timeMs));
if ~isfinite(typicalStepMs) || typicalStepMs <= 0
    return
end

windowStartMs = Inf;
windowEndMs = -Inf;
baselinePointCount = max(3, min(numel(timeMs), round(0.10 * numel(timeMs))));
for curveNumber = 1:size(meanCurves, 2)
    curve = meanCurves(:, curveNumber);
    finiteValues = curve(isfinite(curve));
    if isempty(finiteValues)
        continue
    end
    baseline = median(curve(1:baselinePointCount), 'omitnan');
    [peak, peakIndex] = max(curve, [], 'omitnan');
    amplitude = peak - baseline;
    if ~isfinite(amplitude) || amplitude <= max(eps(abs(peak)), 1e-12)
        continue
    end

    fivePercentLevel = baseline + 0.05 * amplitude;
    lastBelow = find(curve(1:peakIndex) <= fivePercentLevel, 1, 'last');
    if isempty(lastBelow)
        startIndex = 1;
    else
        startIndex = max(1, lastBelow - 1);
    end
    endIndex = min(numel(timeMs), peakIndex + 2);
    windowStartMs = min(windowStartMs, timeMs(startIndex));
    windowEndMs = max(windowEndMs, timeMs(endIndex));
end

if ~isfinite(windowStartMs) || ~isfinite(windowEndMs) || ...
        windowEndMs <= windowStartMs
    return
end

windowStartMs = max(timeMs(1), windowStartMs - 2 * typicalStepMs);
windowEndMs = min(timeMs(end), windowEndMs + 2 * typicalStepMs);
denseStepMs = typicalStepMs / densityFactor;
denseTimeMs = (windowStartMs:denseStepMs:windowEndMs)';
if isempty(denseTimeMs) || denseTimeMs(end) < windowEndMs
    denseTimeMs(end+1, 1) = windowEndMs;
end
outputTimeMs = unique([timeMs; denseTimeMs; windowStartMs; windowEndMs], ...
    'sorted');

outputCurves = nan(numel(outputTimeMs), size(meanCurves, 2));
for curveNumber = 1:size(meanCurves, 2)
    outputCurves(:, curveNumber) = interp1(timeMs, ...
        meanCurves(:, curveNumber), outputTimeMs, 'linear');
end

% Assign original values after interpolation so original samples remain exact.
[originalSamplesFound, originalLocations] = ismember(timeMs, outputTimeMs);
if ~all(originalSamplesFound)
    error('APND2:MeanCurveDensificationFailed', ...
        'Densification did not preserve every original time point.');
end
outputCurves(originalLocations, :) = meanCurves;

details.wasDensified = numel(outputTimeMs) > numel(timeMs);
details.depolarizationStart_ms = windowStartMs;
details.depolarizationEnd_ms = windowEndMs;
details.outputPointCount = numel(outputTimeMs);
end
