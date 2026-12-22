function [cleanCycles, keepMask, audit] = cand2_select_cycles(cycles, timeMs, label, options)
%CAND2_SELECT_CYCLES Optional Ca-transient screening; methods default to off.

if nargin < 3
    label = '';
end
if nargin < 4
    options = struct();
end
profile = struct( ...
    'MetricsFunction', @cand2_cycle_metrics, ...
    'DurationPrefix', 'Decay', ...
    'DurationPercentages', [30 50 75]);
if isfield(options, 'EnabledMethods')
    profile.EnabledMethods = options.EnabledMethods;
end
[cleanCycles, keepMask, audit] = ...
    nd2_select_cycles(cycles, timeMs, label, profile);
end
