function bundle = nd2_load_analysis_project(projectPath, expectedAnalysisMode)
%ND2_LOAD_ANALYSIS_PROJECT Validate and restore completed AP or Ca analysis.
% No original ND2 file is opened while loading this project.

arguments
    projectPath (1,1) string
    expectedAnalysisMode (1,1) string = "ap"
end

expectedAnalysisMode = lower(expectedAnalysisMode);
if ~isfile(projectPath)
    error('APND2:MissingProject', 'Project file not found: %s', projectPath);
end
stored = load(char(projectPath), 'project');
if ~isfield(stored, 'project') || ~isstruct(stored.project) || ...
        ~isscalar(stored.project)
    error('APND2:InvalidProject', ...
        'Choose a complete project or analysis project MAT file.');
end
project = stored.project;
if expectedAnalysisMode=="auto" && isfield(project,'analysisMode')
    expectedAnalysisMode=lower(string(project.analysisMode));
end
if ~isscalar(expectedAnalysisMode) || ~ismember(expectedAnalysisMode,["ap","calcium"])
    error('APND2:IncompatibleProject','The project has no supported analysis mode.');
end
expectedFormat="APND2_ANALYSIS_PROJECT";
if expectedAnalysisMode=="calcium",expectedFormat="CAND2_ANALYSIS_PROJECT";end
required = {'format','formatVersion','algorithmVersion','analysisMode','results', ...
    'finalIndices','grouping','setup'};
if ~all(isfield(project, required)) || ...
        ~strcmp(string(project.format), expectedFormat) || ...
        ~ismember(project.formatVersion, [1 2]) || ...
        ~(isequal(project.algorithmVersion,1) || ...
        (expectedAnalysisMode=="ap" && isequal(project.algorithmVersion,2))) || ...
        ~strcmpi(string(project.analysisMode), expectedAnalysisMode)
    error('APND2:IncompatibleProject', ...
        'This is not a supported %s analysis project (format version 1 or 2).', ...
        expectedAnalysisMode);
end
if ~iscell(project.results) || ~isrow(project.results) || ...
        ~isnumeric(project.finalIndices) || ~isreal(project.finalIndices) || ~isvector(project.finalIndices) || ...
        any(project.finalIndices < 1 | ...
        project.finalIndices > numel(project.results) | ...
        project.finalIndices ~= fix(project.finalIndices)) || ...
        numel(unique(project.finalIndices)) ~= numel(project.finalIndices) || ...
        isempty(project.finalIndices)
    error('APND2:InvalidProject', 'The project result index is damaged.');
end
indices = double(project.finalIndices(:)');
isComplete=isequal(project.formatVersion,2);
if expectedAnalysisMode=="calcium"
    project.results=cellfun(@wv_ca_attach,project.results,'UniformOutput',false);
    if isfield(project,'initialResults') && iscell(project.initialResults)
        project.initialResults=cellfun(@wv_ca_attach,project.initialResults,'UniformOutput',false);
    end
end
if isComplete
    if ~all(isfield(project,{'viewerState','initialResults'}))
        error('ND2:InvalidCompleteProject','The complete project is missing its viewer state or initial results.');
    end
    snapshot=project.viewerState;
    snapshot.results=project.results;snapshot.initialSnapshot=project.initialResults;
    snapshot=nd2_validate_viewer_snapshot(snapshot,expectedAnalysisMode);
end
% Projects written before the normalized-Amp rounding fix may contain
% zeroed summary ratios even though their per-beat values are intact.
% Repair only the in-memory normalized results; leave the archive untouched.
for k = 1:numel(project.results)
    if isComplete,break;end
    result = project.results{k};
    if expectedAnalysisMode ~= "ap" || isempty(result) || ~isstruct(result) || ...
            ~isfield(result,'traceNormalizationEnabled') || ...
            ~result.traceNormalizationEnabled || ...
            ~all(isfield(result,{'perBeat','beatMatrix','summary'}))
        continue
    end
    if isfield(result,'allDetectedSummary') && ...
            isfield(result.allDetectedSummary,'amplitude_RFU') && ...
            isfield(result.allDetectedSummary,'f0_RFU')
        amplitude=result.allDetectedSummary.amplitude_RFU;
        f0=result.allDetectedSummary.f0_RFU;
        if isfinite(amplitude) && isfinite(f0) && f0~=0
            result.allDetectedSummary.deltaF_F0=amplitude/f0;
            result.allDetectedSummary.amplitude_dFF_percent=100*amplitude/f0;
        end
    end
    project.results{k}=apnd2_refresh_selected_summary(result);
end
if expectedAnalysisMode == "calcium" && ~isComplete
    for k = 1:numel(project.results)
        result = project.results{k};
        if ~isempty(result) && isstruct(result) && ...
                all(isfield(result,{'perBeat','beatMatrix','summary'}))
            project.results{k} = cand2_refresh_selected_summary(result);
        end
    end
end
finalResults = project.results(indices);
if expectedAnalysisMode=="ap" && project.algorithmVersion==2
    recipes=string(cellfun(@apnd2_measurement_recipe,finalResults,'UniformOutput',false));
    if any(recipes~="lab_v1_1_0")
        error('APND2:InvalidProject','This v1-measurement archive is missing its AP recipe metadata.');
    end
end
if any(cellfun(@isempty, finalResults)) || ...
        ~isstruct(project.grouping) || ...
        ~isfield(project.grouping, 'labels') || ...
        numel(project.grouping.labels) ~= numel(indices)
    error('APND2:InvalidProject', ...
        'The project is missing retained results or their group assignments.');
end
needed = {'filePath','baseName','beatMatrix','beatTime','selectedBeatMatrix', ...
    'selectedBeatMask','summary','perBeat'};
for k = 1:numel(finalResults)
    result = finalResults{k};
    if ~isstruct(result) || ~isscalar(result) || ~all(isfield(result, needed)) || ...
            isempty(result.selectedBeatMatrix) || ...
            ~isvector(result.beatTime) || numel(result.beatTime)<2 || ...
            any(~isfinite(result.beatTime)) || any(diff(result.beatTime)<=0) || ...
            size(result.selectedBeatMatrix,1)~=numel(result.beatTime) || ...
            size(result.beatMatrix,1)~=numel(result.beatTime) || ...
            numel(result.selectedBeatMask)~=size(result.beatMatrix,2) || ...
            any(~ismember(result.selectedBeatMask(:),[0 1])) || ...
            ~any(result.selectedBeatMask(:)) || ~istable(result.perBeat)
        error('APND2:InvalidProject', ...
            'Retained result %d is incomplete and cannot be recombined.', k);
    end
end

bundle = struct();
bundle.projectPath = projectPath;
bundle.analysisMode=expectedAnalysisMode;
bundle.software=struct();
if isfield(project,'software'),bundle.software=project.software;end
bundle.results = project.results;
bundle.finalIndices = indices;
bundle.finalResults = finalResults;
bundle.groupLabels = string(project.grouping.labels(:));
if isComplete
    bundle.initialResults=project.initialResults;
    bundle.viewerSnapshot=snapshot;
    bundle.files=snapshot.files;bundle.errors=snapshot.errors;
elseif expectedAnalysisMode == "calcium"
    bundle.initialResults = cand2_prepare_all_processed_results(project.results);
else
    bundle.initialResults = apnd2_prepare_all_processed_results(project.results);
end
bundle.exportGrouping=project.grouping;
bundle.sourceArchives=strings(0,1);
if isfield(project,'sourceArchives'),bundle.sourceArchives=string(project.sourceArchives(:));end
bundle.setup = project.setup;
if isfield(project, 'groupScreeningReport') && ...
        istable(project.groupScreeningReport)
    bundle.groupScreeningReport = project.groupScreeningReport;
    if expectedAnalysisMode=="calcium"
        bundle.groupScreeningReport=cand2_complete_filter_report(bundle.groupScreeningReport);
    end
else
    bundle.groupScreeningReport = table();
end
end
