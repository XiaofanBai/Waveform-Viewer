function ready = wv_ensure_reader()
%WV_ENSURE_READER Verify the ND2 reader before startup or batch processing.
% SPDX-License-Identifier: GPL-2.0-or-later
ready = false;
here = fileparts(mfilename('fullpath'));
root = fileparts(here);
if ~strcmp(which('setup_bioformats'),fullfile(root,'setup_bioformats.m'))
    addpath(root,'-begin');
end
managed = fullfile(prefdir,'WaveformViewer','BioFormats-8.5.0','bfmatlab');
bundled = fullfile(here,'third_party','bfmatlab');
external = fileparts(which('bfGetReader'));
try
    if isfolder(managed)
        setup_bioformats([],managed);
    elseif isfile(fullfile(bundled,'bfGetReader.m'))
        setup_bioformats([],bundled);
    else
        if ~isempty(external)
            try
                setup_bioformats([],external);
                ready = true;
                return
            catch problem
                if ~ismember(problem.identifier,{'WV:MissingReaderFile','WV:ReaderIntegrity'})
                    rethrow(problem);
                end
            end
        end
        choice = questdlg(sprintf(['Bio-Formats 8.5.0 is required to read ND2 recordings.\n\n' ...
            'Install now downloads the official reader from OME (about 50 MB), verifies it and installs it for this MATLAB user.\n\n' ...
            'For offline setup, select the original bfmatlab.zip. Choose Later to review saved projects without installing.']), ...
            'Waveform Viewer | ND2 reader','Install now','Use local ZIP...','Later','Later');
        switch choice
            case 'Install now'
                args = {};
            case 'Use local ZIP...'
                [file,folder] = uigetfile('*.zip','Select OME Bio-Formats 8.5.0 bfmatlab.zip');
                if isequal(file,0), return; end
                args = {fullfile(folder,file)};
            otherwise
                return
        end
        h = msgbox('Installing and verifying Bio-Formats 8.5.0. Please wait...', ...
            'Waveform Viewer | Installing reader','modal');
        cleanup = onCleanup(@()closeProgress(h));
        drawnow;
        setup_bioformats(args{:});
    end
    ready = true;
catch problem
    if exist('cleanup','var'), clear cleanup; end
    hError = errordlg(sprintf(['Bio-Formats is unavailable.\n\n%s\n\n' ...
        'You can still open saved projects. Retry before processing ND2 files. ' ...
        'For offline setup, use the original OME 8.5.0 bfmatlab.zip.'],problem.message), ...
        'Waveform Viewer | Reader setup','modal');
    uiwait(hError);
end
end

function closeProgress(h)
if isgraphics(h), delete(h); end
end
