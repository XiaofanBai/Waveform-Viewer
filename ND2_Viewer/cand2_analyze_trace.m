function signal = cand2_analyze_trace(time, rawTrace, options)
%CAND2_ANALYZE_TRACE Quantify a Ca transient using the legacy workflow.
% Legacy calcium methods by Daniel Simmons and David Schuftan.
% BACKCOR adapted from Vincent Mazet. See docs/licenses/BACKCOR.txt.
%
% This implements the default Calcium_time_avg_separate12_3('amp',5,...)
% definitions while returning the same structured data used by the ND2 UI.

arguments
    time (:, 1) double
    rawTrace (:, 1) double
    options struct = struct()
end

options = applyDefaults(options);
dependencyInfo = nd2_require_signal_processing("calcium");
if numel(time) ~= numel(rawTrace) || numel(time) < 3
    error('CAND2:InvalidTrace', ...
        'Time and fluorescence must have the same length and at least 3 points.');
end
if ~isreal(rawTrace) || ~isreal(time)
    error('WV:ComplexTrace','Time and fluorescence must be real vectors.');
end
signal.repairedSamples=nnz(~isfinite(rawTrace));
signal.repairedSampleIndices=find(~isfinite(rawTrace));
signal.acquisitionTime_s=time;
signal.processingOptions=options;
rawTrace = repairMissing(rawTrace);
dt = median(diff(time), 'omitnan');
if any(~isfinite(time)) || any(diff(time)<=0) || ~isfinite(dt) || dt <= 0
    error('CAND2:InvalidTime', 'The acquisition time vector is not increasing.');
end
frameRate = 1 / dt;
% Preserve the original timing recipe. The 1% threshold is advisory only.
intervals = diff(time);
deviation = abs(intervals - dt) / dt;
signal.timingAudit = struct('clock','Uniform grid starting at one median interval', ...
    'medianInterval_ms',dt*1000,'intervalCount',numel(intervals), ...
    'toleranceFraction',0.01,'maxDeviationPercent',100*max(deviation), ...
    'irregularCount',nnz(deviation > 0.01 + 32*eps(max(abs(time)))/dt));

polarity = legacyPolarity(options.Polarity);
rawTrace = polarity .* rawTrace;
preNormalizationRawRFU = rawTrace;
normalizationScaleRFU = 1;
if options.NormalizeFullTrace
    normalizationScaleRFU = max(abs(rawTrace));
    if ~isfinite(normalizationScaleRFU) || normalizationScaleRFU <= eps
        error('CAND2:CannotNormalizeTrace', ...
            'The complete fluorescence trace has no nonzero finite value to normalize.');
    end
    rawTrace = rawTrace ./ normalizationScaleRFU;
end
sourceFrameIndices = (1:numel(rawTrace))';
% The legacy Ca program rebuilt time as (1:p)/frequency and did not trim.
time = (1:numel(rawTrace))' ./ frameRate;
medianFiltered = legacyMedianFilter(rawTrace, options.MedianWindowFrames);
[smoothed, temporalFilterMethod] = legacyLowpass(medianFiltered, frameRate, ...
    options.LowpassCutoffHz, options.LowpassPaddingFrames);
baseline = legacyBackcor(time, smoothed, options.BaselineOrder, ...
    options.BaselineThreshold, options.BaselineMethod);
corrected = smoothed - baseline;

[peakIndices, minimumIndices] = wv_legacy_extrema(corrected);
f0 = NaN;
if ~isempty(minimumIndices)
    f0 = baseline(minimumIndices(1));
end
dff = corrected ./ f0;
signalRange = max(corrected) - min(corrected);
if isfinite(signalRange) && signalRange > eps
    normalized = (corrected - min(corrected)) ./ signalRange;
else
    normalized = zeros(size(corrected));
end

perBeat = quantifyLegacyCalcium(time, corrected, peakIndices, ...
    minimumIndices, frameRate, f0, options.OnsetPercent);
summary = summarizeLegacyCalcium(perBeat, peakIndices, time, ...
    frameRate, f0, signalRange, options.NormalizeFullTrace);
[beatTime, beatMatrix, beatMatrixUnnormalized, alignmentReferenceTimes, ...
    alignmentBeatIndices] = makeLegacyCycles(time, corrected, peakIndices, ...
    minimumIndices, frameRate, options.OnsetPercent, options.CalciumAlignment);
if isempty(beatMatrix)
    medianBeat = zeros(0, 1);
    robustMean = zeros(0, 1);
    robustSEM = zeros(0, 1);
    robustWeights = zeros(0, 1);
else
    medianBeat = median(beatMatrix, 2, 'omitnan');
    [robustMean, robustSEM, robustWeights] = ...
        nd2_robust_cycle_summary(beatMatrix', 0.20);
end

signal.time = time;
signal.raw = rawTrace;
signal.preNormalizationRawRFU = preNormalizationRawRFU;
signal.traceNormalizationEnabled = options.NormalizeFullTrace;
signal.traceNormalizationScaleRFU = normalizationScaleRFU;
signal.traceNormalizationMethod = ...
    'whole-trace maximum absolute RFU scaling; no offset';
signal.medianFiltered = medianFiltered;
signal.smoothed = smoothed;
signal.baseline = baseline;
signal.corrected = corrected;
signal.dff = dff;
signal.normalized = normalized;
signal.polarity = polarity;
signal.polarityLabel = ternary(polarity > 0, ...
    'positive (legacy default)', 'negative/inverted');
if options.Polarity=="auto",signal.polarityLabel='positive (legacy Auto, no detection)';end
signal.frameIntervalSeconds = 1 / frameRate;
signal.frameRate_Hz = frameRate;
signal.sourceFrameIndices = sourceFrameIndices;
signal.legacyTrimIndex = '1:end (legacy Ca: no edge trim)';
signal.estimatedPeriodSeconds = estimatedPeriod(peakIndices, frameRate);
signal.peakIndices = peakIndices(:);
signal.minimumIndices = minimumIndices(:);
signal.peakTimes = time(peakIndices);
signal.peakValues = corrected(peakIndices);
signal.peakProminence = nan(size(peakIndices(:)));
signal.perBeat = perBeat;
signal.f0_RFU = f0;
signal.deltaF_F0 = summary.deltaF_F0;
signal.allDetectedSummary = summary;
signal.summary = summary;
signal.beatTime = beatTime;
signal.beatMatrix = beatMatrix;
signal.beatMatrixUnnormalized = beatMatrixUnnormalized;
signal.medianBeat = medianBeat;
signal.selectedBeatMask = true(1, size(beatMatrix, 2));
signal.selectedBeatMatrix = beatMatrix;
signal.cycleOutputMode = 'individual';
signal.cycleAggregationMethod = 'retained cycles kept individually';
signal.retainedCycleCount = size(beatMatrix, 2);
signal.outputCurveCount = size(beatMatrix, 2);
signal.robustMean = robustMean;
signal.robustSEM = robustSEM;
signal.robustWeights = robustWeights;
signal.signalProcessingDependency = dependencyInfo;
signal.temporalFilterMethod = temporalFilterMethod;
signal.derivativeMethod = ...
    '5x interpolation + fourth-order 50-Hz Butterworth causal filter';
signal.cycleScreened = false;
signal.cycleScreeningAudit = table();
signal.preFraction = options.OnsetPercent / 100;
signal.alignmentMethod = sprintf('amp%d', round(options.OnsetPercent));
if options.CalciumAlignment == "dvdt_zero"
    signal.alignmentMethod = 'dvdt_zero';
end
[~, alignmentLabel, signal.alignmentDefinition] = cand2_alignment_info(signal);
signal.alignmentReferenceTimes = alignmentReferenceTimes;
signal.alignmentBeatIndices = alignmentBeatIndices;
[signal.groupCycleSD, signal.groupCycleSD_RFU, ...
    signal.groupCycleSDReferenceAmplitude_RFU] = ...
    nd2_group_cycle_sd(beatMatrixUnnormalized);
signal.groupCycleSDPercent = signal.groupCycleSD;
signal.groupCycleSDUnits = '% of median Ca-transient amplitude';
signal.groupCycleSDStage = 'pre-normalization';
signal.groupScreened = false;
signal.groupIncluded = true;
signal.groupExclusionReason = '';
signal.groupFilterTargetBPM = NaN;
signal.groupFilterBPMTolerance = NaN;
signal.groupFilterMaximumCycleSD = NaN;
signal.analysisMethod = ['Legacy Ca measurement | alignment: ' alignmentLabel];
signal.analysisType = 'calcium';
signal.metricDefinitions = struct( ...
    'BPM', '60*frame rate/mean distance between retained Ca peaks', ...
    'CaAmplitude', 'maximum baseline-corrected RFU in each minimum-to-minimum transient', ...
    'F0', 'backcor baseline at the first retained minimum', ...
    'DeltaF_F0', 'rounded mean Ca amplitude divided by F0', ...
    'Decay30', 'peak to first discrete sample at or below 70% amplitude', ...
    'Decay50', 'peak to first discrete sample at or below 50% amplitude', ...
    'Decay75', 'peak to first discrete sample at or below 25% amplitude', ...
    'CycleAlignment', 'upstroke sample nearest amp5 before the retained peak', ...
    'UPD', sprintf('Nearest pre-peak sample to %g%% of local range to peak. Manual onset review required.',options.OnsetPercent), ...
    'AUC', 'Corrected onset-to-Decay75 integral by trapezoids (RFU s)', ...
    'TotalWidth', 'preceding retained minimum to following retained minimum, inclusive (frames)', ...
    'PeakTime', 'discrete duration above 80% Ca amplitude (ms)');
signal.metricDefinitions.CycleAlignment = signal.alignmentDefinition;
signal.metricDefinitions.TotalWidth_ms = 'Elapsed time between consecutive troughs on the uniform clock (ms)';
signal.metricDefinitions.PeakTime_s = 'Detected peak coordinate on the uniform analysis clock (s)';
if options.NormalizeFullTrace
    signal.metricDefinitions.AUC = 'Corrected onset-to-Decay75 integral by trapezoids (normalized units s)';
    signal.metricDefinitions.CaAmplitude = ...
        'maximum baseline-corrected normalized fluorescence in each minimum-to-minimum transient';
    signal.metricDefinitions.F0 = ...
        'backcor baseline in normalized fluorescence units at the first retained minimum';
end
signal = cand2_refresh_selected_summary(signal);
signal = wv_ca_attach(signal);
end

function options = applyDefaults(options)
defaults = struct( ...
    'Polarity', 'positive', ...
    'NormalizeFullTrace', false, ...
    'MedianWindowFrames', 5, ...
    'LowpassCutoffHz', 100, ...
    'LowpassPaddingFrames', 50, ...
    'BaselineOrder', 2, ...
    'BaselineThreshold', 0.01, ...
    'BaselineMethod', 'atq', ...
    'OnsetPercent', 5, ...
    'CalciumAlignment', 'amp5');
names = fieldnames(defaults);
for index = 1:numel(names)
    if ~isfield(options, names{index}) || isempty(options.(names{index}))
        options.(names{index}) = defaults.(names{index});
    end
end
for key={'MedianWindowFrames','BaselineOrder','BaselineThreshold','OnsetPercent', ...
        'LowpassCutoffHz','LowpassPaddingFrames','TrimEdgeFrames'}
    if isfield(options,key{1})
        validateattributes(options.(key{1}),{'numeric'},{'scalar','real','finite'},mfilename,key{1});
    end
end
options.Polarity = lower(string(options.Polarity));
if ~isscalar(options.NormalizeFullTrace) || ...
        ~(islogical(options.NormalizeFullTrace) || ...
        (isnumeric(options.NormalizeFullTrace) && ...
        ismember(options.NormalizeFullTrace,[0 1])))
    error('CAND2:BadNormalizationOption', ...
        'NormalizeFullTrace must be true or false.');
end
options.NormalizeFullTrace = logical(options.NormalizeFullTrace);
options.BaselineMethod = lower(char(string(options.BaselineMethod)));
options.MedianWindowFrames = max(1, round(double(options.MedianWindowFrames)));
options.LowpassCutoffHz = max(eps, double(options.LowpassCutoffHz));
options.LowpassPaddingFrames = max(0, round(double(options.LowpassPaddingFrames)));
options.BaselineOrder = max(0, round(double(options.BaselineOrder)));
options.BaselineThreshold = double(options.BaselineThreshold);
options.OnsetPercent = double(options.OnsetPercent);
options.CalciumAlignment = lower(string(options.CalciumAlignment));
if ~isscalar(options.CalciumAlignment) || ...
        ~ismember(options.CalciumAlignment, ["amp5", "dvdt_zero"])
    error('CAND2:BadAlignment', ...
        'CalciumAlignment must be amp5 or dvdt_zero (pre-peak trough).');
end
if ~ismember(options.Polarity, ["positive", "negative", "auto"])
    error('CAND2:BadPolarity', ...
        'Polarity must be positive, negative, or auto.');
end
if ~ismember(options.BaselineMethod, {'sh', 'ah', 'stq', 'atq'})
    error('CAND2:BadBaselineMethod', 'Unsupported backcor cost function.');
end
end

function values = repairMissing(values)
valid = isfinite(values);
if ~any(valid)
    error('CAND2:EmptyTrace', 'The fluorescence trace contains no valid values.');
end
if nnz(valid)<2
    error('WV:TooFewValidSamples','At least two finite fluorescence samples are required.');
end
if ~all(valid)
    index = (1:numel(values))';
    values = interp1(index(valid), values(valid), index, 'linear', 'extrap');
end
end

function polarity = legacyPolarity(requested)
if lower(string(requested)) == "negative"
    polarity = -1;
else
    polarity = 1;
end
end

function filtered = legacyMedianFilter(trace, window)
filtered = medfilt1(trace(:)', window)';
end

function [filtered, method] = legacyLowpass(trace, frameRate, maximumCutoff, padding)
trace = trace(:);
if padding > 0
    padded = [repmat(trace(1), padding, 1); trace; ...
        repmat(trace(end), padding, 1)];
else
    padded = trace;
end
nyquist = frameRate / 2;
if nyquist <= maximumCutoff
    cutoff = nyquist - 1;
else
    cutoff = maximumCutoff;
end
method = 'No low-pass filter required because cutoff was outside (0, Nyquist)';
if cutoff > 0 && cutoff < nyquist
    try
        padded = lowpass(padded, cutoff, frameRate);
        method = sprintf('MATLAB lowpass at %.6g Hz', cutoff);
    catch
        % Very low frame rates can make lowpass's default transition band
        % impossible even though the legacy cutoff is below Nyquist.
        normalizedCutoff = min(0.95, cutoff / nyquist);
        [numerator, denominator] = butter(4, normalizedCutoff);
        padded = filtfilt(numerator, denominator, padded);
        method = sprintf(['Fourth-order Butterworth filtfilt fallback ' ...
            'at normalized cutoff %.6g'], normalizedCutoff);
    end
end
if padding > 0
    filtered = padded(padding + 1:end - padding);
else
    filtered = padded;
end
end

function baseline = legacyBackcor(x, y, order, threshold, method)
nPoints = numel(x);
[x, sortOrder] = sort(x(:));
y = y(sortOrder);
maximumY = max(y);
halfRange = (maximumY - min(y)) / 2;
if ~isfinite(halfRange) || halfRange <= eps
    baseline = repmat(maximumY, size(y));
    return
end
x = 2 * (x - x(nPoints)) / (x(nPoints) - x(1)) + 1;
y = (y - maximumY) / halfRange + 1;
powers = 0:order;
vandermonde = repmat(x, 1, order + 1) .^ ...
    repmat(powers, nPoints, 1);
inverse = pinv(vandermonde' * vandermonde) * vandermonde';
coefficients = inverse * y;
estimate = vandermonde * coefficients;
alpha = 0.99 / 2;
previous = ones(nPoints, 1);
relativeChange = sum((estimate - previous).^2) / ...
    max(sum(previous.^2), eps);
iteration = 0;
maximumIterations = 200;
while relativeChange > 1e-9 && iteration < maximumIterations
    iteration = iteration + 1;
    previous = estimate;
    residual = y - estimate;
    switch method
        case 'sh'
            adjustment = (residual * (2 * alpha - 1)) .* ...
                (abs(residual) < threshold) + ...
                (-alpha * 2 * threshold - residual) .* ...
                (residual <= -threshold) + ...
                (alpha * 2 * threshold - residual) .* ...
                (residual >= threshold);
        case 'ah'
            adjustment = (residual * (2 * alpha - 1)) .* ...
                (residual < threshold) + ...
                (alpha * 2 * threshold - residual) .* ...
                (residual >= threshold);
        case 'stq'
            adjustment = (residual * (2 * alpha - 1)) .* ...
                (abs(residual) < threshold) - residual .* ...
                (abs(residual) >= threshold);
        otherwise
            adjustment = (residual * (2 * alpha - 1)) .* ...
                (residual < threshold) - residual .* ...
                (residual >= threshold);
    end
    coefficients = inverse * (y + adjustment);
    estimate = vandermonde * coefficients;
    relativeChange = sum((estimate - previous).^2) / ...
        max(sum(previous.^2), eps);
    if mod(iteration, 20) == 0
        drawnow limitrate;
    end
end
[~, reverseOrder] = sort(sortOrder);
baseline = (estimate(reverseOrder) - 1) * halfRange + maximumY;
baseline = baseline(:);
end

function perBeat = quantifyLegacyCalcium(time, corrected, peaks, minima, ...
        frameRate, f0, onsetPercent)
nBeats = numel(peaks);
beat = (1:nBeats)';
peakIndex = peaks(:);
peakTime = time(peaks);
amplitude = nan(nBeats, 1);
amplitudeDFF = nan(nBeats, 1);
onsetTime = nan(nBeats, 1);
onsetIndices = nan(nBeats, 1);
decay30 = nan(nBeats, 1);
decay50 = nan(nBeats, 1);
decay75 = nan(nBeats, 1);
upstroke = nan(nBeats, 1);
auc = nan(nBeats, 1);
maxDcaDt = nan(nBeats, 1);
maxDffDt = nan(nBeats, 1);
totalWidthFrames = nan(nBeats, 1);
totalWidthMs = nan(nBeats, 1);
peakDuration = nan(nBeats, 1);

for index = 1:nBeats
    left = minima(index);
    right = minima(index + 1);
    segment = corrected(left:right);
    [amplitude(index), localPeak] = max(segment);
    minimum = min(segment);
    difference = amplitude(index) - minimum;
    if ~isfinite(difference) || difference <= eps
        continue
    end
    normalized = (segment - minimum) ./ difference;
    upstrokePart = normalized(1:localPeak);
    [~, onsetLocal] = min(abs(onsetPercent / 100 - upstrokePart));
    onsetIndices(index) = left + onsetLocal - 1;
    onsetTime(index) = time(onsetIndices(index));
    if isfinite(f0) && f0 ~= 0
        amplitudeDFF(index) = amplitude(index) / f0;
    end

    [decay30(index), ~] = discreteDecay( ...
        normalized, localPeak, 0.70, frameRate);
    [decay50(index), ~] = discreteDecay( ...
        normalized, localPeak, 0.50, frameRate);
    [decay75(index), decay75Index] = discreteDecay( ...
        normalized, localPeak, 0.25, frameRate);
    upstroke(index) = (localPeak - onsetLocal) * 1000 / frameRate;
    totalWidthFrames(index) = right - left + 1;
    totalWidthMs(index) = (right - left) * 1000 / frameRate;

    plateauStart = find(normalized(onsetLocal:localPeak) >= 0.8, ...
        1, 'first');
    plateauEnd = find(normalized(localPeak:end) <= 0.8, 1, 'first');
    if ~isempty(plateauStart) && ~isempty(plateauEnd)
        plateauStart = onsetLocal + plateauStart - 1;
        plateauEnd = localPeak + plateauEnd - 1;
        peakDuration(index) = ...
            (plateauEnd - plateauStart) * 1000 / frameRate;
    end

    if ~isempty(decay75Index) && decay75Index >= onsetLocal
        localTime = time(left:right);
        auc(index) = trapz(localTime(onsetLocal:decay75Index), ...
            segment(onsetLocal:decay75Index));
    end
    maxDcaDt(index) = legacyMaxDerivative( ...
        time, corrected, left, peaks(index), frameRate);
    if isfinite(f0) && f0 ~= 0
        maxDffDt(index) = maxDcaDt(index) / f0;
    end
end

perBeat = table(beat, peakIndex, peakTime, amplitude, amplitudeDFF, ...
    onsetTime, decay30, decay50, decay75, upstroke, auc, maxDcaDt, ...
    maxDffDt, totalWidthFrames, totalWidthMs, peakDuration, onsetIndices, ...
    'VariableNames', {'Beat', 'PeakIndex', 'PeakTime_s', ...
    'CaAmplitude_RFU', 'Amplitude_dFF', 'OnsetTime_s', 'Decay30_ms', ...
    'Decay50_ms', 'Decay75_ms', 'Upstroke_ms', 'AUC_RFU_s', ...
    'Max_dCadt_RFU_per_s', 'Max_dFFdt_per_s', 'TotalWidth_frames', ...
    'TotalWidth_ms', 'PeakTime_ms', 'OnsetIndex'});
end

function [duration, finish] = discreteDecay(normalized, peak, level, frameRate)
duration = NaN;
finish = [];
relative = find(normalized(peak:end) <= level, 1, 'first');
if ~isempty(relative)
    finish = peak + relative - 1;
    duration = (finish - peak) * 1000 / frameRate;
end
end

function maximumDerivative = legacyMaxDerivative(time, corrected, left, peak, frameRate)
maximumDerivative = NaN;
if frameRate * 5 <= 100
    return
end
startIndex = left;
endIndex = peak;
if endIndex - startIndex < 8
    startIndex = max(1, endIndex - 8);
end
if endIndex - startIndex < 1
    return
end
upstrokeAmplitude = corrected(startIndex:endIndex)';
upstrokeTime = time(startIndex:endIndex)';
rate = 5;
interpolatedAmplitude = interp(upstrokeAmplitude, rate);
timeIncrement = (upstrokeTime(2) - upstrokeTime(1)) / rate;
[numerator, denominator] = butter(4, 50 / ((frameRate * rate) / 2));
interpolatedAmplitude = filter(numerator, denominator, interpolatedAmplitude);
maximumDerivative = ...
    max(diff(interpolatedAmplitude), [], 'omitnan') / timeIncrement;
end

function summary = summarizeLegacyCalcium(perBeat, peaks, time, ...
        frameRate, f0, signalRange, normalizeFullTrace)
summary = struct();
summary.beatsDetected = numel(peaks);
if numel(peaks) >= 2
    summary.beatRate_bpm = frameRate * 60 / mean(diff(peaks));
else
    summary.beatRate_bpm = NaN;
end
% The legacy CAL Data file rounds these file-level means to whole units.
% Keep the unrounded measurements in perBeat for later reselection.
if normalizeFullTrace
    summary.caAmplitude_RFU = finiteMean(perBeat.CaAmplitude_RFU);
else
    summary.caAmplitude_RFU = round(finiteMean(perBeat.CaAmplitude_RFU));
end
summary.amplitude_RFU = summary.caAmplitude_RFU;
summary.amplitude_dFF_percent = 100 * summary.caAmplitude_RFU / f0;
summary.decay30_ms = round(finiteMean(perBeat.Decay30_ms));
summary.decay50_ms = round(finiteMean(perBeat.Decay50_ms));
summary.decay75_ms = round(finiteMean(perBeat.Decay75_ms));
summary.upstroke_ms = round(finiteMean(perBeat.Upstroke_ms));
if normalizeFullTrace
    summary.auc_RFU_s = finiteMean(perBeat.AUC_RFU_s);
else
    summary.auc_RFU_s = round(finiteMean(perBeat.AUC_RFU_s));
end
summary.max_dCadt_RFU_per_s = finiteMean(perBeat.Max_dCadt_RFU_per_s);
summary.max_dFFdt_per_s = finiteMean(perBeat.Max_dFFdt_per_s);
summary.totalWidth_frames = round(finiteMean(perBeat.TotalWidth_frames));
summary.totalWidth_ms = finiteMean(perBeat.TotalWidth_ms);
summary.peakTime_ms = round(finiteMean(perBeat.PeakTime_ms));
summary.signalRange_RFU = signalRange;
summary.f0_RFU = f0;
summary.deltaF_F0 = summary.caAmplitude_RFU / f0;
summary.traceStart_s = time(1);
summary.traceEnd_s = time(end);
end

function [cycleTime, matrix, unnormalizedMatrix, referenceTimes, ...
        sourceBeatIndices] = makeLegacyCycles(time, corrected, peaks, ...
        minima, frameRate, onsetPercent, alignmentMethod)
nBeats = numel(peaks);
if nBeats == 0
    cycleTime = zeros(0, 1);
    matrix = zeros(0, 0);
    unnormalizedMatrix = zeros(0, 0);
    referenceTimes = zeros(0, 1);
    sourceBeatIndices = zeros(0, 1);
    return
end
period = estimatedPeriod(peaks, frameRate);
if ~isfinite(period) || period <= 0
    period = median(diff(minima), 'omitnan') / frameRate;
end
cycleTime = linspace(-0.20 * period, 0.80 * period, 1001)';
matrix = nan(numel(cycleTime), nBeats);
unnormalizedMatrix = nan(numel(cycleTime), nBeats);
referenceTimes = nan(nBeats, 1);
for index = 1:nBeats
    segment = corrected(minima(index):minima(index + 1));
    minimum = min(segment);
    amplitude = max(segment) - minimum;
    localPeak = peaks(index) - minima(index) + 1;
    normalizedSegment = (segment - minimum) / amplitude;
    if alignmentMethod == "dvdt_zero"
        % A: the already-detected pre-peak trough, not any arbitrary zero
        % derivative on the baseline or at the peak. Discrete data need not
        % contain an exactly zero numerical derivative at this minimum.
        alignmentIndex = minima(index);
    else
        % Preserve the legacy nearest discrete amp5 upstroke sample.
        [~, alignmentLocal] = min(abs( ...
            normalizedSegment(1:localPeak) - onsetPercent / 100));
        alignmentIndex = minima(index) + alignmentLocal - 1;
    end
    referenceTime = time(alignmentIndex);
    referenceTimes(index) = referenceTime;
    segmentTime = time(minima(index):minima(index + 1)) - referenceTime;
    sampled = interp1(segmentTime, segment, cycleTime, 'linear', NaN);
    sampled(cycleTime < segmentTime(1)) = segment(1);
    sampled(cycleTime > segmentTime(end)) = segment(end);
    shifted = sampled - minimum;
    unnormalizedMatrix(:, index) = shifted;
    if isfinite(amplitude) && amplitude > eps
        matrix(:, index) = shifted / amplitude;
    end
end
sourceBeatIndices = (1:nBeats)';
end

function period = estimatedPeriod(peaks, frameRate)
if numel(peaks) >= 2
    period = mean(diff(peaks)) / frameRate;
else
    period = NaN;
end
end

function value = finiteMean(values)
values = values(isfinite(values));
if isempty(values)
    value = NaN;
else
    value = mean(values);
end
end

function value = ternary(condition, trueValue, falseValue)
if condition
    value = trueValue;
else
    value = falseValue;
end
end
