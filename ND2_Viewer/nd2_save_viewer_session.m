function sessionPath = nd2_save_viewer_session(sessionPath, snapshot)
%ND2_SAVE_VIEWER_SESSION Store the complete data behind the recording browser.
% No figures, UI handles, function callbacks or original image stacks are saved.
arguments
    sessionPath (1,1) string
    snapshot struct
end
snapshot = nd2_validate_viewer_snapshot(snapshot,string(snapshot.analysisMode));
viewerSession = struct('software',wv_environment(),'format','ND2_VIEWER_SESSION','formatVersion',1, ...
    'createdAt',char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')), ...
    'snapshot',snapshot);
sessionPath=wv_mat_path(sessionPath);
parent = fileparts(char(sessionPath));
if ~isfolder(parent),mkdir(parent);end
% Complete the new file before replacing an existing saved session.
temporaryPath = [tempname(parent) '.mat'];
cleanup = onCleanup(@()removeTemporary(temporaryPath));
save(temporaryPath,'viewerSession','-v7.3');
[ok,message] = movefile(temporaryPath,char(sessionPath),'f');
if ~ok,error('ND2:SessionSaveFailed','Could not finish saving the session: %s',message);end
clear cleanup
end

function removeTemporary(path)
if isfile(path),delete(path);end
end
