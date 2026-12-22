function fig = start_Waveform_viewer()
%START_WAVEFORM_VIEWER Start an AP or Ca analysis or reopen a saved project.
% SPDX-License-Identifier: GPL-2.0-or-later

rootDir = fileparts(mfilename('fullpath'));
if ~isdeployed,addpath(fullfile(rootDir, 'ND2_Viewer'), '-begin');end
if ~isdeployed, wv_ensure_reader(); end
[choice,fig] = nd2_request_analysis_mode();
% Opening a saved project already returns its viewer. Cancel returns an empty handle.
if ~isempty(choice)
    fig = ND2_Viewer(rootDir, 'AnalysisMode', choice);
end
if isdeployed && isscalar(fig) && isgraphics(fig),waitfor(fig);end
if nargout == 0
    clear fig
end
end
