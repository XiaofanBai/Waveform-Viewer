function notes=wv_qc(r)
%WV_QC Advisory checks only. Never change inclusion, measurements or masks.
flags=strings(1,0);
if isfield(r,'timingAudit') && r.timingAudit.irregularCount>0
    d=r.timingAudit;
    flags(end+1)=sprintf(['Irregular Ca timing (%d/%d intervals, max deviation %.3g%%). ' ...
        'Durations use a uniform grid'],d.irregularCount,d.intervalCount,d.maxDeviationPercent);
end
if isfield(r,'peakAudit')
    d=r.peakAudit;
    counts=[numel(d.distanceRejected),numel(d.startRejected),numel(d.endRejected)];
    if any(counts)
        flags(end+1)=sprintf(['AP candidate peaks excluded: %d spacing (<550 ms), ' ...
            '%d start guard (100 ms), %d end window (850 ms)'],counts);
    end
end
if isfield(r,'info') && isfield(r.info,'roiDiagnostics')
    d=r.info.roiDiagnostics;
    if d.intensityFallback,flags(end+1)="ROI intensity gate bypassed";end
    if d.rankFallback,flags(end+1)="ROI rank fallback used";end
    if d.largestShare<0.5
        flags(end+1)=sprintf('Fragmented ROI (%d regions)',d.componentCount);
    end
    ratio=d.validFraction/d.targetFraction;
    if ratio<0.5 || ratio>2
        flags(end+1)=sprintf('ROI covers %.1f%% of eligible pixels (target %.1f%%)', ...
            100*d.validFraction,100*d.targetFraction);
    end
end
if isfield(r,'minimumIndices') && ~isempty(r.minimumIndices) && isfield(r,'baseline')
    k=r.minimumIndices(1);
    if ~isfinite(k) || k<=1 || k>=numel(r.baseline) || fix(k)~=k
        flags(end+1)="Check F0 reference at trace boundary";
    elseif isfield(r,'sourceFrameIndices') && numel(r.sourceFrameIndices)>=k && ...
            isfield(r,'repairedSampleIndices') && ismember(r.sourceFrameIndices(k),r.repairedSampleIndices)
        flags(end+1)="F0 reference uses a repaired sample";
    end
end
if isfield(r,'repairedSamples') && r.repairedSamples>0
    flags(end+1)=sprintf('%d repaired fluorescence samples',r.repairedSamples);
end
if isfield(r,'info') && isfield(r.info,'timeSource') && contains(r.info.timeSource,'exposure')
    flags(end+1)="Exposure used as frame interval";
end
if isfield(r,'info') && isfield(r.info,'missingPlaneTimes') && r.info.missingPlaneTimes>0
    flags(end+1)="Incomplete per-frame timestamps";
end
if isfield(r,'measurementStatus') && ~strcmp(r.measurementStatus,'ok')
    flags(end+1)="Check AP beat count and APD80";
end
if isfield(r,'f0_RFU') && (~isfinite(r.f0_RFU) || r.f0_RFU==0)
    flags(end+1)="Undefined fluorescence ratio";
end
if isempty(r.beatMatrix) || ~any(all(isfinite(r.beatMatrix),1))
    flags(end+1)="No finite cycles";
elseif any(~isfinite(r.beatMatrix),'all')
    flags(end+1)="Nonfinite cycle samples";
end
if isfield(r,'perBeat') && istable(r.perBeat)
    names=string(r.perBeat.Properties.VariableNames);
    metrics=names(startsWith(names,["APD","Decay","Upstroke_ms"]));
    for metric=metrics
        if any(~isfinite(r.perBeat.(metric)))
            flags(end+1)="Missing "+metric; %#ok<AGROW>
        end
    end
end
if isfield(r,'analysisType') && strcmpi(r.analysisType,'calcium') && ...
        isfield(r,'minimumIndices') && isfield(r,'corrected') && isfield(r,'peakIndices')
    if isfield(r,'perBeat') && ~isempty(r.perBeat)
        decisions=wv_ca_onset_status(r);
        if any(decisions~="Confirmed")
            flags(end+1)=sprintf('Ca UPD requires review (%d/%d confirmed)', ...
                nnz(decisions=="Confirmed"),numel(decisions));
        end
    end
    crossings=wv_ca_crossings(r);
    repeated=nnz(crossings>1);
    if any(crossings==0)
        flags(end+1)="No bracketed Ca onset crossing for beat(s) "+join(string(find(crossings==0)'),", ");
    end
    if numel(crossings)<2
        flags(end+1)="Ca rate unavailable. Check the peak threshold and flanking troughs";
    end
    if repeated>0
        flags(end+1)=sprintf('Multiple onset crossings in %d beats. Review Ca UPD',repeated);
    end
end
if isfield(r,'cycleScreeningAudit') && istable(r.cycleScreeningAudit)
    a=r.cycleScreeningAudit;
    names=string(a.Properties.VariableNames);
    for metric=names(startsWith(names,["APD","Decay"]) & endsWith(names,"_ms") & ...
            ~contains(names,"Time"))
        if any(~isfinite(a.(metric)))
            flags(end+1)="Check screening "+metric; %#ok<AGROW>
        end
    end
end
notes="No flags";
if ~isempty(flags),notes=join(flags," | ");end
end
