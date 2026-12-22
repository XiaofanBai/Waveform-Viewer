function data = apnd2_v1_adapter(time, corrected, background)
%APND2_V1_ADAPTER Map the self-contained lab v1 recipe into viewer structures.
m=apnd2_measure_v1(time,corrected);b=m.beats;n=numel(b);
col=@(field)reshape([b.(field)],[],1);
peakIndex=col('peak_idx');onsetIndex=col('foot_idx');
localBaselineIndex=col('baseline_idx');
f0=NaN;if n>0,f0=background(localBaselineIndex(1));end
apd=reshape([b.apd],4,n)';
widthMs=nan(n,1);widthFrames=nan(n,1);
if n>1
    widthMs(1:end-1)=diff(col('foot_t'))*1000;
    widthFrames(1:end-1)=diff(onsetIndex);
end
amplitude=col('amp');derivative=col('dvdt');
perBeat=table((1:n)',peakIndex,col('peak_t'),amplitude,amplitude/f0, ...
    col('foot_t'),apd(:,1),apd(:,2),apd(:,3),apd(:,4),col('upd_ms'), ...
    derivative/f0,widthFrames,widthMs,col('peak_time_ms'),onsetIndex,derivative, ...
    localBaselineIndex,col('baseline_v'),col('peak_v'),col('win_i0'),col('win_i1'), ...
    'VariableNames',{'Beat','PeakIndex','PeakTime_s','Amplitude_RFU', ...
    'Amplitude_dFF','OnsetTime_s','APD30_ms','APD50_ms','APD80_ms','APD90_ms', ...
    'Upstroke10_90_ms','Max_dFFdt_per_s','TotalWidth_frames','TotalWidth_ms', ...
    'PeakTime_ms','OnsetIndex','Max_dFdt_RFU_per_s','LocalBaselineIndex', ...
    'LocalBaseline_RFU','PeakValue_RFU','WindowStartIndex','WindowEndIndex'});
perBeat.Upstroke_ms=perBeat.Upstroke10_90_ms; % Accurate alias; old field kept for consumers.
summary=struct('beatsDetected',n,'beatRate_bpm',NaN,'f0_RFU',f0, ...
    'amplitude_RFU',finiteMean(amplitude),'amplitude_dFF_percent',NaN, ...
    'deltaF_F0',NaN,'APD30_ms',finiteMean(apd(:,1)),'APD50_ms',finiteMean(apd(:,2)), ...
    'APD80_ms',finiteMean(apd(:,3)),'APD90_ms',finiteMean(apd(:,4)), ...
    'upstroke10_90_ms',finiteMean(col('upd_ms')), ...
    'max_dFdt_RFU_per_s',finiteMean(derivative),'max_dFFdt_per_s',finiteMean(derivative/f0), ...
    'totalWidth_frames',finiteMean(widthFrames),'totalWidth_ms',finiteMean(widthMs), ...
    'peakTime_ms',finiteMean(col('peak_time_ms')), ...
    'signalRange_RFU',max(m.yd)-min(m.yd));
if n>=2,summary.beatRate_bpm=60/mean(diff(col('peak_t')));end
if isfinite(f0)&&f0~=0
    summary.deltaF_F0=summary.amplitude_RFU/f0;
    summary.amplitude_dFF_percent=100*summary.deltaF_F0;
end
status='insufficient_beats';
if n>=3 && isfinite(summary.APD80_ms),status='ok';end
if n==0
    beatTime=zeros(0,1);matrix=zeros(0,0);unscaled=matrix;
else
    starts=col('win_t0')-col('foot_t');ends=col('win_t1')-col('foot_t');
    beatTime=linspace(min(starts),max(ends),1001)';
    matrix=nan(1001,n);unscaled=matrix;
    for k=1:n
        indices=b(k).win_i0:b(k).win_i1;
        localTime=time(indices)-b(k).foot_t;
        localValues=m.yd(indices)';
        values=interp1(localTime,localValues,beatTime,'linear',NaN);
        values(beatTime<localTime(1))=localValues(1);
        values(beatTime>localTime(end))=localValues(end);
        unscaled(:,k)=values-b(k).baseline_v;
        matrix(:,k)=unscaled(:,k)/b(k).amp;
    end
end
data=struct('measurement',m,'perBeat',perBeat,'summary',summary,'f0',f0, ...
    'peakIndices',peakIndex,'minimumIndices',localBaselineIndex, ...
    'beatTime',beatTime,'beatMatrix',matrix,'beatMatrixUnnormalized',unscaled, ...
    'alignmentReferenceTimes',col('foot_t'),'alignmentBeatIndices',(1:n)', ...
    'measurementStatus',status);
end

function value=finiteMean(values)
values=values(isfinite(values));value=NaN;
if ~isempty(values),value=mean(values);end
end
