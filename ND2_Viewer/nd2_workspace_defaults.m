function setup = nd2_workspace_defaults(analysisMode)
%ND2_WORKSPACE_DEFAULTS Common defaults with mode-specific AP/Ca values.
if nargin < 1
    analysisMode = "ap";
end
analysisMode = lower(string(analysisMode));
if ~ismember(analysisMode,["ap","calcium"])
    error('ND2:BadAnalysisMode','Analysis mode must be ap or calcium.');
end
setup.extraction = struct('AnalysisMode', 'ap', 'ROIMode', 'full', ...
    'Polarity', 'positive', 'NormalizeFullTrace', false, ...
    'MedianWindowFrames', 5, 'Series', 1, ...
    'Channel', 1, 'ZPlane', 1, 'ROIFraction', 0.20, 'ROISampleFrames', 80, ...
    'TrimEdgeFrames', 20, 'SpatialMedianDimension', 3, ...
    'SpatialGaussianDimension', 3, 'SpatialGaussianSigma', 0.5, ...
    'SpatialGaussianPasses', 2, 'BaselineOrder', 2, 'BaselineThreshold', 0.01, ...
    'BaselineMethod', 'atq', 'OnsetPercent', 20, 'LowpassCutoffHz', 100, ...
    'LowpassPaddingFrames', 50);
setup.retention = struct('limitMode', 'maximum', 'maximumPerRecording', 5, ...
    'outputMode', 'per_file_mean');
setup.policy = struct('exportIndividualResults', false, 'nd2ExportScope', "all_processed");
setup.policy.individualOutputs = nd2_individual_export_options();
setup.grouping = struct('filePaths', strings(0,1), ...
    'groupNumbers', zeros(0,1), 'groupNames', "Group 1", ...
    'parentGroups', 0, ...
    'manualOverrides', false(0,1), 'matchModes', "any", ...
    'matchKeywords', "", 'excludeKeywords', "");
% AP starts with all eight methods selected; Ca retains unchecked defaults.
% Saved explicit choices are preserved by the workspace.
setup.cycleSelectionMethods = nd2_cycle_selection_flags([],analysisMode);
if analysisMode=="ap",setup.cycleSelectionMethods=true(1,8);end
setup.targetBPM = NaN;
setup.skipPreliminaryFilters = false;
setup.bpmTolerance = NaN;
setup.maximumAPDRelativeStd = nan(1,4);
if analysisMode == "calcium"
    setup.extraction.AnalysisMode = 'calcium';
    setup.extraction.TrimEdgeFrames = 0;
    setup.extraction.OnsetPercent = 5;
    setup.extraction.CalciumAlignment = 'amp5';
    setup.calciumOutputScale = 'normalized';
    setup.maximumCycleSD = NaN;
    setup.maximumDecayRelativeStd = nan(1,2);
end
end
