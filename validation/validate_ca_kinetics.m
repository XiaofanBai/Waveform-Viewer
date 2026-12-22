function stats=validate_ca_kinetics(folder)
%VALIDATE_CA_KINETICS CK1 analytic and complete trace processing benchmarks.
arguments
    folder (1,1) string = string(tempname)
end
if isfolder(folder) || isfile(folder),error('WV:OutputExists','Choose a new folder.');end
mkdir(folder);
keys=wv_ca_metrics();
% Linear rise and exponential tail. All peaks fall on the sampling grid.
% The pulse returns to zero at the next reset, after all reference crossings.
[fs,tau,rise]=ndgrid([100 200 500],[100 200],[60 120]);
direct=cell(numel(fs),1);
full=cell(numel(fs)*6,1);
id=0;
for k=1:numel(fs)
    f=fs(k); d=tau(k); a=rise(k);
    truth=[.95*a-d*log([.7 .5 .25]) .8*a d];
    u=(-.2:1/f:1.3)';
    pulse=wave(u,a,d);
    [~,peak]=max(pulse);
    q=wv_ca_kinetics(u,17+80*pulse,[1 numel(u)],peak);
    direct{k}=row("Isolated",f,d,a,0,0,k,1,truth,q{:,keys},1,1);
    direct{k}.CrossingReview=repmat(q.KineticsQC,5,1);
    t=(0:14*f)'/f;
    peaks=(1:1.5:11.5)';
    clean=zeros(size(t));
    for j=1:numel(peaks)
        clean=clean+wave(t-peaks(j),a,d);
    end
    for noise=[0 .01 .05]
        for drift=[0 -80]
            id=id+1;
            stream=RandStream('mt19937ar','Seed',71000+id);
            y=1000+drift*(t/t(end)).^2+200*(clean+noise*randn(stream,size(t)));
            r=cand2_analyze_trace(t,y);
            actual=nan(numel(peaks),5);
            found=t(r.peakIndices);
            matches=abs(peaks-found(:)')<=.1;
            uniqueMatch=matches & sum(matches,2)==1 & sum(matches,1)==1;
            [i,j]=find(uniqueMatch);
            review=repmat("Unmatched",numel(peaks),1);review(i)=r.perBeat.KineticsQC(j);
            actual(i,:)=r.perBeat{j,keys};
            full{id}=row("Pipeline",f,d,a,noise,drift,id,numel(peaks),truth,actual,numel(found),numel(i));
            full{id}.CrossingReview=repmat(review,5,1);
        end
    end
end
raw=vertcat(direct{:},full{:});
writetable(raw,fullfile(folder,'SyntheticCases.csv'));
stats=table();
groups=["Isolated","Pipeline","Pipeline","Pipeline","Pipeline"];
levels=[0 0 .01 .05 NaN];
for group=1:numel(groups)
    use=raw.Stage==groups(group);
    if isfinite(levels(group)),use=use & raw.Noise==levels(group);end
    for j=1:5
        part=raw(use & raw.Metric==keys{j},:);
        errors=part.Error_ms(isfinite(part.Error_ms));
        line=table(groups(group),levels(group),string(keys{j}),height(part),numel(errors), ...
            mean(errors),mean(abs(errors)),sqrt(mean(errors.^2)),median(abs(errors)),max([NaN;abs(errors)],[],'omitnan'), ...
            'VariableNames',{'Stage','Noise','Metric','Expected','Finite','Bias_ms','MAE_ms','RMSE_ms','MedianAE_ms','MaxAE_ms'});
        stats=[stats;line]; %#ok<AGROW>
    end
end
writetable(stats,fullfile(folder,'SyntheticSummary.csv'));
disp(stats)
end

function pulse=wave(t,a,d)
ms=round(t*1000,8);
pulse=max(0,1+ms/a);
pulse(ms>=0)=exp(-ms(ms>=0)/d);
pulse(ms>=1250)=0;
end

function T=row(stage,fs,tau,rise,noise,drift,id,n,truth,actual,detected,matched)
keys=string(wv_ca_metrics());
[beat,metric]=ndgrid(1:n,1:5);
expand=@(v)repmat(v,numel(beat),1);
expected=reshape(truth(metric),[],1);
T=table(expand(stage),expand(id),expand(fs),expand(tau),expand(rise),expand(noise), ...
    expand(drift),expand(detected),expand(matched),beat(:),reshape(keys(metric),[],1), ...
    expected,actual(:),actual(:)-expected,'VariableNames',{'Stage','CaseID','Hz','Tau_ms', ...
    'Ramp_ms','Noise','Drift_RFU','Detected','Matched','Beat','Metric','Expected_ms','Measured_ms','Error_ms'});
end
