function summary = nd2_grouped_mean_data(cycles, cycleGroups, grouping)
%ND2_GROUPED_MEAN_DATA The plotted group means without creating graphics.
cycles=double(cycles);
cycleGroups=string(cycleGroups(:));
if size(cycles,1)~=numel(cycleGroups)
    error('APND2:GroupedCycleSizeMismatch','Each cycle must have one group label.');
end
finiteRows=all(isfinite(cycles),2);
cycles=cycles(finiteRows,:);cycleGroups=cycleGroups(finiteRows);
if isempty(cycles)
    error('APND2:NoCycles','There are no finite AP cycles to plot.');
end
meanMode=string(grouping.meanMode);
groupNames=string(grouping.groupNames(:));
groupNames=groupNames(ismember(groupNames,cycleGroups));
groupMeans=nan(size(cycles,2),numel(groupNames));
for index=1:numel(groupNames)
    groupMeans(:,index)=nd2_robust_cycle_summary( ...
        cycles(cycleGroups==groupNames(index),:),0.20);
end
if meanMode=="pooled"
    meanCurves=nd2_robust_cycle_summary(cycles,0.20);
    meanLabels="All groups pooled";
else
    meanLabels=groupNames;
    meanCurves=groupMeans;
end
summary=struct('meanCurves',meanCurves,'meanLabels',meanLabels,'meanMode',meanMode, ...
    'groupNames',groupNames,'groupMeans',groupMeans);
end
