function [results,initial,report]=nd2_workspace_screening(results,initial,setup)
% Keep archived selections and their original audit while filtering new files.
original=results;
skipFilters=isfield(setup,'skipPreliminaryFilters') && setup.skipPreliminaryFilters;
if strcmpi(setup.extraction.AnalysisMode,'calcium')
    frozen=cand2_prepare_all_processed_results(results);
    [results,report]=cand2_apply_group_filters(results,setup.targetBPM,setup.bpmTolerance, ...
        setup.maximumCycleSD,setup.maximumDecayRelativeStd,skipFilters);
else
    frozen=apnd2_prepare_all_processed_results(results);
    [results,report]=apnd2_apply_group_filters(results,setup.targetBPM,setup.bpmTolerance, ...
        setup.maximumAPDRelativeStd,skipFilters);
end
if isempty(initial),initial=cell(size(results));end
indices=find(~cellfun(@isempty,original));
for row=1:numel(indices)
    index=indices(row);r=original{index};
    locked=isfield(r,'importedSelectionLocked') && r.importedSelectionLocked;
    if ~locked || isempty(initial{index}),initial{index}=frozen{index};end
    if ~locked,continue;end
    results{index}=r;
    archived=table();
    if isfield(r,'importedScreeningRow'),archived=r.importedScreeningRow;end
    for name=string(report.Properties.VariableNames)
        if ismember(name,archived.Properties.VariableNames)
            report.(name)(row,:)=archived.(name)(1,:);
        elseif isnumeric(report.(name))
            report.(name)(row,:)=NaN;
        elseif islogical(report.(name))
            report.(name)(row,:)=false;
        elseif isstring(report.(name))
            report.(name)(row,:)="Imported prior selection";
        end
    end
    report.Recording(row)=string(r.baseName);report.File(row)=string(r.filePath);
    report.Included(row)=~isfield(r,'groupIncluded') || r.groupIncluded;
    report.Reason(row)="Imported prior selection";
    if isfield(r,'groupExclusionReason'),report.Reason(row)=string(r.groupExclusionReason);end
end
end
