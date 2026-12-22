function signal = apnd2_analyze_trace(time, rawTrace, options)
%APND2_ANALYZE_TRACE Existing ND2 preprocessing plus lab v1 AP measurement.
% BACKCOR adapted from Vincent Mazet. See docs/licenses/BACKCOR.txt.
% ROI/spatial filtering, time metadata, normalization and workflow stay intact.

arguments
    time (:, 1) double
    rawTrace (:, 1) double
    options struct = struct()
end

options = applyDefaults(options);
dependencyInfo = nd2_require_signal_processing("AP");
if numel(time) ~= numel(rawTrace) || numel(time) < 3
    error('APND2:InvalidTrace', ...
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
time = double(time(:));
timeSteps = diff(time);
if any(~isfinite(time)) || any(~isfinite(timeSteps) | timeSteps <= 0)
    error('APND2:InvalidTime', 'The acquisition time vector is not increasing.');
end

polarity = legacyPolarity(options.Polarity);
rawTrace = polarity .* rawTrace;
preNormalizationRawRFU = rawTrace;
normalizationScaleRFU = 1;
if options.NormalizeFullTrace
    normalizationScaleRFU = max(abs(rawTrace));
    if ~isfinite(normalizationScaleRFU) || normalizationScaleRFU <= eps
        error('APND2:CannotNormalizeTrace', ...
            'The complete fluorescence trace has no nonzero finite value to normalize.');
    end
    rawTrace = rawTrace ./ normalizationScaleRFU;
end
trimCount = round(options.TrimEdgeFrames);
if numel(rawTrace) - 2 * trimCount + 1 < 3
    error('APND2:TooFewFramesAfterLegacyTrim', ...
        ['The AP trim uses MATLAB indices %d:end-%d. ' ...
        'This recording has only %d frames.'], trimCount, trimCount, numel(rawTrace));
end
if trimCount == 0
    sourceFrameIndices = (1:numel(rawTrace))';
else
    % Match cmosData(:,:,20:end-20) exactly: retain frame 20 and frame N-20.
    sourceFrameIndices = (trimCount:numel(rawTrace) - trimCount)';
end
rawTrace = rawTrace(sourceFrameIndices);
preNormalizationRawRFU = preNormalizationRawRFU(sourceFrameIndices);
time = time(sourceFrameIndices);
dt = median(diff(time), 'omitnan');
frameRate = 1/dt;
smoothed = legacyMedianFilter(rawTrace, options.MedianWindowFrames);
baseline = legacyBackcor(time, smoothed, options.BaselineOrder, ...
    options.BaselineThreshold, options.BaselineMethod);
corrected = smoothed - baseline;
correctedBeforeMeasurement=corrected;
v1=apnd2_v1_adapter(time,corrected,baseline);
corrected=v1.measurement.yd(:);
peakIndices=v1.peakIndices;minimumIndices=v1.minimumIndices;f0=v1.f0;
dff = corrected ./ f0;
signalRange = max(corrected) - min(corrected);
if isfinite(signalRange) && signalRange > eps
    normalized = (corrected - min(corrected)) ./ signalRange;
else
    normalized = zeros(size(corrected));
end

perBeat=v1.perBeat;summary=v1.summary;
beatTime=v1.beatTime;beatMatrix=v1.beatMatrix;
beatMatrixUnnormalized=v1.beatMatrixUnnormalized;
alignmentReferenceTimes=v1.alignmentReferenceTimes;
alignmentBeatIndices=v1.alignmentBeatIndices;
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
signal.traceNormalizationMethod = 'whole-trace maximum absolute RFU scaling; no offset';
signal.smoothed = smoothed;
signal.baseline = baseline;
signal.corrected = corrected;
signal.correctedBeforeMeasurement=correctedBeforeMeasurement;
signal.measurementRecipe='lab_v1_1_0';
signal.measurementStatus=v1.measurementStatus;
signal.measurementCandidatePeakIndices=v1.measurement.peaks;
signal.peakAudit=v1.measurement.peakAudit;
signal.initialAPDv_ms=v1.measurement.apdv;
signal.dff = dff;
signal.normalized = normalized;
signal.polarity = polarity;
signal.polarityLabel = ternary(polarity > 0, ...
    'positive (legacy default)', 'negative/inverted');
if options.Polarity=="auto",signal.polarityLabel='positive (legacy Auto, no detection)';end
signal.frameIntervalSeconds = median(diff(time), 'omitnan');
signal.frameRate_Hz = frameRate;
signal.sourceFrameIndices = sourceFrameIndices;
signal.legacyTrimIndex = sprintf('%d:end-%d', trimCount, trimCount);
signal.estimatedPeriodSeconds = estimatedPeriod(peakIndices, time);
signal.peakIndices = peakIndices(:);
signal.minimumIndices = minimumIndices(:);
signal.peakTimes = time(peakIndices);
signal.peakValues = corrected(peakIndices);
signal.peakProminence = nan(size(peakIndices(:)));
signal.perBeat = perBeat;
signal.f0_RFU = f0;
signal.deltaF_F0 = summary.amplitude_dFF_percent / 100;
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
signal.derivativeMethod = ...
    'lab v1: maximum adjacent-sample difference times actual median frame rate';
signal.cycleScreened = false;
signal.cycleScreeningAudit = table();
signal.preFraction = 0.20;
signal.alignmentMethod = 'max_dvdt';
signal.alignmentDefinition = ...
    'lab v1 maximum-upstroke-difference sample before the detected peak';
signal.alignmentReferenceTimes = alignmentReferenceTimes;
signal.alignmentBeatIndices = alignmentBeatIndices;
[apdStdValues, apdMeanValues, apdRelativeStdValues] = ...
    apnd2_apd_std_metrics(signal, false);
signal.groupAPD30SD_ms = apdStdValues(1);
signal.groupAPD50SD_ms = apdStdValues(2);
signal.groupAPD80SD_ms = apdStdValues(3);
signal.groupAPD90SD_ms = apdStdValues(4);
signal.groupAPDStdUnits = 'ms';
signal.groupAPDStdStage = 'before interactive cycle screening';
signal.groupAPDStdMethod = ...
    'within-recording sample SD of APD30/APD50/APD80/APD90';
signal.groupAPD30Mean_ms = apdMeanValues(1);
signal.groupAPD50Mean_ms = apdMeanValues(2);
signal.groupAPD80Mean_ms = apdMeanValues(3);
signal.groupAPD90Mean_ms = apdMeanValues(4);
signal.groupAPD30RelativeStd = apdRelativeStdValues(1);
signal.groupAPD50RelativeStd = apdRelativeStdValues(2);
signal.groupAPD80RelativeStd = apdRelativeStdValues(3);
signal.groupAPD90RelativeStd = apdRelativeStdValues(4);
signal.groupAPDRelativeStdUnits = 'ratio';
signal.groupAPDRelativeStdMethod = ...
    'within-recording sample SD divided by mean APD for APD30/APD50/APD80/APD90';
signal.groupScreened = false;
signal.groupIncluded = true;
signal.groupExclusionReason = '';
signal.groupFilterTargetBPM = NaN;
signal.groupFilterBPMTolerance = NaN;
signal.groupFilterMaximumAPD30SD_ms = NaN;
signal.groupFilterMaximumAPD50SD_ms = NaN;
signal.groupFilterMaximumAPD80SD_ms = NaN;
signal.groupFilterMaximumAPD90SD_ms = NaN;
signal.groupFilterMaximumAPD30RelativeStd = NaN;
signal.groupFilterMaximumAPD50RelativeStd = NaN;
signal.groupFilterMaximumAPD80RelativeStd = NaN;
signal.groupFilterMaximumAPD90RelativeStd = NaN;
signal.analysisMethod = 'Lab v1.1.0 AP measurement (max dV/dt + linear crossings)';
signal.metricDefinitions = struct( ...
    'OnsetPercent','Inactive compatibility setting. AP activation uses maximum adjacent rise.', ...
    'BPM', '60 divided by mean elapsed time between retained peaks', ...
    'Amplitude', 'detected peak minus minimum within 100 ms before max-dV/dt activation', ...
    'F0', 'backcor background at the first measured beat local-baseline index', ...
    'DeltaF_F0', 'unrounded mean AP amplitude divided by F0', ...
    'APD', 'max-dV/dt activation to linearly interpolated descending threshold crossing', ...
    'CycleAlignment', 'max-dV/dt activation; physical-time windows, no phase stretching', ...
    'UPD', 'max-dV/dt activation to detected peak (ms)', ...
    'Upstroke10_90_ms', 'Legacy UPD alias for lab v1. No 10-90% rise is calculated.', ...
    'PeakTime_s', 'Detected peak coordinate on the AP time vector (s)', ...
    'TotalWidth', 'successive measured activation interval (ms); final beat has no interval', ...
    'PeakTime', 'linearly interpolated duration above 80% local AP amplitude (ms)');
if options.NormalizeFullTrace
    signal.metricDefinitions.Amplitude = ...
        'detected peak minus pre-activation local minimum in normalized fluorescence units';
    signal.metricDefinitions.F0 = ...
        'backcor background in normalized units at the first measured local-baseline index';
end
signal = apnd2_refresh_selected_summary(signal);
end

function options = applyDefaults(options)
defaults = struct( ...
    'Polarity', 'positive', ...
    'NormalizeFullTrace', false, ...
    'MedianWindowFrames', 5, ...
    'TrimEdgeFrames', 20, ...
    'BaselineOrder', 2, ...
    'BaselineThreshold', 0.01, ...
    'BaselineMethod', 'atq', ...
    'OnsetPercent', 20);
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
    error('APND2:BadNormalizationOption', ...
        'NormalizeFullTrace must be true or false.');
end
options.NormalizeFullTrace = logical(options.NormalizeFullTrace);
options.BaselineMethod = lower(char(string(options.BaselineMethod)));
options.MedianWindowFrames = max(1, round(double(options.MedianWindowFrames)));
options.TrimEdgeFrames = max(0, round(double(options.TrimEdgeFrames)));
options.BaselineOrder = max(0, round(double(options.BaselineOrder)));
options.BaselineThreshold = double(options.BaselineThreshold);
options.OnsetPercent = double(options.OnsetPercent);
if ~ismember(options.Polarity, ["positive", "negative", "auto"])
    error('APND2:BadPolarity', 'Polarity must be positive, negative, or auto.');
end
if ~ismember(options.BaselineMethod, {'sh', 'ah', 'stq', 'atq'})
    error('APND2:BadBaselineMethod', 'Unsupported backcor cost function.');
end
end

function values = repairMissing(values)
valid = isfinite(values);
if ~any(valid)
    error('APND2:EmptyTrace', 'The fluorescence trace contains no valid values.');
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
% The old converter defaulted to invert=0. "auto" therefore deliberately
% maps to positive instead of introducing the newer derivative heuristic.
if lower(string(requested)) == "negative"
    polarity = -1;
else
    polarity = 1;
end
end

function filtered = legacyMedianFilter(trace, window)
filtered = medfilt1(trace(:)', window)';
end

function baseline = legacyBackcor(x, y, order, threshold, method)
% Numerical core of the backcor.m bundled with Waveform Analysis Software.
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
        otherwise % atq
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


function period = estimatedPeriod(peaks, time)
if numel(peaks) >= 2
    period = mean(diff(time(peaks)), 'omitnan');
else
    period = NaN;
end
end

function value = ternary(condition, trueValue, falseValue)
if condition
    value = trueValue;
else
    value = falseValue;
end
end
