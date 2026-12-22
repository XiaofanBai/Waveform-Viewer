function info = nd2_require_signal_processing(analysisType)
%ND2_REQUIRE_SIGNAL_PROCESSING Fail clearly instead of changing algorithms.

arguments
    analysisType (1, 1) string = "AP"
end

required = ["findpeaks", "medfilt1", "interp", "butter", "filter"];
if lower(analysisType) == "calcium"
    required = [required, "lowpass", "filtfilt"];
end
available = arrayfun(@(name) exist(char(name), 'file') ~= 0 || ...
    exist(char(name), 'builtin') ~= 0, required);
missing = required(~available);
if ~isempty(missing)
    error('APND2:MissingSignalProcessingToolbox', ...
        ['%s analysis requires MATLAB Signal Processing Toolbox so the ' ...
        'legacy filtering and derivative calculations are identical on ' ...
        'every computer. Missing function(s): %s.'], ...
        char(analysisType), char(strjoin(missing, ', ')));
end

toolbox = ver('signal');
if isempty(toolbox)
    version = "available (version not reported)";
else
    version = string(toolbox(1).Version);
end
info = struct( ...
    'toolbox', "MATLAB Signal Processing Toolbox", ...
    'version', version, ...
    'validatedFunctions', strjoin(required, ', '));
end
