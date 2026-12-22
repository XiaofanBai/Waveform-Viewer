function flags = nd2_cycle_selection_flags(methods, analysisMode)
%ND2_CYCLE_SELECTION_FLAGS Validate and migrate AP/Ca cycle-method choices.
% Eight current flags: correlation, MSE/IQR, pre-upstroke, tail, roughness,
% then APD30/50/80 (AP) or Decay30/50/75 (Ca). All methods default to off.
% Legacy AP had nine flags ending in APD30/50/70/90. Preserve the first
% seven choices, discard APD70/APD90, and leave the new APD80 method off.
flags = false(1, 8);
if nargin < 1 || isempty(methods), return; end
if nargin < 2 || isempty(analysisMode), analysisMode = "ap"; end
if ~(ischar(analysisMode) || isstring(analysisMode)), return; end
analysisMode = lower(string(analysisMode));
if ~isscalar(analysisMode) || ~ismember(analysisMode, ["ap", "calcium"])
    return
end
if ~(isnumeric(methods) || islogical(methods)) || ~isvector(methods) || ...
        ~isreal(methods) || any(~isfinite(methods(:))) || ...
        any(methods(:) ~= 0 & methods(:) ~= 1)
    return
end
if numel(methods) == 8
    flags = logical(methods(:)');
elseif analysisMode == "ap" && numel(methods) == 9
    flags(1:7) = logical(methods(1:7));
end
end
