function result=check_installation()
%CHECK_INSTALLATION Exercise the active distribution without experimental data.
% Run from the source root or from the installed toolbox's packaging folder.
root=fileparts(fileparts(mfilename('fullpath')));
original=path;
restore=onCleanup(@()path(original));
launcher=which('start_Waveform_viewer');
assert(strcmp(launcher,fullfile(root,'start_Waveform_viewer.m')), ...
    'WV:WrongLauncher','Select just one source tree or installed toolbox on the MATLAB path.');
assert(usejava('jvm'),'WV:MissingJVM','Start MATLAB with the JVM enabled.');
addpath(fullfile(root,'ND2_Viewer'),fullfile(root,'examples'),fullfile(root,'validation'));
assert(strcmp(which('wv_version'),fullfile(root,'ND2_Viewer','wv_version.m')), ...
    'WV:WrongViewer','Another viewer is active.');
result=wv_environment();
assert(~isempty(result.signal) && ~isempty(result.image),'WV:MissingDependency', ...
    'Install Signal Processing Toolbox and Image Processing Toolbox.');
result.synthetic=true;
for mode=["ap","calcium"]
    folder=string(tempname);
    project=wv_demo(mode,false,folder);
    session=nd2_load_viewer_session(project,mode);
    assert(numel(session.results)==4 && all(cellfun(@(r)~isempty(r.perBeat),session.results)), ...
        'WV:DemoFailed','Check the synthetic recording and project round trip.');
    wv_analysis_report(folder,session,1:4,session.exportGrouping.labels,0);
    redacted=fullfile(folder,'Redacted');
    summary=jsondecode(fileread(fullfile(redacted,'Analysis_Summary.json')));
    assert(summary.redacted && summary.counts.retained==4 && ...
        isfile(fullfile(redacted,'Analysis_Summary.pdf')) && ...
        isfile(fullfile(redacted,'Processing_Summary.txt')), ...
        'WV:ReportFailed','Check the report outputs.');
    result.(char(mode))=true;
end
fprintf('PASS | %s | MATLAB %s | AP and Ca synthetic projects and reports\n', ...
    result.platform,result.matlab);
end
