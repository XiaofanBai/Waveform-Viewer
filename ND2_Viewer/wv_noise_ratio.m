function ratio=wv_noise_ratio(result,amplitude)
%WV_NOISE_RATIO Whole-recording filter residual SD / reported mean amplitude.
ratio=NaN;
if ~isscalar(amplitude) || ~isfinite(amplitude) || amplitude<=0 || ...
        ~all(isfield(result,{'raw','smoothed'})) || numel(result.raw)~=numel(result.smoothed)
    return
end
residual=double(result.raw(:))-double(result.smoothed(:));
residual=residual(isfinite(residual));
if numel(residual)<2,return;end
value=std(residual,0)/amplitude;
if isfinite(value),ratio=value;end
end
