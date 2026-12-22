function fig = AP_ND2_Viewer(varargin)
%AP_ND2_VIEWER Backward-compatible entry point for the ND2 viewer.
% The welcome page uses ND2_Viewer for both signal types.
fig = ND2_Viewer(varargin{:});
if nargout == 0
    clear fig
end
end
