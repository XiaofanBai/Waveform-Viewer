function work=nd2_import_workspace_project(work,path,mode)
% Stage the entire merge before applying it to the workspace.
bundle=nd2_load_analysis_project(string(path),string(mode));
present=find(~cellfun(@isempty,bundle.results));
if ~isfield(bundle,'files')
    [~,bundle.finalIndices]=ismember(bundle.finalIndices,present);
    bundle.results=bundle.results(present);bundle.initialResults=bundle.initialResults(present);
    bundle.files=cellfun(@(r)char(r.filePath),bundle.results,'UniformOutput',false);
    bundle.errors=cell(size(bundle.files));
end
if any(ismember(lower(string(bundle.files)),lower(string(work.files))))
    error('ND2:DuplicateRecording','This project contains recordings already in the workspace.');
end
existing=work.results(~cellfun(@isempty,work.results));
incoming=bundle.finalResults;
if ~isempty(existing)
    reference=existing{1};
else
    reference=incoming{1};
    work.setup.retention=bundle.setup.retention;
    work.setup.extraction=bundle.setup.extraction;
    if mode=="calcium",work.setup.calciumOutputScale=char(cand2_output_info(reference));end
end
expectedMode=reference.cycleOutputMode;
if ~isempty(existing) && all(cellfun(@(r)~isfield(r,'cycleScreened') || ~r.cycleScreened,existing))
    expectedMode=work.setup.retention.outputMode;
end
for index=1:numel(incoming)
    r=incoming{index};
    if ~strcmp(r.cycleOutputMode,expectedMode) || ...
            normalized(r)~=normalized(reference)
        error('ND2:IncompatibleProject','Use the same cycle averaging and full-trace normalization settings.');
    end
    if mode=="ap"
        if apnd2_measurement_recipe(r)~=apnd2_measurement_recipe(reference)
            error('ND2:IncompatibleProject','The project uses a different AP measurement definition.');
        end
    elseif ~strcmp(cand2_alignment_info(r),cand2_alignment_info(reference)) || ...
            ~strcmp(cand2_output_info(r),cand2_output_info(reference))
        error('ND2:IncompatibleProject','Use matching Ca alignment and output units before importing.');
    end
    if mode=="calcium" && ~strcmp(cand2_output_info(r),work.setup.calciumOutputScale)
        error('ND2:IncompatibleProject','Choose the prior project Ca output units in Retention & averaging before importing.');
    end
    if normalized(r)~=logical(work.setup.extraction.NormalizeFullTrace)
        error('ND2:IncompatibleProject','Choose matching full-trace normalization before importing.');
    end
end
if ~isfield(work,'initialSnapshot') || isempty(work.initialSnapshot)
    work.initialSnapshot=cell(size(work.files));
end
offset=numel(work.files);
for index=1:numel(bundle.results)
    r=bundle.results{index};if isempty(r),continue;end
    r.importedSelectionLocked=true;
    r.importedProjectPath=char(path);
    r.importedScreeningRow=table();
    report=bundle.groupScreeningReport;
    if ismember('File',report.Properties.VariableNames)
        row=find(strcmpi(string(report.File),string(r.filePath)),1);
        if ~isempty(row),r.importedScreeningRow=report(row,:);end
    end
    bundle.results{index}=r;
end
work.files=[work.files(:)' bundle.files];work.results=[work.results(:)' bundle.results];
work.errors=[work.errors(:)' bundle.errors];
work.initialSnapshot=[work.initialSnapshot(:)' bundle.initialResults];
previous=nd2_reconcile_workspace_groups(work.files,work.rootDirectory,work.setup.grouping);
incomingGroups=nd2_reconcile_workspace_groups(bundle.files,work.rootDirectory,bundle.setup.grouping);
tree=nd2_group_hierarchy(incomingGroups);
work.setup.grouping=nd2_project_groups(work.files,work.rootDirectory,previous, ...
    offset+(1:numel(bundle.files)),tree.paths(incomingGroups.groupNumbers));
work.setup.grouping=nd2_project_groups(work.files,work.rootDirectory,work.setup.grouping, ...
    offset+bundle.finalIndices,bundle.groupLabels);
work.setup.grouping.manualOverrides(offset+1:end)=true;
work.sourceArchives=unique([work.sourceArchives(:);string(path)],'stable');
work.sourceProjects{end+1}=struct('path',string(path),'software',bundle.software,'setup',bundle.setup, ...
    'grouping',bundle.exportGrouping,'sourceArchives',bundle.sourceArchives,'files',{bundle.files});
end

function enabled=normalized(result)
enabled=isfield(result,'traceNormalizationEnabled') && result.traceNormalizationEnabled;
end
