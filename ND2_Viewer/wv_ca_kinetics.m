function out = wv_ca_kinetics(time,signal,troughs,peaks)
%WV_CA_KINETICS Experimental CK1 endpoints on existing corrected Ca beats.
% Time in seconds. No redetection, resampling or changes to cycle selection.
time=time(:); signal=signal(:);
n=numel(peaks);
names=[wv_ca_metrics() { ...
    'CaOnset5_s','Rise10_s','Rise90_s','TauR2','TauNRMSE','TauSamples', ...
    'TauStart_s','TauEnd_s','TauOffsetFraction','TauScaleFraction'}];
out=array2table(nan(n,numel(names)),'VariableNames',names);
out.KineticsQC=repmat("Invalid segment",n,1);
out.TauStatus=repmat("Invalid segment",n,1);
if numel(signal)~=numel(time),return;end
for k=1:min(n,numel(troughs)-1)
    idx=double([troughs(k) peaks(k) troughs(k+1)]);
    if any(~isfinite(idx) | idx~=fix(idx)) || idx(1)<1 || idx(3)>numel(time) || any(diff(idx)<=0)
        continue
    end
    t=time(idx(1):idx(3));
    y=signal(idx(1):idx(3));
    if any(~isfinite(y) | ~isfinite(t)) || any(diff(t)<=0),continue;end
    [hi,p]=max(y);
    lo=min(y);
    if hi-lo<=eps || p<=1 || p>=numel(y),continue;end
    y=(y-lo)/(hi-lo);
    flags=strings(8,1);
    if p~=idx(2)-idx(1)+1,flags(1)="Peak mismatch";end
    if nnz(y==1)>1,flags(2)="Tied peak";end
    [onset,a]=crossing(t(1:p),y(1:p),.05,true);
    [t90,b]=crossing(t(1:p),y(1:p),.9,true);
    [t10,c]=crossing(t(1:p),y(1:p),.1,true);
    out.CaOnset5_s(k)=onset;
    out.Rise10_s(k)=t10;
    out.Rise90_s(k)=t90;
    if a==0,flags(3)="Missing 5% rise";end
    if max([a b c])>1,flags(4)="Repeated rise";end
    if t10<t90
        out.Rise10_90_ms(k)=1000*(t90-t10);
        if t10-onset>t90-t10
            flags(5)="Long 5-10% interval";
        end
    else
        flags(6)="Missing 10-90% rise";
    end
    fall=t(p:end); f=y(p:end);
    levels=[.70 .50 .25 .90 .10];
    times=nan(1,5); counts=zeros(1,5);
    for j=1:5
        [times(j),counts(j)]=crossing(fall,f,levels(j),false);
    end
    if any(counts>1),flags(7)="Repeated decay";end
    if any(counts(1:3)==0),flags(8)="Incomplete CaTD decay";end
    if isfinite(onset),out{k,1:3}=1000*(times(1:3)-onset);end
    flags=flags(flags~="");
    if isempty(flags),flags="OK";end
    out.KineticsQC(k)=join(flags," | ");
    out.TauStatus(k)="Missing decay window";
    if ~(times(4)<times(5)),continue;end
    use=fall>=times(4) & fall<=times(5);
    out.TauSamples(k)=nnz(use);
    if nnz(use)<8
        out.TauStatus(k)="Too few samples";
        continue
    end
    x=fall(use);
    out.TauStart_s(k)=x(1);
    out.TauEnd_s(k)=x(end);
    [tau,r2,err,coef,status]=fitDecay(1000*(x-x(1)),f(use));
    out.Tau_ms(k)=tau;
    out.TauR2(k)=r2;
    out.TauNRMSE(k)=err;
    out.TauOffsetFraction(k)=coef(1);
    out.TauScaleFraction(k)=coef(2);
    out.TauStatus(k)=status;
end
end

function [value,count]=crossing(t,y,q,rising)
% Count a plateau once. Use the first sample attaining the threshold.
if rising
    indices=find(y(1:end-1)<q & y(2:end)>=q);
    if y(1)==q && y(2)>q,indices=[1;indices(:)];end
else
    indices=find(y(1:end-1)>q & y(2:end)<=q);
end
count=numel(indices);
value=NaN;
if count==0,return;end
if rising,k=indices(end);else,k=indices(1);end
value=t(k)+(t(k+1)-t(k))*(q-y(k))/(y(k+1)-y(k));
end

function [tau,r2,err,coef,status]=fitDecay(x,y)
% Profile out offset and scale by linear least squares at each trial tau.
tau=NaN;r2=NaN;err=NaN;coef=[NaN;NaN];status="Flat decay";
total=sum((y-mean(y)).^2);
if total<=eps,return;end
low=median(diff(x)); high=2*x(end);
if low<=0 || high<=low || ~isfinite(high),status="Invalid window";return;end
[u,~,exitflag]=fminbnd(@(u)loss(exp(u),x,y),log(low),log(high), ...
    optimset('Display','off','TolX',1e-9));
candidate=exp(u);
[sse,coef]=loss(candidate,x,y);
r2=1-sse/total;
err=sqrt(sse/numel(y));
if exitflag<=0 || ~isfinite(r2) || coef(2)<=0
    status="Unresolved decay";
elseif candidate<=1.001*low || candidate>=.999*high
    status="Fit at bound";
elseif r2<.90
    status="Low R2";
else
    tau=candidate;
    status="OK";
end
end

function [sse,coef]=loss(tau,x,y)
design=[ones(size(x)) exp(-x/tau)];
coef=design\y;
sse=sum((y-design*coef).^2);
end
