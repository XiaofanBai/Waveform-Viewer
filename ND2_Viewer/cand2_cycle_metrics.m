function metrics = cand2_cycle_metrics(cycles, timeMs)
%CAND2_CYCLE_METRICS Calculate values used by Ca-transient screening.

arguments
    cycles (:, :) double
    timeMs (:, 1) double
end

timeMs = timeMs(:)';
n = size(cycles, 1);
if size(cycles, 2) ~= numel(timeMs)
    error('CAND2:CycleMetricSizeMismatch', ...
        'Each Ca cycle must contain one value for every time point.');
end

correlation = zeros(n, 1);
MSE = zeros(n, 1);
preUpstrokeLevel = nan(n, 1);
tailLevel = nan(n, 1);
roughness = nan(n, 1);
decay30 = nan(n, 1);
decay50 = nan(n, 1);
decay75 = nan(n, 1);

if n > 0
    reference = median(cycles, 1, 'omitnan');
    boundaryPoints = max(1, round(0.08 * size(cycles, 2)));
    for cycleIndex = 1:n
        cycle = cycles(cycleIndex, :);
        coefficients = corrcoef(cycle, reference, 'Rows', 'complete');
        if isequal(size(coefficients), [2 2]) && ...
                isfinite(coefficients(1, 2))
            correlation(cycleIndex) = coefficients(1, 2);
        end
        difference = cycle - reference;
        MSE(cycleIndex) = mean(difference(isfinite(difference)).^2, ...
            'omitnan');
        preUpstrokeLevel(cycleIndex) = mean(cycle(1:boundaryPoints), ...
            'omitnan');
        tailLevel(cycleIndex) = mean( ...
            cycle(end-boundaryPoints+1:end), 'omitnan');
        amplitude = max(cycle, [], 'omitnan') - min(cycle, [], 'omitnan');
        if isfinite(amplitude) && amplitude > 1e-9
            roughness(cycleIndex) = ...
                mean(abs(diff(diff(cycle))), 'omitnan') / amplitude;
        else
            roughness(cycleIndex) = Inf;
        end
        decay30(cycleIndex) = singleDecay(cycle, timeMs, 0.70);
        decay50(cycleIndex) = singleDecay(cycle, timeMs, 0.50);
        decay75(cycleIndex) = singleDecay(cycle, timeMs, 0.25);
    end
end

metrics = table(correlation, MSE, preUpstrokeLevel, tailLevel, roughness, ...
    decay30, decay50, decay75, ...
    'VariableNames', {'Correlation', 'MSE', 'PreUpstrokeLevel', ...
    'TailLevel', 'Roughness', 'Decay30_ms', 'Decay50_ms', 'Decay75_ms'});
end

function duration = singleDecay(cycle, timeMs, targetLevel)
duration = NaN;
cycle = cycle(:);
timeMs = timeMs(:);
[peak, peakIndex] = max(cycle);
minimum = min(cycle);
amplitude = peak - minimum;
if peakIndex >= numel(cycle) || ~isfinite(amplitude) || amplitude <= eps
    return
end
normalized = (cycle - minimum) ./ amplitude;
relative = find(normalized(peakIndex:end) <= targetLevel, 1, 'first');
if ~isempty(relative)
    finishIndex = peakIndex + relative - 1;
    duration = timeMs(finishIndex) - timeMs(peakIndex);
end
end
