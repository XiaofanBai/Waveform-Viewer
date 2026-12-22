function [cases,errors]=run_validation(folder)
%RUN_VALIDATION Evaluate the unchanged signal pipeline against analytic pulses.
% Run from the project root with addpath('ND2_Viewer','validation').
arguments
    folder (1,1) string = string(tempname)
end
if isfolder(folder) && numel(dir(folder))>2
    error('WV:OutputExists','Use a new or empty validation output folder.');
end
if ~isfolder(folder),mkdir(folder);end
cases=wv_cases();
n=height(cases);
counts=zeros(n,3);
bpm=nan(n,1);
baselineRMSE=nan(n,1);
rows=cell(n,1);
for k=1:n
    c=cases(k,:);
    [t,y,truth]=wv_synthetic(c.Mode,c.Rate_Hz,c.NoiseFraction,c.Drift_RFU,c.Shape,c.Seed);
    if c.Mode=="ap"
        r=apnd2_analyze_trace(t,y);
        values=r.perBeat{:,{'APD30_ms','APD50_ms','APD80_ms','APD90_ms','Upstroke_ms'}};
    else
        r=cand2_analyze_trace(t,y);
        values=r.perBeat{:,{'Decay30_ms','Decay50_ms','Decay75_ms','Upstroke_ms'}};
    end
    baselineRMSE(k)=sqrt(mean((r.baseline-truth.baseline(r.sourceFrameIndices)).^2));
    % Use source sample coordinates to account for Ca's one-based internal time.
    peaks=t(r.sourceFrameIndices(r.peakIndices));
    available=true(size(peaks));
    actual=nan(numel(truth.peakSeconds),numel(truth.names));
    peakError=nan(size(actual,1),1);
    for j=1:numel(truth.peakSeconds)
        delta=peaks-truth.peakSeconds(j);
        delta(~available)=Inf;
        [distance,index]=min(abs(delta));
        if ~isempty(distance) && distance<=0.1
            available(index)=false;
            actual(j,:)=values(index,:);
            peakError(j)=1000*delta(index);
        end
    end
    counts(k,:)=[numel(truth.peakSeconds),numel(peaks),nnz(~available)];
    bpm(k)=r.summary.beatRate_bpm-truth.bpm;
    [beat,metric]=ndgrid(1:size(actual,1),1:size(actual,2));
    expected=reshape(truth.ms(metric),[],1);
    rows{k}=table(repmat(k,numel(beat),1),beat(:),reshape(truth.names(metric),[],1), ...
        peakError(beat(:)),expected,actual(:),actual(:)-expected,'VariableNames', ...
        {'CaseID','Beat','Metric','PeakError_ms','Expected_ms','Measured_ms','Error_ms'});
end
cases.CaseID=(1:n)';
cases.Expected=counts(:,1);
cases.Detected=counts(:,2);
cases.Matched=counts(:,3);
cases.Missed=cases.Expected-cases.Matched;
cases.Extra=cases.Detected-cases.Matched;
cases.BPMError=bpm;
cases.BaselineRMSE_RFU=baselineRMSE;
errors=vertcat(rows{:});
errors.Mode=cases.Mode(errors.CaseID);
errors.Rate_Hz=cases.Rate_Hz(errors.CaseID);
errors.NoiseFraction=cases.NoiseFraction(errors.CaseID);
writetable(cases,fullfile(folder,'cases.csv'));
writetable(errors,fullfile(folder,'measurements.csv'));
summary=table();
for mode=["ap","calcium"]
    subset=errors(errors.Mode==mode,:);
    for name=unique(subset.Metric,'stable')'
        e=subset.Error_ms(subset.Metric==name);
        valid=e(isfinite(e));
        row=table(mode,name,numel(e),numel(valid),mean(valid),mean(abs(valid)), ...
            sqrt(mean(valid.^2)),'VariableNames', ...
            {'Mode','Metric','Expected','Finite','Bias_ms','MAE_ms','RMSE_ms'});
        summary=[summary;row]; %#ok<AGROW>
    end
end
disp(summary);
writetable(summary,fullfile(folder,'summary.csv'));
wv_write_json(fullfile(folder,'environment.json'),wv_environment());
fig=figure('Visible','off','Position',[10 10 1080 700],'Color','w');
cleanup=onCleanup(@()delete(fig));
layout=tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
colors=[0 .33 .60;.82 .32 .02;.08 .50 .33];
for mode=["ap","calcium"]
    target="APD80";caption="AP";
    if mode=="calcium",target="Decay75";caption="Calcium";end
    fs=[100 200 500];
    for metric=["UPD",target]
        ax=nexttile(layout);
        hold(ax,'on');
        subset=errors(errors.Metric==metric & errors.Mode==mode,:);
        yline(ax,0,'Color',[.5 .5 .5],'HandleVisibility','off');
        for h=1:3
            sample=subset(subset.Rate_Hz==fs(h),:);
            scatter(ax,100*sample.NoiseFraction+(h-2)*.13,sample.Error_ms, ...
                24,colors(h,:),'filled','MarkerFaceAlpha',.55, ...
                'DisplayName',sprintf('%d Hz',fs(h)));
        end
        title(ax,caption+" | "+metric+" error");
        xlabel(ax,'Noise SD (% of amplitude)');ylabel(ax,'Measured minus expected (ms)');
        xlim(ax,[-.5 5.5]);xticks(ax,[0 1 5]);
        legend(ax,'Location','northwest','Box','off');
    end
end
title(layout,sprintf('Synthetic waveforms  |  %d/%d reference peaks matched at 60 bpm', ...
    sum(cases.Matched),sum(cases.Expected)));
exportgraphics(fig,fullfile(folder,'validation.png'),'Resolution',300);
exportgraphics(fig,fullfile(folder,'validation.pdf'),'ContentType','vector');
fprintf('Validation files written to %s\n',folder);
end
