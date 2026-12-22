function s=wv_ca_means(s,beats,idx)
% Unrounded means of finite measurements, with an endpoint-specific count.
if ~ismember('TauStatus',beats.Properties.VariableNames),return;end
idx=idx(idx>=1 & idx<=height(beats) & idx==fix(idx));
for key=wv_ca_metrics()
    name=key{1};
    values=beats.(name)(idx);
    valid=values(isfinite(values));
    s.(name)=mean(valid(:));
    s.([name '_N'])=numel(valid);
end
s.KineticsReview_N=nnz(beats.KineticsQC(idx)~="OK" | beats.TauStatus(idx)~="OK");
end
