function projectPath = nd2_save_analysis_project(projectPath, results, ...
        finalIndices, grouping, setup, groupScreeningReport, sourceArchives, viewerSnapshot)
%ND2_SAVE_ANALYSIS_PROJECT Preserve screened AP or Ca data for a later export.
% The archive contains derived results, not the original ND2 image stack.

arguments
    projectPath (1,1) string
    results (1,:) cell
    finalIndices (1,:) double
    grouping struct
    setup struct
    groupScreeningReport table = table()
    sourceArchives string = strings(0,1)
    viewerSnapshot struct = struct()
end

finalIndices = double(finalIndices(:)');
if isempty(finalIndices) || any(finalIndices < 1 | ...
        finalIndices > numel(results) | finalIndices ~= fix(finalIndices)) || ...
        numel(unique(finalIndices)) ~= numel(finalIndices)
    error('APND2:InvalidProject', 'The project has invalid final-result indices.');
end
if any(cellfun(@isempty, results(finalIndices))) || ...
        ~isfield(grouping, 'labels') || ...
        numel(grouping.labels) ~= numel(finalIndices)
    error('APND2:InvalidProject', ...
        'The project must contain a group label for each retained ND2 result.');
end

analysisMode = "ap";
if isfield(setup,'extraction') && ...
        isfield(setup.extraction,'AnalysisMode')
    analysisMode = lower(string(setup.extraction.AnalysisMode));
end
if ~ismember(analysisMode,["ap","calcium"])
    error('APND2:InvalidProject','Unsupported analysis mode: %s',analysisMode);
end
project = struct();
if analysisMode == "calcium"
    project.format = 'CAND2_ANALYSIS_PROJECT';
else
    project.format = 'APND2_ANALYSIS_PROJECT';
end
project.software=wv_environment();
project.formatVersion = 1;
% Increment this when AP cycle definitions or aggregation semantics change.
project.algorithmVersion = 1;
if analysisMode=="ap"
    recipes=string(cellfun(@apnd2_measurement_recipe,results(finalIndices),'UniformOutput',false));
    if numel(unique(recipes))>1
        error('APND2:MixedMeasurementRecipe','Do not combine old amp20 and lab v1 AP measurements.');
    end
    if all(recipes=="lab_v1_1_0"),project.algorithmVersion=2;end
end
project.analysisMode = char(analysisMode);
project.createdAt = char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss'));
project.results = results;
project.finalIndices = finalIndices;
project.grouping = grouping;
project.setup = setup;
project.groupScreeningReport = groupScreeningReport;
project.sourceArchives = sourceArchives(:);
if ~isempty(fieldnames(viewerSnapshot))
    viewerSnapshot=nd2_validate_viewer_snapshot(viewerSnapshot,analysisMode);
    if ~isequaln(viewerSnapshot.results,results) || ...
            numel(viewerSnapshot.initialSnapshot)~=numel(results)
        error('ND2:InvalidCompleteProject','Viewer and export populations must describe the same recordings.');
    end
    project.formatVersion=2;
    project.initialResults=viewerSnapshot.initialSnapshot;
    project.viewerState=rmfield(viewerSnapshot,{'results','initialSnapshot'});
end

projectPath=wv_mat_path(projectPath);
parent = fileparts(char(projectPath));
if ~isfolder(parent)
    mkdir(parent);
end
temporaryPath=[tempname(parent) '.mat'];
cleanup=onCleanup(@()removeTemporary(temporaryPath));
save(temporaryPath, 'project', '-v7.3');
[ok,message]=movefile(temporaryPath,char(projectPath),'f');
if ~ok,error('ND2:ProjectSaveFailed','Could not finish saving the project: %s',message);end
clear cleanup
end

function removeTemporary(path)
if isfile(path),delete(path);end
end
