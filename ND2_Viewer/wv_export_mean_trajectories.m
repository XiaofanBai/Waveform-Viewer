function groupedPath=wv_export_mean_trajectories(timeMs,summary,csvPath)
%WV_EXPORT_MEAN_TRAJECTORIES Preserve pooled CSV data and separate leaf means.
suffix="NormalizedFluorescence";
if isfield(summary,'outputUnitSuffix'),suffix=string(summary.outputUnitSuffix);end
[time,curves]=nd2_densify_upstroke(double(timeMs(:)),double(summary.meanCurves),10);
if summary.meanMode=="pooled"
    pooled=table(time,curves(:,1),'VariableNames',{'Time_ms',char("RobustMean_"+suffix)});
    writetable(pooled,csvPath);
    if numel(summary.groupNames)<2,groupedPath="";return;end
    [time,curves]=nd2_densify_upstroke(double(timeMs(:)),double(summary.groupMeans),10);
end
labels=string(summary.groupNames(:));
headers=["Time_ms";"RobustMean_"+regexprep(labels,'[\r\n\t]',' ')+"_"+suffix];
headers=matlab.lang.makeUniqueStrings(cellstr(headers));
curveTable=array2table([time curves],'VariableNames',headers);
if summary.meanMode~="pooled",writetable(curveTable,csvPath);end
groupedPath=wv_group_sheets(csvPath,curveTable,labels,"curves");
end
