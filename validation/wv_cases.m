function cases=wv_cases()
%WV_CASES Fixed factorial validation design. Noise is a fraction of amplitude.
[mode,fs,noise,drift,shape]=ndgrid(1:2,[100 200 500],[0 .01 .05],[0 -80],1:2);
modes=["ap";"calcium"];
shapes=["short";"long"];
cases=table(modes(mode(:)),fs(:),noise(:),drift(:),shapes(shape(:)), ...
    2026000+(1:numel(mode))','VariableNames', ...
    {'Mode','Rate_Hz','NoiseFraction','Drift_RFU','Shape','Seed'});
end
