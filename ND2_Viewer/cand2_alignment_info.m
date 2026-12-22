function [method, label, definition] = cand2_alignment_info(result)
%CAND2_ALIGNMENT_INFO Describe Ca alignment, including older amp5 results.
method = 'amp5';
if isfield(result, 'alignmentMethod') && ~isempty(result.alignmentMethod)
    method = char(string(result.alignmentMethod));
end
if strcmp(method, 'dvdt_zero')
    label = 'Pre-peak trough (dV/dt = 0)';
    definition = ['retained local minimum immediately preceding the Ca peak; ' ...
        'discrete negative-to-positive slope turning point (not the peak)'];
else
    label = method;
    definition = ['upstroke sample nearest ' method ' before the retained Ca peak'];
end
end
