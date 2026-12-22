function result = cand2_set_output_scale(result, scale)
%CAND2_SET_OUTPUT_SCALE Change representative curves without rereading ND2.
scale=lower(string(scale));
probe=struct('calciumOutputScale',scale);
cand2_output_info(probe); % Validate before changing the result.
if isfield(result,'calciumOutputScale') && ...
        strcmpi(result.calciumOutputScale,scale)
    return
end
result.calciumOutputScale=char(scale);
mode="individual";
if isfield(result,'cycleOutputMode'),mode=string(result.cycleOutputMode);end
result=nd2_set_cycle_output(result,mode);
end
