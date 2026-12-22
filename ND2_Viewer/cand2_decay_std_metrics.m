function [values, meanValues, relativeValues] = cand2_decay_std_metrics(result, selectedOnly)
%CAND2_DECAY_STD_METRICS Sample SD/mean Decay30 and Decay75 within one ND2.
arguments
    result struct
    selectedOnly (1,1) logical = false
end
values=nan(1,2);meanValues=nan(1,2);relativeValues=nan(1,2);
fields={'Decay30_ms','Decay75_ms'};
if ~isfield(result,'perBeat') || ~istable(result.perBeat) || ...
        ~all(ismember(fields,result.perBeat.Properties.VariableNames))
    return
end
n=size(result.beatMatrix,2);
valid=false(1,n);
if n>0,valid=all(isfinite(result.beatMatrix),1);end
if selectedOnly && isfield(result,'selectedBeatMask') && numel(result.selectedBeatMask)==n
    valid=valid & logical(result.selectedBeatMask(:)');
end
source=(1:n)';
if isfield(result,'alignmentBeatIndices') && numel(result.alignmentBeatIndices)==n
    source=round(result.alignmentBeatIndices(:));
end
source=source(valid);
source=unique(source(isfinite(source) & source>=1 & source<=height(result.perBeat)),'stable');
for k=1:2
    durations=double(result.perBeat.(fields{k})(source));
    durations=durations(isfinite(durations));
    if isempty(durations),continue;end
    meanValues(k)=mean(durations);
    values(k)=std(durations,0);
    if meanValues(k)>0,relativeValues(k)=values(k)/meanValues(k);end
end
end
