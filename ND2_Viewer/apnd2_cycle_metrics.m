function metrics = apnd2_cycle_metrics(cycles, timeMs)
%APND2_CYCLE_METRICS Calculate the values used by the cycle selector.

arguments
    cycles (:, :) double
    timeMs (:, 1) double
end

timeMs = timeMs(:)';
n = size(cycles, 1);
if size(cycles, 2) ~= numel(timeMs)
    error('APND2:CycleMetricSizeMismatch', ...
        'Each AP cycle must contain one value for every time point.');
end

correlation = zeros(n, 1);
MSE = zeros(n, 1);
preUpstrokeLevel = nan(n, 1);
tailLevel = nan(n, 1);
roughness = nan(n, 1);
APD30_ms = nan(n, 1);
APD50_ms = nan(n, 1);
APD70_ms = nan(n, 1);
APD80_ms = nan(n, 1);
APD90_ms = nan(n, 1);

if n == 0
    metrics = table(correlation, MSE, preUpstrokeLevel, tailLevel, roughness, ...
        APD30_ms, APD50_ms, APD70_ms, APD80_ms, APD90_ms, ...
        'VariableNames', {'Correlation', 'MSE', 'PreUpstrokeLevel', ...
        'TailLevel', 'Roughness', 'APD30_ms', 'APD50_ms', 'APD70_ms', ...
        'APD80_ms', 'APD90_ms'});
    return
end

reference = median(cycles, 1, 'omitnan');
boundaryPoints = max(1, round(0.08 * size(cycles, 2)));
for cycleIndex = 1:n
    cycle = cycles(cycleIndex, :);
    coefficients = corrcoef(cycle, reference, 'Rows', 'complete');
    if isequal(size(coefficients), [2 2]) && isfinite(coefficients(1, 2))
        correlation(cycleIndex) = coefficients(1, 2);
    end
    difference = cycle - reference;
    MSE(cycleIndex) = mean(difference(isfinite(difference)).^2, 'omitnan');
    preUpstrokeLevel(cycleIndex) = mean(cycle(1:boundaryPoints), 'omitnan');
    tailLevel(cycleIndex) = mean(cycle(end-boundaryPoints+1:end), 'omitnan');
    amplitude = max(cycle, [], 'omitnan') - min(cycle, [], 'omitnan');
    if isfinite(amplitude) && amplitude > 1e-9
        roughness(cycleIndex) = mean(abs(diff(diff(cycle))), 'omitnan') / amplitude;
    else
        roughness(cycleIndex) = Inf;
    end
    APD30_ms(cycleIndex) = apnd2_duration_landmarks(cycle, timeMs, 30);
    APD50_ms(cycleIndex) = apnd2_duration_landmarks(cycle, timeMs, 50);
    APD70_ms(cycleIndex) = apnd2_duration_landmarks(cycle, timeMs, 70);
    APD80_ms(cycleIndex) = apnd2_duration_landmarks(cycle, timeMs, 80);
    APD90_ms(cycleIndex) = apnd2_duration_landmarks(cycle, timeMs, 90);
end

metrics = table(correlation, MSE, preUpstrokeLevel, tailLevel, roughness, ...
    APD30_ms, APD50_ms, APD70_ms, APD80_ms, APD90_ms, ...
    'VariableNames', {'Correlation', 'MSE', 'PreUpstrokeLevel', ...
    'TailLevel', 'Roughness', 'APD30_ms', 'APD50_ms', 'APD70_ms', ...
    'APD80_ms', 'APD90_ms'});
end

