function [duration, landmarks] = apnd2_duration_landmarks(cycle, timeMs, percentage)
%APND2_DURATION_LANDMARKS Lab v1 measurement of a displayed aligned waveform.
% Original per-beat measurements take priority for individual screening.
duration=NaN;
landmarks=struct('onsetTime_ms',NaN,'finishTime_ms',NaN, ...
    'onsetValue',NaN,'finishValue',NaN,'threshold',NaN);
cycle=cycle(:);timeMs=timeMs(:);
n=numel(cycle);
if n<3 || n~=numel(timeMs) || any(~isfinite(cycle)),return;end
dt=median(diff(timeMs));if ~isfinite(dt)||dt<=0,return;end
candidates=find(timeMs>=0 & timeMs<=250);
if isempty(candidates),[~,peakIndex]=max(cycle);else
    [~,local]=max(cycle(candidates));peakIndex=candidates(local);
end
left=max(1,peakIndex-evenRound(250/dt));
right=min(n,peakIndex+evenRound(850/dt));
derivative=diff(cycle(left:right));
upEnd=min(peakIndex-left+evenRound(20/dt),numel(derivative));
if upEnd<1,return;end
[~,localFoot]=max(derivative(1:upEnd));foot=left+localFoot-1;
baselineStart=find(timeMs>=timeMs(foot)-100,1,'first');
baselineStart=max(left,min(baselineStart,foot));
baseline=min(cycle(baselineStart:foot));amplitude=cycle(peakIndex)-baseline;
if peakIndex<foot || ~isfinite(amplitude)||amplitude<=0,return;end
level=cycle(peakIndex)-percentage/100*amplitude;
values=cycle(peakIndex:right);
cross=find(values(1:end-1)>=level & values(2:end)<=level,1,'first');
if isempty(cross),return;end
index=peakIndex+cross-1;delta=cycle(index)-cycle(index+1);fraction=0;
if delta~=0,fraction=(cycle(index)-level)/delta;end
finish=timeMs(index)+fraction*(timeMs(index+1)-timeMs(index));
if finish<timeMs(foot),return;end
duration=finish-timeMs(foot);
landmarks=struct('onsetTime_ms',timeMs(foot),'finishTime_ms',finish, ...
    'onsetValue',cycle(foot),'finishValue',level,'threshold',level);
end

function value=evenRound(value)
tie=abs(value-fix(value))==0.5;rounded=round(value);
if tie,rounded=2*round(value/2);end
value=rounded;
end
