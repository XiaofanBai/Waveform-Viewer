function result = nd2_set_cycle_output(result, outputMode)
%ND2_SET_CYCLE_OUTPUT Build displayed/exported curves from retained cycles.
%
% selectedBeatMask always describes the original cycles retained after
% screening. selectedBeatMatrix is the output representation requested by
% the user: either every retained cycle or one within-recording mean curve.

arguments
    result struct
    outputMode (1, 1) string {mustBeMember(outputMode, ...
        ["individual", "per_file_mean"])}
end

nCycles = size(result.beatMatrix, 2);
validMask = false(1, nCycles);
if nCycles > 0
    validMask = all(isfinite(result.beatMatrix), 1);
end
selectedMask = validMask;
if isfield(result, 'selectedBeatMask') && ...
        numel(result.selectedBeatMask) == nCycles
    selectedMask = validMask & logical(result.selectedBeatMask(:)');
end
result.selectedBeatMask = selectedMask;

outputMatrix=result.beatMatrix;
if isfield(result,'analysisType') && strcmpi(result.analysisType,'calcium')
    outputMatrix=cand2_cycle_output_matrix(result);
end
retainedCycles = outputMatrix(:, selectedMask);
[meanCycle, semCycle, weights] = ...
    nd2_robust_cycle_summary(retainedCycles', 0.20);

if outputMode == "per_file_mean" && ~isempty(retainedCycles)
    result.selectedBeatMatrix = meanCycle(:);
    result.cycleAggregationMethod = ...
        'arithmetic mean of retained cycles within each ND2 recording';
else
    result.selectedBeatMatrix = retainedCycles;
    result.cycleAggregationMethod = 'retained cycles kept individually';
end

result.robustMean = meanCycle;
result.robustSEM = semCycle;
result.robustWeights = weights;
result.cycleOutputMode = char(outputMode);
result.retainedCycleCount = size(retainedCycles, 2);
result.outputCurveCount = size(result.selectedBeatMatrix, 2);
end
