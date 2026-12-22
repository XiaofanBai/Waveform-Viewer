function snapshot = nd2_validate_viewer_snapshot(snapshot, expectedMode)
%ND2_VALIDATE_VIEWER_SNAPSHOT Validate saved data without opening any ND2 file.
required = {'analysisMode','rootDirectory','files','results','errors', ...
    'analysisSetup','initialSnapshot','groupScreeningReport','currentIndex', ...
    'needsScreening','lastOutputDirectory'};
if ~isstruct(snapshot) || ~isscalar(snapshot) || ~all(isfield(snapshot,required))
    error('ND2:InvalidViewerSession','This file does not contain a complete viewer session.');
end
optional={'exportGrouping','exportOptions','sourceArchives','sourceProjects'};
snapshot = rmfield(snapshot,setdiff(fieldnames(snapshot),[required optional]));
mode = string(snapshot.analysisMode);
if ~isscalar(mode) || ~ismember(mode,["ap","calcium"]) || mode~=string(expectedMode)
    error('ND2:IncompatibleViewerSession','Open this session in the matching AP or Ca viewer.');
end
if ~iscell(snapshot.files) || ~iscell(snapshot.results) || ~iscell(snapshot.errors) || ...
        numel(snapshot.results)~=numel(snapshot.files) || ...
        numel(snapshot.errors)~=numel(snapshot.files) || ...
        ~iscell(snapshot.initialSnapshot) || ...
        (~isempty(snapshot.initialSnapshot) && numel(snapshot.initialSnapshot)~=numel(snapshot.files)) || ...
        ~istable(snapshot.groupScreeningReport) || ...
        ~isstruct(snapshot.analysisSetup) || ~isscalar(snapshot.analysisSetup) || ...
        ~all(isfield(snapshot.analysisSetup,{'extraction','retention','policy','grouping'}))
    error('ND2:InvalidViewerSession','The saved file list, settings or result entries are damaged.');
end
for field = {'rootDirectory','lastOutputDirectory'}
    value=string(snapshot.(field{1}));
    if ~isscalar(value) || ismissing(value)
        error('ND2:InvalidViewerSession','A saved folder path is invalid.');
    end
    snapshot.(field{1})=char(value);
end
if ~isfield(snapshot.analysisSetup.extraction,'AnalysisMode') || ...
        ~strcmpi(string(snapshot.analysisSetup.extraction.AnalysisMode),mode)
    error('ND2:IncompatibleViewerSession','The saved extraction settings use a different analysis mode.');
end
snapshot.files = snapshot.files(:)';
snapshot.results = snapshot.results(:)';
if strcmpi(snapshot.analysisMode,'calcium')
    snapshot.results=cellfun(@wv_ca_attach,snapshot.results,'UniformOutput',false);
    if isfield(snapshot,'initialSnapshot') && iscell(snapshot.initialSnapshot)
        snapshot.initialSnapshot=cellfun(@wv_ca_attach,snapshot.initialSnapshot,'UniformOutput',false);
    end
end
snapshot.errors = snapshot.errors(:)';
if ~isempty(snapshot.initialSnapshot)
    snapshot.initialSnapshot = snapshot.initialSnapshot(:)';
end
paths = string(snapshot.files);
if any(ismissing(paths) | strlength(paths)==0) || ...
        numel(unique(lower(paths)))~=numel(paths)
    error('ND2:InvalidViewerSession','The saved ND2 paths are empty or duplicated.');
end
for index = 1:numel(snapshot.results)
    result = snapshot.results{index};
    if isempty(result),continue;end
    if ~isstruct(result) || ~isscalar(result) || ...
            ~all(isfield(result,{'filePath','baseName','preview','roiMask', ...
            'info','time','beatMatrix','perBeat','summary'})) || ...
            ~strcmpi(string(result.filePath),paths(index))
        error('ND2:InvalidViewerSession','A recording is missing its stored viewer data or path.');
    end
end
if ~isnumeric(snapshot.currentIndex) || ~isscalar(snapshot.currentIndex) || ...
        ~isfinite(snapshot.currentIndex) || snapshot.currentIndex~=fix(snapshot.currentIndex) || ...
        snapshot.currentIndex<0 || snapshot.currentIndex>numel(snapshot.files) || ...
        (~isempty(snapshot.files) && snapshot.currentIndex==0) || ...
        ~isscalar(snapshot.needsScreening) || ...
        ~ismember(snapshot.needsScreening,[false true])
    error('ND2:InvalidViewerSession','The saved viewer position or screening status is invalid.');
end
end
