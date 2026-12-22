function folder=wv_review(results,grouping,screened,outputDirectory,mode)
%WV_REVIEW Describe variation between recordings separately from beat counts.
folder=fullfile(outputDirectory,'Review');
if isfolder(folder),error('WV:ExistingReview','Choose a new directory for the review report.');end
fields=["APD30_ms","APD50_ms","APD80_ms","APD90_ms","upstroke10_90_ms"];
if mode=="calcium"
    fields=["decay30_ms","decay50_ms","decay75_ms","upstroke_ms"];
    if all(cellfun(@(r)isfield(r.summary,'Tau_ms'),results))
        fields=[fields string(wv_ca_metrics())];
    end
end
fields=["beatRate_bpm",fields];
labels=string(grouping.labels(:));
paths=string(cellfun(@(r)r.filePath,results,'UniformOutput',false));
paths=paths(:);
if numel(labels)~=numel(results) || isempty(results) || any(ismissing(labels) | strlength(labels)==0)
    error('WV:MissingLabels','Provide one final group path per retained recording.');
end
groups=unique(labels,'stable');
rows=cell(numel(groups),numel(fields));
for g=1:numel(groups)
    name=groups(g);
    members=results(labels==name);
    if mode=="ap" && ~all(cellfun(@(r)apnd2_measurement_recipe(r)== ...
            apnd2_measurement_recipe(members{1}),members))
        error('WV:MixedRecipes','Use a single AP measurement recipe for each group summary.');
    end
    for j=1:numel(fields)
        field=fields(j);
        values=cellfun(@(r)r.summary.(field),members);
        values=values(isfinite(values));
        sd=NaN;
        if numel(values)>1,sd=std(values,0);end
        metric=field;
        if startsWith(field,"upstroke")
            metric="OnsetToPeak_ms";
            if mode=="ap" && apnd2_measurement_recipe(members{1})~="lab_v1_1_0"
                metric="LegacyUpstroke_ms";
            end
        end
        rows{g,j}=table(name,metric,numel(members),numel(values),mean(values),sd, ...
            'VariableNames',{'Group','Metric','Recordings','Finite','Mean','SampleSD'});
    end
end
mkdir(folder);
writetable(vertcat(rows{:}),fullfile(folder,'conditions.csv'));
screened=screened(~cellfun(@isempty,screened));
records=cell(numel(screened),1);
for k=1:numel(screened)
    r=screened{k};
    id=find(paths==string(r.filePath),1);
    group="";decision="Retained";retained=~isempty(id);
    if retained
        group=labels(id);
    else
        id=NaN;
        decision=string(nd2_workbook_exclusion_reason(r,all(isfinite(r.beatMatrix),1)));
    end
    records{k}=table(k,id,string(r.baseName),group,retained,decision,wv_qc(r), ...
        'VariableNames',{'ReviewID','RecordingID','Recording','RetainedGroup','Retained','Decision','Review'});
    if mode=="calcium" && isfield(r,'perBeat') && ~isempty(r.perBeat) && ...
            all(ismember({'OnsetTime_s','PeakTime_s','Upstroke_ms'},r.perBeat.Properties.VariableNames))
        [checks,reviewed]=wv_ca_onset_status(r);
        rowsForReview=table((1:height(r.perBeat))',r.perBeat.OnsetTime_s,r.perBeat.PeakTime_s, ...
            r.perBeat.Upstroke_ms,checks,reviewed,'VariableNames', ...
            {'SourceBeat','Onset_s','Peak_s','AutomaticUPD_ms','OnsetReview','ReviewedUPD_ms'});
        writetable(rowsForReview,fullfile(folder,sprintf('onsets_%04d.csv',k)));
    end
    if isfield(r,'cycleScreeningAudit') && ~isempty(r.cycleScreeningAudit)
        writetable(r.cycleScreeningAudit,fullfile(folder,sprintf('screen_%04d.csv',k)));
    end
end
if ~isempty(records),writetable(vertcat(records{:}),fullfile(folder,'quality.csv'));end
end
