function report = cand2_complete_filter_report(report)
%CAND2_COMPLETE_FILTER_REPORT Allow legacy Ca reports to merge with new ones.
if width(report)==0,return;end
n=height(report);
unknown={'MeanDecay30_ms','MeanDecay75_ms','Decay30_SD_ms','Decay75_SD_ms', ...
    'Decay30_STD_over_mean_Decay30','Decay75_STD_over_mean_Decay75'};
for k=1:numel(unknown)
    if ~ismember(unknown{k},report.Properties.VariableNames)
        report.(unknown{k})=nan(n,1);
    end
end
limits={'MaximumDecay30_STD_over_mean_Decay30','MaximumDecay75_STD_over_mean_Decay75'};
for k=1:numel(limits)
    if ~ismember(limits{k},report.Properties.VariableNames)
        report.(limits{k})=inf(n,1); % Older runs did not apply these filters.
    end
end
passes={'Decay30RelativeStdPass','Decay75RelativeStdPass','DecayRelativeStdPass'};
for k=1:numel(passes)
    if ~ismember(passes{k},report.Properties.VariableNames),report.(passes{k})=true(n,1);end
end
if ~ismember('DecayRelativeStdUnits',report.Properties.VariableNames)
    report.DecayRelativeStdUnits=repmat("ratio",n,1);
end
if ~ismember('DecayRelativeStdStage',report.Properties.VariableNames)
    report.DecayRelativeStdStage=repmat("not applied (legacy project)",n,1);
end
end
