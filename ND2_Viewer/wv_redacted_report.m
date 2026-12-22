function [summary,lines] = wv_redacted_report(report)
%WV_REDACTED_REPORT Build a small sharing copy from explicit fields only.
% Never include free text, per-file fields, paths, logs or imported metadata.
mode=validatestring(report.mode,{'ap','calcium'});
info=wv_version();
summary=struct('schemaVersion',1,'redacted',true,'software',info, ...
    'citation',wv_citation(info),'mode',mode);
summary.scope='Aggregate counts only. Check small groups and permissions before sharing.';
keys={'initial','retained','excluded','failed','unprocessed','manualDecisions','individualExportFailures'};
for k=1:numel(keys)
    key=keys{k};
    summary.counts.(key)=checkedCount(report.counts.(key));
end
c=summary.counts;
lines=["#Redacted analysis summary   /   "+upper(string(mode))
    string(summary.scope)
    "Source names, paths, acquisition dates, settings and free-text messages are omitted."
    "#Recording outcomes"
    string(sprintf('Initial %d   |   Retained %d   |   Excluded %d',c.initial,c.retained,c.excluded))
    string(sprintf('Failed %d   |   Unprocessed %d',c.failed,c.unprocessed))
    string(sprintf('Manual decisions %d   |   Individual export failures %d', ...
        c.manualDecisions,c.individualExportFailures))
    "#Groups   /   retained of initial"];
summary.groups=cell(numel(report.groups),1);
for k=1:numel(report.groups)
    g=report.groups{k};
    alias=sprintf('Group %03d',k);
    row=struct('name',alias,'initial',checkedCount(g.initial),'retained',checkedCount(g.retained));
    summary.groups{k}=row;
    lines(end+1,1)=string(sprintf('%s    |    %d of %d',alias,row.retained,row.initial)); %#ok<AGROW>
end
end

function n=checkedCount(n)
if ~isnumeric(n) || ~isscalar(n) || ~isreal(n) || ~isfinite(n) || n<0 || n~=fix(n)
    error('WV:InvalidSummaryCount','Summary counts must be finite nonnegative integers.');
end
n=double(n);
end
