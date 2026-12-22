function reference=wv_reference()
%WV_REFERENCE Capture comparable numeric outputs using the active source tree.
design=wv_cases();
reference=cell(height(design),1);
for k=1:height(design)
    c=design(k,:);
    [t,y]=wv_synthetic(c.Mode,c.Rate_Hz,c.NoiseFraction,c.Drift_RFU,c.Shape,c.Seed);
    if c.Mode=="ap",r=apnd2_analyze_trace(t,y);else,r=cand2_analyze_trace(t,y);end
    reference{k}=struct('perBeat',r.perBeat,'summary',r.summary, ...
        'time',r.time,'filtered',r.smoothed,'baseline',r.baseline, ...
        'corrected',r.corrected,'dff',r.dff,'normalized',r.normalized, ...
        'peakIndices',r.peakIndices,'beatTime',r.beatTime,'matrix',r.beatMatrix, ...
        'unscaled',r.beatMatrixUnnormalized,'referenceTimes',r.alignmentReferenceTimes);
end
end
