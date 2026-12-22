function reason = nd2_workbook_exclusion_reason(result, validCycles)
%ND2_WORKBOOK_EXCLUSION_REASON Explain an excluded workbook row from its audit.
% Use recorded decisions, without rerunning filters or changing selections.
if isfield(result,'groupIncluded') && ~isempty(result.groupIncluded) && ...
        ~result.groupIncluded
    reason = "Excluded by whole-recording screening (reason not recorded).";
    if isfield(result,'groupExclusionReason')
        recorded = strip(string(result.groupExclusionReason));
        if isscalar(recorded) && ~ismissing(recorded) && strlength(recorded)>0 && ...
                ~strcmpi(recorded,"Included")
            reason = "Whole-recording screening: " + recorded;
        end
    end
elseif ~any(validCycles)
    reason = "No valid complete aligned cycles available.";
else
    reason = "No valid cycles retained after cycle screening or selection.";
    details = strings(0,1);
    if isfield(result,'cycleScreeningAudit') && ...
            istable(result.cycleScreeningAudit)
        audit = result.cycleScreeningAudit;
        if all(ismember({'Status','RemovalStage'},audit.Properties.VariableNames))
            stages = strip(string(audit.RemovalStage(strcmpi(string(audit.Status),"REMOVED"))));
            stages(ismissing(stages) | strlength(stages)==0) = "Stage not recorded";
            if ~isempty(stages) && ismember('ContributingCycles',audit.Properties.VariableNames)
                reason = char("Per-file mean excluded by cycle screening: " + join(stages,"; "));
                return
            end
            labels = unique(stages,'stable');
            details = strings(numel(labels),1);
            for index = 1:numel(labels)
                details(index) = sprintf('%s (%d cycles)',labels(index),nnz(stages==labels(index)));
            end
        end
    end
    if isempty(details)
        reason = reason + " Detailed removal stages were not recorded.";
    else
        reason = reason + " " + join(details,"; ");
    end
end
reason = char(reason);
end
