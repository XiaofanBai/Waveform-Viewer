function data=apnd2_screening_measurements(results,sourceResult,sourceCycle)
%APND2_SCREENING_MEASUREMENTS Original v1 APDs, not resampled approximations.
n=numel(sourceResult);data=table();
for percentage=[30 50 80 90]
    prefix=sprintf('APD%d',percentage);
    duration=nan(n,1);onset=duration;finish=duration;onsetValue=duration;level=duration;
    for row=1:n
        r=results{sourceResult(row)};cycle=sourceCycle(row);
        beat=r.alignmentBeatIndices(cycle);p=r.perBeat(beat,:);
        duration(row)=p.([prefix '_ms']);
        onset(row)=1000*(p.OnsetTime_s-r.alignmentReferenceTimes(cycle));
        finish(row)=onset(row)+duration(row);
        onsetValue(row)=(r.corrected(p.OnsetIndex)-p.LocalBaseline_RFU)/p.Amplitude_RFU;
        level(row)=1-percentage/100;
    end
    data.([prefix '_ms'])=duration;
    data.([prefix '_OnsetTime_ms'])=onset;
    data.([prefix '_FinishTime_ms'])=finish;
    data.([prefix '_OnsetValue'])=onsetValue;
    data.([prefix '_Threshold'])=level;
end
end
