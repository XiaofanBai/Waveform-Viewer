function [t,raw,truth] = wv_synthetic(mode,fs,noise,drift,shape,seed)
%WV_SYNTHETIC Analytic optical test pulses. Time in seconds, signal in RFU.
arguments
    mode (1,1) string {mustBeMember(mode,["ap","calcium"])}
    fs (1,1) double {mustBeInteger,mustBePositive}
    noise (1,1) double {mustBeFinite,mustBeNonnegative}
    drift (1,1) double {mustBeFinite}
    shape (1,1) string {mustBeMember(shape,["short","long"])}
    seed (1,1) double {mustBeInteger,mustBeNonnegative}
end
t=(0:10*fs)'/fs;
starts=1:8;
pulse=zeros(size(t));
fall=0.24+0.16*(shape=="long");
if mode=="ap"
    rise=0.02;
    holdTime=0.04;
    % The first rising interval has the largest slope.
    truth.names=["APD30","APD50","APD80","APD90","UPD"];
    truth.ms=1000*[rise+holdTime+fall*[.30 .50 .80 .90],rise+holdTime/2];
else
    rise=0.10;
    holdTime=0;
    truth.names=["Decay30","Decay50","Decay75","UPD"];
    truth.ms=1000*[fall*[.30 .50 .75],.95*rise];
end
for start=starts
    u=t-start;
    ramp=max(0,min(1,u/rise));
    if mode=="ap",ramp=1-(1-ramp).^2;end
    pulse=pulse+min(ramp,max(0,1-(u-rise-holdTime)/fall));
end
stream=RandStream('mt19937ar','Seed',seed);
truth.baseline=1000+drift*(t/t(end)).^2;
truth.peakSeconds=starts+rise+holdTime/2;
truth.bpm=60;
raw=truth.baseline+200*(pulse+noise*randn(stream,size(t)));
end
