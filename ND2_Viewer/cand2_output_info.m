function [scale, axisLabel, csvSuffix] = cand2_output_info(result)
%CAND2_OUTPUT_INFO Units for representative Ca curves (not screening data).
scale = "normalized";
if isfield(result,'calciumOutputScale') && ~isempty(result.calciumOutputScale)
    scale = lower(string(result.calciumOutputScale));
end
if ~isscalar(scale) || ~ismember(scale,["normalized","rfu"])
    error('CAND2:BadOutputScale','Ca output scale must be normalized or rfu.');
end
if scale == "rfu"
    axisLabel = 'Filtered, baseline-corrected fluorescence (RFU)';
    csvSuffix = "RFU";
else
    axisLabel = 'Normalized fluorescence';
    csvSuffix = "NormalizedFluorescence";
end
end
