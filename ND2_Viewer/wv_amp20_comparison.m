function [values,n]=wv_amp20_comparison(r)
%WV_AMP20_COMPARISON Historical AP diagnostic only. Never replace lab v1 results.
% See apd_time_avg_separate16_3 method credits in THIRD_PARTY_NOTICES.md.
% Keep current preprocessing but use alternating extrema, a nearest-sample
% onset, discrete recovery and the first acquisition interval as a clock.
values=nan(1,7);n=0;
if ~isfield(r,'correctedBeforeMeasurement') || ~isfield(r,'acquisitionTime_s') || numel(r.acquisitionTime_s)<2
    return
end
step=1000*diff(r.acquisitionTime_s(1:2));
if ~isfinite(step)||step<=0,return;end
x=r.correctedBeforeMeasurement(:);
[p,t]=wv_legacy_extrema(x);
n=numel(p);
if n==0,return;end
b=nan(n,6);
for k=1:n
    y=x(t(k):t(k+1));
    [amp,pk]=max(y);
    if amp<=min(y),continue;end
    u=(y-min(y))/(amp-min(y));
    [~,on]=min(abs(u(1:pk)-.2));
    b(k,1)=amp;
    cut=[.7 .5 .2 .1];
    for j=1:4
        off=find(u(pk:end)<=cut(j),1);
        if ~isempty(off),b(k,j+1)=(pk+off-1-on)*step;end
    end
    b(k,6)=(pk-on)*step;
end
values(1:6)=round(mean(b,1,'omitnan'));
if n>1,values(7)=60000/(step*mean(diff(p)));end
end


