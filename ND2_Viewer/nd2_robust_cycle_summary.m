function [meanCycle, SEM, weights] = nd2_robust_cycle_summary(cycles, preFraction)
%ND2_ROBUST_CYCLE_SUMMARY Arithmetic mean and SEM of aligned cycles.
%
% The historical function name is retained so saved workflows continue to
% run. Cycles must already be aligned on the recording's chosen reference. No temporal
% smoothing, pre-upstroke flattening, tail clamping, or robust reweighting
% is applied here because those operations deform the averaged AP shape.

arguments
    cycles double
    preFraction (1, 1) double = 0.20 %#ok<INUSA>
end

if isempty(cycles)
    meanCycle = zeros(0, 1);
    SEM = zeros(0, 1);
    weights = zeros(0, 1);
    return
end

finiteRows = all(isfinite(cycles), 2);
cycles = cycles(finiteRows, :);
if isempty(cycles)
    meanCycle = zeros(0, 1);
    SEM = zeros(0, 1);
    weights = zeros(0, 1);
    return
end

nCycles = size(cycles, 1);
weights = ones(nCycles, 1) / nCycles;
meanCycle = mean(cycles, 1, 'omitnan')';
if nCycles == 1
    SEM = zeros(size(meanCycle));
else
    SEM = std(cycles, 0, 1, 'omitnan')' / sqrt(nCycles);
end
end
