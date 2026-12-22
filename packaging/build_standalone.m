function result=build_standalone()
%BUILD_STANDALONE Experimental build for an authorized MATLAB Compiler host.
root=fileparts(fileparts(mfilename('fullpath')));
if ~isfile(fullfile(root,'SHA256SUMS.txt'))
    error('WV:NotStaged','Build from a new staging directory.');
end
if isfile(fullfile(root,'ND2_Viewer','third_party','bfmatlab','bioformats_package.jar')) == false
    error('WV:ExternalReader','The GitHub edition excludes the standalone reader. See packaging/README.md.');
end
if isempty(which('compiler.build.standaloneApplication'))
    error('WV:CompilerRequired','Install and license MATLAB Compiler on the build host.');
end
work=pwd;
original=path;
restore=onCleanup(@()restoreBuild(work,original));
cd(root);
addpath(root,fullfile(root,'ND2_Viewer'),fullfile(root,'ND2_Viewer','third_party','bfmatlab'));
output=fullfile(fileparts(root),'WaveformViewer_runtime_build');
if isfolder(output),error('WV:Exists','Choose a fresh staging directory.');end
assets={fullfile('ND2_Viewer','wv_welcome.html'),fullfile('ND2_Viewer','silva_lab.png'), ...
    'DATA_DICTIONARY.md',fullfile('docs','guide-groups.png'), ...
    fullfile('docs','guide-screening.png'),fullfile('docs','guide-export.png'), ...
    'USER_GUIDE.md','LICENSE.md','COPYING.txt','CITATION.cff','THIRD_PARTY_NOTICES.md', ...
    fullfile('ND2_Viewer','third_party','bfmatlab','bioformats_package.jar'), ...
    fullfile('ND2_Viewer','third_party','bfmatlab','LICENSE.txt')};
result=compiler.build.standaloneApplication('start_Waveform_viewer.m', ...
    'ExecutableName','WaveformViewer','AdditionalFiles',assets,'OutputDir',output);
end

function restoreBuild(work,original)
cd(work);
path(original);
end
