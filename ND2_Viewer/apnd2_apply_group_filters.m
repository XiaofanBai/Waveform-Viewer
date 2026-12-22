function [results, report] = apnd2_apply_group_filters(results, targetBPM, ...
        bpmTolerance, maximumAPDRelativeStd, skipFilters)
%APND2_APPLY_GROUP_FILTERS Apply BPM and relative APD-variability filters.

arguments
    results cell
    targetBPM (1, 1) double
    bpmTolerance (1, 1) double
    maximumAPDRelativeStd (1, 4) double
    skipFilters (1,1) logical = false
end
if skipFilters
    targetBPM=NaN;bpmTolerance=NaN;maximumAPDRelativeStd=nan(1,4);
else
    mustBeFinite(targetBPM);mustBePositive(targetBPM);
    mustBeFinite(bpmTolerance);mustBeNonnegative(bpmTolerance);
    mustBeFinite(maximumAPDRelativeStd);mustBeNonnegative(maximumAPDRelativeStd);
end

processedIndices = find(~cellfun(@isempty, results));
n = numel(processedIndices);
recording = strings(n, 1);
file = strings(n, 1);
beatRate_bpm = nan(n, 1);
apdMean_ms = nan(n, 4);
apdStd_ms = nan(n, 4);
apdRelativeStd = nan(n, 4);
bpmPass = false(n, 1);
apdRelativeStdPass = false(n, 4);
included = false(n, 1);
reason = strings(n, 1);

for row = 1:n
    resultIndex = processedIndices(row);
    result = results{resultIndex};
    bpm = result.summary.beatRate_bpm;
    [currentAPDStd, currentAPDMean, currentAPDRelativeStd] = ...
        apnd2_apd_std_metrics(result, false);
    passBPM = skipFilters || (isfinite(bpm) && abs(bpm - targetBPM) <= bpmTolerance);
    passEachAPDRelativeStd = skipFilters | (isfinite(currentAPDRelativeStd) & ...
        currentAPDRelativeStd <= maximumAPDRelativeStd);
    passAllAPDRelativeStd = all(passEachAPDRelativeStd);
    keepGroup = passBPM && passAllAPDRelativeStd;

    if skipFilters
        exclusionReason = "Preliminary filters skipped";
    elseif ~isfinite(bpm)
        exclusionReason = "Invalid BPM";
    elseif ~passBPM
        exclusionReason = sprintf('BPM %.2f outside %.2f +/- %.2f', ...
            bpm, targetBPM, bpmTolerance);
    elseif any(~isfinite(currentAPDRelativeStd))
        exclusionReason = invalidAPDReason(currentAPDRelativeStd);
    elseif ~passAllAPDRelativeStd
        exclusionReason = exceededAPDReason( ...
            currentAPDRelativeStd, maximumAPDRelativeStd);
    else
        exclusionReason = "Included";
    end

    result.groupScreened = ~skipFilters;
    result.groupIncluded = keepGroup;
    result.groupAPD30SD_ms = currentAPDStd(1);
    result.groupAPD50SD_ms = currentAPDStd(2);
    result.groupAPD80SD_ms = currentAPDStd(3);
    result.groupAPD90SD_ms = currentAPDStd(4);
    result.groupAPDStdUnits = 'ms';
    result.groupAPDStdStage = 'before interactive cycle screening';
    result.groupAPDStdMethod = ...
        'within-recording sample SD of APD30/APD50/APD80/APD90';
    result.groupAPD30Mean_ms = currentAPDMean(1);
    result.groupAPD50Mean_ms = currentAPDMean(2);
    result.groupAPD80Mean_ms = currentAPDMean(3);
    result.groupAPD90Mean_ms = currentAPDMean(4);
    result.groupAPD30RelativeStd = currentAPDRelativeStd(1);
    result.groupAPD50RelativeStd = currentAPDRelativeStd(2);
    result.groupAPD80RelativeStd = currentAPDRelativeStd(3);
    result.groupAPD90RelativeStd = currentAPDRelativeStd(4);
    result.groupAPDRelativeStdUnits = 'ratio';
    result.groupAPDRelativeStdStage = ...
        'before interactive cycle screening';
    result.groupAPDRelativeStdMethod = ...
        'within-recording sample SD divided by mean APD for APD30/APD50/APD80/APD90';
    result.groupExclusionReason = char(exclusionReason);
    result.groupFilterTargetBPM = targetBPM;
    result.groupFilterBPMTolerance = bpmTolerance;
    result.groupFilterMaximumAPD30RelativeStd = maximumAPDRelativeStd(1);
    result.groupFilterMaximumAPD50RelativeStd = maximumAPDRelativeStd(2);
    result.groupFilterMaximumAPD80RelativeStd = maximumAPDRelativeStd(3);
    result.groupFilterMaximumAPD90RelativeStd = maximumAPDRelativeStd(4);
    result.cycleScreened = false;
    result.cycleScreeningAudit = table();
    result.selectedBeatMask = true(1, size(result.beatMatrix, 2));
    result = nd2_set_cycle_output(result, "individual");
    result = apnd2_refresh_selected_summary(result);
    results{resultIndex} = result;

    recording(row) = string(result.baseName);
    file(row) = string(result.filePath);
    beatRate_bpm(row) = bpm;
    apdMean_ms(row, :) = currentAPDMean;
    apdStd_ms(row, :) = currentAPDStd;
    apdRelativeStd(row, :) = currentAPDRelativeStd;
    bpmPass(row) = passBPM;
    apdRelativeStdPass(row, :) = passEachAPDRelativeStd;
    included(row) = keepGroup;
    reason(row) = exclusionReason;
end

targetBPMColumn = repmat(targetBPM, n, 1);
bpmToleranceColumn = repmat(bpmTolerance, n, 1);
maximumAPDRelativeStdMatrix = repmat(maximumAPDRelativeStd, n, 1);
apdRelativeStdUnits = repmat("ratio", n, 1);
apdRelativeStdStage = repmat("before interactive cycle screening", n, 1);
apdRelativeStdMethod = repmat( ...
    "within-recording sample SD divided by mean APD", n, 1);
allAPDRelativeStdPass = all(apdRelativeStdPass, 2);
report = table(recording, file, beatRate_bpm, ...
    apdMean_ms(:, 1), apdMean_ms(:, 2), apdMean_ms(:, 3), apdMean_ms(:, 4), ...
    apdStd_ms(:, 1), apdStd_ms(:, 2), apdStd_ms(:, 3), apdStd_ms(:, 4), ...
    apdRelativeStd(:, 1), apdRelativeStd(:, 2), ...
    apdRelativeStd(:, 3), apdRelativeStd(:, 4), ...
    maximumAPDRelativeStdMatrix(:, 1), maximumAPDRelativeStdMatrix(:, 2), ...
    maximumAPDRelativeStdMatrix(:, 3), maximumAPDRelativeStdMatrix(:, 4), ...
    targetBPMColumn, bpmToleranceColumn, apdRelativeStdUnits, ...
    apdRelativeStdStage, apdRelativeStdMethod, bpmPass, ...
    apdRelativeStdPass(:, 1), apdRelativeStdPass(:, 2), ...
    apdRelativeStdPass(:, 3), apdRelativeStdPass(:, 4), ...
    allAPDRelativeStdPass, included, reason, ...
    'VariableNames', {'Recording', 'File', 'BeatRate_bpm', ...
    'MeanAPD30_ms', 'MeanAPD50_ms', 'MeanAPD80_ms', 'MeanAPD90_ms', ...
    'APD30_SD_ms', 'APD50_SD_ms', 'APD80_SD_ms', 'APD90_SD_ms', ...
    'APD30_STD_over_mean_APD30', 'APD50_STD_over_mean_APD50', ...
    'APD80_STD_over_mean_APD80', 'APD90_STD_over_mean_APD90', ...
    'MaximumAPD30_STD_over_mean_APD30', ...
    'MaximumAPD50_STD_over_mean_APD50', ...
    'MaximumAPD80_STD_over_mean_APD80', ...
    'MaximumAPD90_STD_over_mean_APD90', ...
    'TargetBPM', 'BPMTolerance', 'APDRelativeStdUnits', ...
    'APDRelativeStdStage', 'APDRelativeStdMethod', 'BPMPass', ...
    'APD30RelativeStdPass', 'APD50RelativeStdPass', ...
    'APD80RelativeStdPass', 'APD90RelativeStdPass', ...
    'APDRelativeStdPass', 'Included', 'Reason'});
end

function reason = invalidAPDReason(values)
labels = ["APD30", "APD50", "APD80", "APD90"];
invalidLabels = labels(~isfinite(values));
reason = "Invalid relative APD variability: " + join(invalidLabels, ", ");
end

function reason = exceededAPDReason(values, limits)
labels = ["APD30", "APD50", "APD80", "APD90"];
failed = isfinite(values) & values > limits;
details = strings(1, sum(failed));
detailIndex = 0;
for index = find(failed)
    detailIndex = detailIndex + 1;
    details(detailIndex) = sprintf('%s STD/%s %.4f > %.4f', ...
        labels(index), labels(index), values(index), limits(index));
end
reason = "Relative APD variability limit exceeded: " + join(details, "; ");
end
