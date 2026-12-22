function r=wv_ca_attach(r)
% Add CK1 diagnostics to existing Ca data without changing the source beats.
if isempty(r) || ~isstruct(r) || ~isscalar(r) || ~all(isfield(r,{'time','corrected','minimumIndices', ...
        'peakIndices','perBeat','summary','beatMatrix'})) || ~istable(r.perBeat) || ...
        ismember('TauStatus',r.perBeat.Properties.VariableNames) || ...
        height(r.perBeat)~=numel(r.peakIndices) || numel(r.corrected)~=numel(r.time) || ...
        ~isvector(r.corrected) || ~isvector(r.time) || ...
        (isfield(r,'metricDefinitions') && ~isstruct(r.metricDefinitions))
    return
end
extras=wv_ca_kinetics(r.time,r.corrected,r.minimumIndices,r.peakIndices);
r.perBeat=[r.perBeat extras];
r.metricDefinitions.ExperimentalCK1=['Interpolated CaTD30/50/75 from last 5% rise and 10-90% rise (ms). ' ...
    'Tau (ms): free offset single exponential on native 90-10% decay samples, n >= 8, R2 >= 0.90. ' ...
    'Review repeated crossings and fit residuals. No screening changes.'];
if isfield(r,'allDetectedSummary')
    r.allDetectedSummary=wv_ca_means(r.allDetectedSummary,r.perBeat,1:height(extras));
end
valid=all(isfinite(r.beatMatrix),1);
if isfield(r,'selectedBeatMask') && numel(r.selectedBeatMask)==numel(valid)
    valid=valid & logical(r.selectedBeatMask(:)');
end
idx=find(valid);
if isfield(r,'alignmentBeatIndices') && numel(r.alignmentBeatIndices)==numel(valid)
    idx=r.alignmentBeatIndices(valid);
end
r.summary=wv_ca_means(r.summary,r.perBeat,unique(idx));
end
