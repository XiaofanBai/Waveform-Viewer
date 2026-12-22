function result = nd2_process(filePath, options)
%ND2_PROCESS Stream an ND2 movie and extract an optical AP or Ca trace.
% See THIRD_PARTY_NOTICES.md for the CMOSconverter12_Auto.m workflow.
%
% result = nd2_process(filePath, options)
%
% Automatic ROI uses a sampled preview pass, then a trace pass. Entire-field
% ROI gathers preview samples during the trace pass. Each frame uses the
% same 3x3 median plus two-pass 3x3 Gaussian (sigma 0.5) filtering as
% CMOSconverter12_Auto before spatial averaging.

arguments
    filePath (1, 1) string
    options (1,1) struct = struct()
end

options = applyDefaults(options);
filePath = string(char(java.io.File(char(filePath)).getCanonicalPath()));
if ~isfile(filePath)
    error('APND2:FileNotFound', 'ND2 file not found: %s', filePath);
end
if ~endsWith(filePath, ".nd2", 'IgnoreCase', true)
    error('APND2:WrongFileType', 'Please select an .nd2 file.');
end

checkProgress(options, 0, 'Preparing Bio-Formats reader...');
ensureBioFormats();
bfInitLogging('ERROR');
checkProgress(options, 0.01, 'Opening ND2 recording...');

reader = bfGetReader(char(filePath));
readerCleanup = onCleanup(@() safeClose(reader));
checkProgress(options, 0.02, 'Reading ND2 dimensions and metadata...');

nSeries = double(reader.getSeriesCount());
if options.Series < 1 || options.Series > nSeries
    error('APND2:BadSeries', 'Series must be between 1 and %d.', nSeries);
end
reader.setSeries(options.Series - 1);

width = double(reader.getSizeX());
height = double(reader.getSizeY());
planeSpec = makePlaneSpec(reader, width, height);
nZ = double(reader.getSizeZ());
nChannels = double(reader.getSizeC());
nFrames = double(reader.getSizeT());
if options.Channel < 1 || options.Channel > nChannels
    error('APND2:BadChannel', 'Channel must be between 1 and %d.', nChannels);
end
if options.ZPlane < 1 || options.ZPlane > nZ
    error('APND2:BadZPlane', 'Z plane must be between 1 and %d.', nZ);
end
if nFrames < 3 || nFrames - 2 * options.TrimEdgeFrames + 1 < 3
    error('APND2:TooFewFrames', ...
        ['This ND2 contains only %d time points. Legacy analysis uses ' ...
        'MATLAB indices %d:end-%d.'], nFrames, options.TrimEdgeFrames, ...
        options.TrimEdgeFrames);
end

gaussianKernel = fspecial('gaussian', options.SpatialGaussianDimension, ...
    options.SpatialGaussianSigma);
sampleCount = min(nFrames, max(8, round(options.ROISampleFrames)));
sampleFrames = unique(round(linspace(1, nFrames, sampleCount)));
sampleMean = zeros(height, width);
sampleM2 = zeros(height, width);
fullField = strcmpi(options.ROIMode, 'full');
if fullField
    % The ROI is already known. Accumulate preview statistics while making
    % the trace pass, so sampled planes are never decoded a second time.
    roiMask = true(height, width);
else
    for k = 1:numel(sampleFrames)
        frame = readFrame(reader, options.ZPlane, options.Channel, sampleFrames(k),planeSpec);
        frame = legacySpatialFilter(frame, options, gaussianKernel);
        frame = double(frame);
        delta = frame - sampleMean;
        sampleMean = sampleMean + delta ./ k;
        sampleM2 = sampleM2 + delta .* (frame - sampleMean);
        checkProgress(options, 0.04 + 0.16 * k / numel(sampleFrames), ...
            sprintf('Applying legacy spatial filter: %d/%d preview frames', ...
            k, numel(sampleFrames)));
    end
    sampleStd = sqrt(sampleM2 ./ max(1, numel(sampleFrames) - 1));
    checkProgress(options, 0.21, 'Building the spatial ROI...');
    [roiMask,roiDiagnostics] = nd2_make_activity_mask(sampleMean, sampleStd, options.ROIFraction);
end
if fullField
    checkProgress(options, 0.21, 'Using the entire field as the ROI...');
end

trace = nan(nFrames, 1);
time = nan(nFrames, 1);
metadataStore = reader.getMetadataStore();
if options.AnalysisMode == "calcium"
    signalName = 'Ca-transient';
else
    signalName = 'AP';
end
nextSample = 1;
for t = 1:nFrames
    planeIndex = double(reader.getIndex(options.ZPlane - 1, ...
        options.Channel - 1, t - 1));
    frame = readPlaneFast(reader,planeIndex,planeSpec);
    frame = legacySpatialFilter(frame, options, gaussianKernel);
    if fullField && nextSample <= numel(sampleFrames) && t == sampleFrames(nextSample)
        sampleFrame = double(frame);
        delta = sampleFrame - sampleMean;
        sampleMean = sampleMean + delta ./ nextSample;
        sampleM2 = sampleM2 + delta .* (sampleFrame - sampleMean);
        nextSample = nextSample + 1;
    end
    pixels = double(frame(roiMask));
    trace(t) = mean(pixels, 'omitnan');
    time(t) = getDeltaT(metadataStore, options.Series - 1, planeIndex);
    if mod(t, max(1, floor(nFrames / 100))) == 0 || t == nFrames
        checkProgress(options, 0.21 + 0.65 * t / nFrames, ...
            sprintf('Extracting %s signal: %d/%d frames', ...
            signalName, t, nFrames));
    end
end
if fullField
    sampleStd = sqrt(sampleM2 ./ max(1, numel(sampleFrames) - 1));
end

checkProgress(options, 0.88, 'Reading the real acquisition time vector...');
missingPlaneTimes=nnz(~isfinite(time));
[time, timeSource] = repairTimeVector(time, metadataStore, reader, options);
analysisOptions = struct( ...
    'Polarity', options.Polarity, ...
    'NormalizeFullTrace', options.NormalizeFullTrace, ...
    'MedianWindowFrames', options.MedianWindowFrames, ...
    'TrimEdgeFrames', options.TrimEdgeFrames, ...
    'BaselineOrder', options.BaselineOrder, ...
    'BaselineThreshold', options.BaselineThreshold, ...
    'BaselineMethod', options.BaselineMethod, ...
    'OnsetPercent', options.OnsetPercent, ...
    'LowpassCutoffHz', options.LowpassCutoffHz, ...
    'LowpassPaddingFrames', options.LowpassPaddingFrames);
checkProgress(options, 0.90, sprintf( ...
    'Detecting %s cycles and calculating waveform metrics...', signalName));
if options.AnalysisMode == "calcium"
    analysisOptions.CalciumAlignment = options.CalciumAlignment;
    signal = cand2_analyze_trace(time, trace, analysisOptions);
    analysisModeLabel = signal.analysisMethod;
else
    signal = apnd2_analyze_trace(time, trace, analysisOptions);
    analysisModeLabel = signal.analysisMethod;
end

[~, baseName, extension] = fileparts(char(filePath));
result = signal;
result.software=wv_version();
result.processedUTC=char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm:ss'));
result.filePath = char(filePath);
result.fileName = [baseName extension];
result.baseName = baseName;
% These maps are retained for display only; keep waveform calculations in double.
result.preview = single(sampleMean);
result.activityMap = single(sampleStd);
result.roiMask = roiMask;
result.info = struct( ...
    'width', width, ...
    'height', height, ...
    'frames', nFrames, ...
    'channels', nChannels, ...
    'zPlanes', nZ, ...
    'seriesCount', nSeries, ...
    'series', options.Series, ...
    'channel', options.Channel, ...
    'zPlane', options.ZPlane, ...
    'roiMode', char(options.ROIMode), ...
    'roiPixels', nnz(roiMask), ...
    'roiPercent', 100 * nnz(roiMask) / numel(roiMask), ...
    'analysisMode', analysisModeLabel, ...
    'spatialFilter', sprintf('%dx%d median + %d x Gaussian(%dx%d, sigma %.3g)', ...
        options.SpatialMedianDimension, options.SpatialMedianDimension, ...
        options.SpatialGaussianPasses, options.SpatialGaussianDimension, ...
        options.SpatialGaussianDimension, options.SpatialGaussianSigma), ...
    'timeSource', timeSource, 'missingPlaneTimes', missingPlaneTimes, ...
    'bioFormatsVersion', getBioFormatsVersion());
result.info.roiSampleFrames=numel(sampleFrames);
if ~fullField,result.info.roiDiagnostics=roiDiagnostics;end
result.options = rmfield(options, 'ProgressFcn');
checkProgress(options, 1, sprintf('%s processing complete.', signalName));
end

function options = applyDefaults(options)
calciumDefaults = isfield(options, 'AnalysisMode') && ...
    lower(string(options.AnalysisMode)) == "calcium";
if calciumDefaults
    defaultTrimEdgeFrames = 0;
    defaultOnsetPercent = 5;
else
    defaultTrimEdgeFrames = 20;
    defaultOnsetPercent = 20;
end
defaults = struct( ...
    'AnalysisMode', 'ap', ...
    'Series', 1, ...
    'Channel', 1, ...
    'ZPlane', 1, ...
    'ROIMode', 'full', ...
    'ROIFraction', 0.20, ...
    'ROISampleFrames', 80, ...
    'Polarity', 'positive', ...
    'NormalizeFullTrace', false, ...
    'MedianWindowFrames', 5, ...
    'TrimEdgeFrames', defaultTrimEdgeFrames, ...
    'SpatialMedianDimension', 3, ...
    'SpatialGaussianDimension', 3, ...
    'SpatialGaussianSigma', 0.5, ...
    'SpatialGaussianPasses', 2, ...
    'BaselineOrder', 2, ...
    'BaselineThreshold', 0.01, ...
    'BaselineMethod', 'atq', ...
    'OnsetPercent', defaultOnsetPercent, ...
    'CalciumAlignment', 'amp5', ...
    'LowpassCutoffHz', 100, ...
    'LowpassPaddingFrames', 50, ...
    'FrameIntervalSeconds', NaN, ...
    'ProgressFcn', []);
names = fieldnames(defaults);
for k = 1:numel(names)
    if ~isfield(options, names{k}) || isempty(options.(names{k}))
        options.(names{k}) = defaults.(names{k});
    end
end
for key={'Series','Channel','ZPlane','ROIFraction','ROISampleFrames','MedianWindowFrames', ...
        'TrimEdgeFrames','SpatialMedianDimension','SpatialGaussianDimension', ...
        'SpatialGaussianSigma','SpatialGaussianPasses','BaselineOrder','BaselineThreshold', ...
        'OnsetPercent','LowpassCutoffHz','LowpassPaddingFrames'}
    validateattributes(options.(key{1}),{'numeric'},{'scalar','real','finite'},mfilename,key{1});
end
validateattributes(options.FrameIntervalSeconds,{'numeric'},{'real','scalar'});
if ~isnan(options.FrameIntervalSeconds)
    validateattributes(options.FrameIntervalSeconds,{'numeric'},{'finite','positive'});
end
options.Series = round(double(options.Series));
options.Channel = round(double(options.Channel));
options.ZPlane = round(double(options.ZPlane));
options.ROIFraction = min(0.80, max(0.01, double(options.ROIFraction)));
options.ROISampleFrames = max(8, double(options.ROISampleFrames));
options.MedianWindowFrames = max(1, round(double(options.MedianWindowFrames)));
options.TrimEdgeFrames = max(0, round(double(options.TrimEdgeFrames)));
options.SpatialMedianDimension = max(1, round(double(options.SpatialMedianDimension)));
options.SpatialGaussianDimension = max(1, round(double(options.SpatialGaussianDimension)));
options.SpatialGaussianSigma = max(eps, double(options.SpatialGaussianSigma));
options.SpatialGaussianPasses = max(0, round(double(options.SpatialGaussianPasses)));
options.BaselineOrder = max(0, round(double(options.BaselineOrder)));
options.BaselineThreshold = max(eps, double(options.BaselineThreshold));
options.BaselineMethod = lower(char(string(options.BaselineMethod)));
options.OnsetPercent = double(options.OnsetPercent);
options.LowpassCutoffHz = max(eps, double(options.LowpassCutoffHz));
options.LowpassPaddingFrames = max(0, round(double(options.LowpassPaddingFrames)));
options.ROIMode = lower(string(options.ROIMode));
options.Polarity = lower(string(options.Polarity));
options.AnalysisMode = lower(string(options.AnalysisMode));
if ~ismember(options.ROIMode, ["auto", "full"])
    error('APND2:BadROIMode', 'ROIMode must be auto or full.');
end
if ~ismember(options.Polarity, ["auto", "positive", "negative"])
    error('APND2:BadPolarity', 'Polarity must be auto, positive, or negative.');
end
if ~ismember(options.AnalysisMode, ["ap", "calcium"])
    error('APND2:BadAnalysisMode', ...
        'AnalysisMode must be ap or calcium.');
end
end

function frame = legacySpatialFilter(frame, options, gaussianKernel)
% Preserve integer rounding between passes, matching the int32 cmosData
% generated by CMOSconverter12_Auto.
frame = int32(frame);
frame = medfilt2(frame, [options.SpatialMedianDimension ...
    options.SpatialMedianDimension]);
for pass = 1:options.SpatialGaussianPasses
    frame = imfilter(frame, gaussianKernel);
end
end

function ensureBioFormats()
if isdeployed
    jar=fullfile(ctfroot,'ND2_Viewer','third_party','bfmatlab','bioformats_package.jar');
    if ~bfCheckJavaPath(false) && isfile(jar),javaaddpath(jar);end
    if ~bfCheckJavaPath()
        error('APND2:MissingReader','The installation is missing Bio-Formats. Reinstall Waveform Viewer.');
    end
    return
end
if exist('bfGetReader', 'file') == 2 && exist('bfGetPlane', 'file') == 2
    return
end
bfDir = fullfile(prefdir,'WaveformViewer','BioFormats-8.5.0','bfmatlab');
if ~isdeployed && isfolder(bfDir)
    addpath(bfDir);
end
if exist('bfGetReader', 'file') ~= 2
    error('APND2:MissingReader', [ ...
        'Run setup_bioformats in MATLAB to install the OME 8.5.0 reader. ' ...
        'For offline installation, pass the path to bfmatlab.zip.']);
end
end

function frame = readFrame(reader, z, channel, t, planeSpec)
planeIndex = double(reader.getIndex(z - 1, channel - 1, t - 1));
frame = readPlaneFast(reader, planeIndex, planeSpec);
end

function spec = makePlaneSpec(reader,width,height)
% Cache per-series properties that bfGetPlane otherwise queries for every frame.
pixelType = reader.getPixelType();
spec = struct('width',width,'height',height, ...
    'bytesPerPixel',javaMethod('getBytesPerPixel', ...
        'loci.formats.FormatTools',pixelType), ...
    'floatingPoint',javaMethod('isFloatingPoint', ...
        'loci.formats.FormatTools',pixelType), ...
    'signed',javaMethod('isSigned', ...
        'loci.formats.FormatTools',pixelType), ...
    'littleEndian',reader.isLittleEndian());
end

function frame = readPlaneFast(reader,zeroBasedIndex,spec)
% Same full-plane conversion as bfGetPlane, without repeated input parsing.
bytes = reader.openBytes(zeroBasedIndex,0,0,spec.width,spec.height);
frame = javaMethod('makeDataArray2D','loci.common.DataTools',bytes, ...
    spec.bytesPerPixel,spec.floatingPoint,spec.littleEndian,spec.height);
if ~spec.signed
    frame = frame(:);
    switch class(frame)
        case 'int8'
            frame = typecast(frame,'uint8');
        case 'int16'
            frame = typecast(frame,'uint16');
        case 'int32'
            frame = typecast(frame,'uint32');
        case 'int64'
            frame = typecast(frame,'uint64');
    end
    frame = reshape(frame,[spec.height spec.width]);
end
end

function seconds = getDeltaT(metadataStore, seriesIndex, planeIndex)
seconds = NaN;
try
    quantity = metadataStore.getPlaneDeltaT(seriesIndex, planeIndex);
    if ~isempty(quantity)
        seconds = double(quantity.value(ome.units.UNITS.SECOND).doubleValue());
    end
catch
end
end

function [time, source] = repairTimeVector(time, metadataStore, reader, options)
manualInterval = double(options.FrameIntervalSeconds);
if isfinite(manualInterval) && manualInterval > 0
    time = (0:numel(time)-1)' .* manualInterval;
    source = 'manual frame interval';
    return
end

% PlaneDeltaT is the acquisition timestamp recorded for each selected
% Z/C/T plane. It is the most direct representation of the real ND2 time
% base and must take priority over exposure duration.
[planeTime, validPlaneTime] = repairPlaneDeltaT(time);
if validPlaneTime
    time = planeTime;
    source = 'ND2 PlaneDeltaT (per-frame timestamps)';
    return
end

% Some OME files expose only one sampling interval instead of per-plane
% timestamps. This is also a real per-file acquisition interval.
dt = metadataPixelsTimeIncrement(metadataStore, options.Series - 1);
source = 'ND2 Pixels TimeIncrement';
if ~isfinite(dt) || dt <= 0
    dt = metadataFrameInterval(reader);
    source = 'ND2 global frame interval';
end
if isfinite(dt) && dt > 0
    time = (0:numel(time)-1)' .* dt;
    return
end

% Legacy OME 2015 ND2 files often provide exposure time but no frame
% timestamps. Keep the old Waveform Analysis fallback for those files,
% while never treating exposure time as preferable to an available time
% vector or sampling interval.
exposureInterval = metadataExposureInterval(metadataStore, ...
    options.Series - 1, 0);
if isfinite(exposureInterval) && exposureInterval > 0
    time = (0:numel(time)-1)' .* exposureInterval;
    source = 'ND2 exposure time (legacy metadata fallback)';
    return
end

error('APND2:MissingTimeMetadata', [ ...
    'No reliable ND2 frame timestamps or sampling interval were found. ' ...
    'The recording was not assigned a default frame rate.']);
end

function [time, valid] = repairPlaneDeltaT(time)
time = double(time(:));
valid = false;
known = find(isfinite(time));
if numel(known) < 2
    return
end
knownTime = time(known);
if any(diff(knownTime) <= 0)
    return
end
if numel(known) < numel(time)
    time = interp1(known, knownTime, (1:numel(time))', 'linear', 'extrap');
end
if any(~isfinite(time)) || any(diff(time) <= 0)
    return
end
time = time - time(1);
valid = true;
end

function seconds = metadataPixelsTimeIncrement(metadataStore, seriesIndex)
seconds = NaN;
try
    quantity = metadataStore.getPixelsTimeIncrement(seriesIndex);
    if ~isempty(quantity)
        seconds = double(quantity.value(ome.units.UNITS.SECOND).doubleValue());
    end
catch
end
end

function seconds = metadataExposureInterval(metadataStore, seriesIndex, planeIndex)
seconds = NaN;
try
    quantity = metadataStore.getPlaneExposureTime(seriesIndex, planeIndex);
    if ~isempty(quantity)
        seconds = double(quantity.value(ome.units.UNITS.SECOND).doubleValue());
    end
catch
end
end

function dt = metadataFrameInterval(reader)
dt = NaN;
try
    globalMetadata = reader.getGlobalMetadata();
    candidates = {'dAvgPeriodDiff', 'dPeriod', 'Frame interval', 'Frame Time'};
    scales = [1e-3, 1e-3, 1, 1];
    for k = 1:numel(candidates)
        value = globalMetadata.get(candidates{k});
        if ~isempty(value)
            numericValue = str2double(char(string(value)));
            if isfinite(numericValue) && numericValue > 0
                dt = numericValue * scales(k);
                return
            end
        end
    end
catch
end
end

function checkProgress(options, fraction, message)
if isempty(options.ProgressFcn)
    return
end
keepGoing = options.ProgressFcn(min(1, max(0, fraction)), message);
if islogical(keepGoing) && isscalar(keepGoing) && ~keepGoing
    error('APND2:Cancelled', 'Processing was stopped by the user.');
end
end

function versionText = getBioFormatsVersion()
versionText = 'unknown';
try
    versionText = char(loci.formats.FormatTools.VERSION);
catch
end
end

function safeClose(reader)
try
    reader.close();
catch
end
end
