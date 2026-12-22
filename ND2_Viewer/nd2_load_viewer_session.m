function [snapshot, note] = nd2_load_viewer_session(sessionPath, expectedMode)
%ND2_LOAD_VIEWER_SESSION Restore a viewer session or an existing analysis project.
% All previews and traces come from the MAT file; no ND2 reader is called.
arguments
    sessionPath (1,1) string
    expectedMode (1,1) string = "ap"
end
if ~isfile(sessionPath),error('ND2:MissingViewerSession','Saved analysis not found: %s',sessionPath);end
variables = whos('-file',char(sessionPath));
note = '';
if any(strcmp({variables.name},'viewerSession'))
    stored = load(char(sessionPath),'viewerSession');
    session = stored.viewerSession;
    if ~isstruct(session) || ~isscalar(session) || ...
            ~all(isfield(session,{'format','formatVersion','snapshot'})) || ...
            ~strcmp(string(session.format),'ND2_VIEWER_SESSION') || ...
            ~isequal(session.formatVersion,1)
        error('ND2:InvalidViewerSession','This viewer session format is not supported.');
    end
    snapshot = session.snapshot;
    if expectedMode=="auto" && isstruct(snapshot) && isscalar(snapshot) && isfield(snapshot,'analysisMode')
        expectedMode=string(snapshot.analysisMode);
    end
elseif any(strcmp({variables.name},'project'))
    bundle = nd2_load_analysis_project(sessionPath,expectedMode);
    expectedMode=bundle.analysisMode;
    if isfield(bundle,'viewerSnapshot')
        snapshot=bundle.viewerSnapshot;
        return
    end
    present = find(~cellfun(@isempty,bundle.results));
    results = bundle.results(present);
    paths = cellfun(@(r)char(r.filePath),results,'UniformOutput',false);
    root = fileparts(paths{1});
    setup = bundle.setup;
    previous = struct();
    if isfield(setup,'grouping'),previous=setup.grouping;end
    groups = nd2_reconcile_workspace_groups(paths,root,previous);
    % Final export labels also cover recordings imported from other batches.
    for index = 1:numel(bundle.finalIndices)
        result = bundle.results{bundle.finalIndices(index)};
        row = find(strcmpi(string(result.filePath),string(paths)),1);
        name = bundle.groupLabels(index);
        tree=nd2_group_hierarchy(groups);
        group = find(strcmpi(name,tree.paths),1);
        if isempty(group)
            % Recreate imported branches when only their full export labels
            % were present in the combined project's final grouping.
            parts=split(name," / ");parent=0;
            for part=1:numel(parts)
                group=find(groups.parentGroups==parent & ...
                    strcmpi(groups.groupNames,parts(part)),1);
                if isempty(group)
                    group=numel(groups.groupNames)+1;
                    groups.groupNames(group,1)=parts(part);
                    groups.parentGroups(group,1)=parent;
                end
                parent=group;
            end
        end
        groups.groupNumbers(row)=group;
    end
    setup.grouping = nd2_reconcile_workspace_groups(paths,root,groups);
    snapshot = struct('analysisMode',char(expectedMode),'rootDirectory',root, ...
        'files',{paths},'results',{results},'errors',{cell(size(paths))}, ...
        'analysisSetup',setup,'initialSnapshot',{bundle.initialResults(present)}, ...
        'groupScreeningReport',bundle.groupScreeningReport,'currentIndex',1, ...
        'needsScreening',false,'lastOutputDirectory',fileparts(char(sessionPath)));
    snapshot.exportGrouping=bundle.exportGrouping;
    snapshot.sourceArchives=bundle.sourceArchives;
    note = ['Opened an analysis project. Only stored recordings are available; ' ...
        'the original viewer position and failed-file entries were not saved in this older format.'];
else
    error('ND2:InvalidViewerSession', ...
        'Choose a complete project, analysis project or viewer session saved by Waveform Viewer.');
end
snapshot = nd2_validate_viewer_snapshot(snapshot,expectedMode);
end
