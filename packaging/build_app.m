function output=build_app()
%BUILD_APP Package the staged application for installation in MATLAB.
root=fileparts(fileparts(mfilename('fullpath')));
if ~isfile(fullfile(root,'SHA256SUMS.txt'))
    error('WV:NotStaged','Run stage_release.py first and build in the clean staging directory.');
end
output=fullfile(fileparts(root),'Waveform_Viewer_1.0.0.mltbx');
if isfile(output),error('WV:Exists','Choose a fresh staging directory.');end
opts=matlab.addons.toolbox.ToolboxOptions(root,'10c03ed6-ee76-4b93-bb52-33d6168e21f3');
originalPath=path;
restorePath=onCleanup(@()path(originalPath));
addpath(fullfile(root,'ND2_Viewer'),'-begin');
info=wv_version();
opts.ToolboxName=info.name;
opts.ToolboxVersion=info.version;
opts.AuthorName=info.developer;
opts.AuthorCompany='Silva Lab, Washington University in St. Louis';
opts.AuthorEmail='';
opts.Summary=['Review optical cardiac action potentials and calcium transients. ' info.license '.'];
if isprop(opts,'UseLicenseBSD'),opts.UseLicenseBSD=false;end
opts.ToolboxMatlabPath={root,fullfile(root,'ND2_Viewer')};
opts.AppGalleryFiles={fullfile(root,'start_Waveform_viewer.m')};
opts.OutputFile=output;
matlab.addons.toolbox.packageToolbox(opts);
end
