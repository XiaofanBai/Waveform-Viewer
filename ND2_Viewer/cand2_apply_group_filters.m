function [results, report] = cand2_apply_group_filters(results, targetBPM, ...
        bpmTolerance, maximumCycleSD, maximumDecayRelativeStd, skipFilters)
%CAND2_APPLY_GROUP_FILTERS Apply BPM, Ca-cycle SD and relative decay-SD filters.

arguments
    results cell
    targetBPM (1, 1) double
    bpmTolerance (1, 1) double
    maximumCycleSD (1, 1) double
    maximumDecayRelativeStd (1,2) double = [Inf Inf]
    skipFilters (1,1) logical = false
end

if skipFilters
    targetBPM=NaN;bpmTolerance=NaN;maximumCycleSD=NaN;maximumDecayRelativeStd=nan(1,2);
else
    mustBeFinite(targetBPM);mustBePositive(targetBPM);
    mustBeFinite(bpmTolerance);mustBeNonnegative(bpmTolerance);
    mustBeFinite(maximumCycleSD);mustBeNonnegative(maximumCycleSD);
    mustBeNonnegative(maximumDecayRelativeStd);
    if any(isnan(maximumDecayRelativeStd))
        error('CAND2:BadDecayLimit', ...
            'Decay SD/mean limits must be nonnegative numbers (Inf disables a limit).');
    end
end
processedIndices = find(~cellfun(@isempty, results));
n = numel(processedIndices);
recording = strings(n, 1);
file = strings(n, 1);
beatRate_bpm = nan(n, 1);
groupCycleSD = nan(n, 1);
groupCycleSD_RFU = nan(n, 1);
referenceAmplitude_RFU = nan(n, 1);
bpmPass = false(n, 1);
sdPass = false(n, 1);
included = false(n, 1);
reason = strings(n, 1);
decaySD=nan(n,2);decayMean=nan(n,2);decayRelativeStd=nan(n,2);
decayPass=false(n,2);

for row = 1:n
    resultIndex = processedIndices(row);
    result = results{resultIndex};
    bpm = result.summary.beatRate_bpm;
    [cycleSD, cycleSD_RFU, referenceAmplitude] = ...
        preNormalizationCycleSD(result);
    passBPM = skipFilters || (isfinite(bpm) && abs(bpm - targetBPM) <= bpmTolerance);
    passSD = skipFilters || (isfinite(cycleSD) && cycleSD <= maximumCycleSD);
    [currentSD,currentMean,currentRelativeStd]=cand2_decay_std_metrics(result,false);
    enabled=isfinite(maximumDecayRelativeStd);
    passEachDecay=~enabled | (isfinite(currentRelativeStd) & currentRelativeStd<=maximumDecayRelativeStd);
    keepGroup = passBPM && passSD && all(passEachDecay);

    if skipFilters
        exclusionReason = "Preliminary filters skipped";
    elseif ~isfinite(bpm)
        exclusionReason = "Invalid BPM";
    elseif ~passBPM
        exclusionReason = sprintf('BPM %.2f outside %.2f +/- %.2f', ...
            bpm, targetBPM, bpmTolerance);
    elseif ~isfinite(cycleSD)
        exclusionReason = "No valid complete Ca-transient cycles";
    elseif ~passSD
        exclusionReason = sprintf( ...
            'Pre-normalization Ca-cycle SD %.3f%% exceeds %.3f%%', ...
            cycleSD, maximumCycleSD);
    elseif ~all(passEachDecay)
        labels=["Decay30","Decay75"];
        details=strings(1,nnz(~passEachDecay));next=1;
        for k=find(~passEachDecay)
            if ~isfinite(currentRelativeStd(k))
                details(next)="Invalid "+labels(k)+" STD/mean";
            else
                details(next)=sprintf('%s STD/mean %.4f exceeds %.4f', ...
                    labels(k),currentRelativeStd(k),maximumDecayRelativeStd(k));
            end
            next=next+1;
        end
        exclusionReason=join(details,"; ");
    else
        exclusionReason = "Included";
    end

    result.groupScreened = ~skipFilters;
    result.groupIncluded = keepGroup;
    result.groupCycleSD = cycleSD;
    result.groupCycleSDPercent = cycleSD;
    result.groupCycleSD_RFU = cycleSD_RFU;
    result.groupCycleSDReferenceAmplitude_RFU = referenceAmplitude;
    result.groupCycleSDUnits = '% of median Ca-transient amplitude';
    result.groupCycleSDStage = 'pre-normalization';
    result.groupExclusionReason = char(exclusionReason);
    result.groupFilterTargetBPM = targetBPM;
    result.groupFilterBPMTolerance = bpmTolerance;
    result.groupFilterMaximumCycleSD = maximumCycleSD;
    result.groupDecay30Mean_ms=currentMean(1);result.groupDecay75Mean_ms=currentMean(2);
    result.groupDecay30SD_ms=currentSD(1);result.groupDecay75SD_ms=currentSD(2);
    result.groupDecay30RelativeStd=currentRelativeStd(1);
    result.groupDecay75RelativeStd=currentRelativeStd(2);
    result.groupFilterMaximumDecay30RelativeStd=maximumDecayRelativeStd(1);
    result.groupFilterMaximumDecay75RelativeStd=maximumDecayRelativeStd(2);
    result.groupDecayRelativeStdStage='before interactive cycle screening';
    result.groupDecayRelativeStdUnits='ratio';
    result.groupDecayRelativeStdMethod='within-recording sample SD divided by mean Decay30/Decay75';
    result.cycleScreened = false;
    result.cycleScreeningAudit = table();
    result.selectedBeatMask = true(1, size(result.beatMatrix, 2));
    result = nd2_set_cycle_output(result, "individual");
    result = cand2_refresh_selected_summary(result);
    results{resultIndex} = result;

    recording(row) = string(result.baseName);
    file(row) = string(result.filePath);
    beatRate_bpm(row) = bpm;
    groupCycleSD(row) = cycleSD;
    groupCycleSD_RFU(row) = cycleSD_RFU;
    referenceAmplitude_RFU(row) = referenceAmplitude;
    bpmPass(row) = passBPM;
    sdPass(row) = passSD;
    included(row) = keepGroup;
    reason(row) = exclusionReason;
    decaySD(row,:)=currentSD;decayMean(row,:)=currentMean;
    decayRelativeStd(row,:)=currentRelativeStd;decayPass(row,:)=passEachDecay;
end

targetBPMColumn = repmat(targetBPM, n, 1);
bpmToleranceColumn = repmat(bpmTolerance, n, 1);
maximumCycleSDColumn = repmat(maximumCycleSD, n, 1);
groupCycleSDUnits = repmat("% of median Ca-transient amplitude", n, 1);
groupCycleSDStage = repmat("pre-normalization", n, 1);
report = table(recording, file, beatRate_bpm, groupCycleSD, ...
    groupCycleSD_RFU, referenceAmplitude_RFU, targetBPMColumn, ...
    bpmToleranceColumn, maximumCycleSDColumn, groupCycleSDUnits, ...
    groupCycleSDStage, bpmPass, sdPass, included, reason, ...
    'VariableNames', {'Recording', 'File', 'BeatRate_bpm', ...
    'GroupCycleSD_percent', 'GroupCycleSD_RFU', ...
    'ReferenceAmplitude_RFU', 'TargetBPM', 'BPMTolerance', ...
    'MaximumCycleSD_percent', 'GroupCycleSDUnits', ...
    'GroupCycleSDStage', 'BPMPass', 'SDPass', 'Included', 'Reason'});
report=cand2_complete_filter_report(report);
report.MeanDecay30_ms=decayMean(:,1);report.MeanDecay75_ms=decayMean(:,2);
report.Decay30_SD_ms=decaySD(:,1);report.Decay75_SD_ms=decaySD(:,2);
report.Decay30_STD_over_mean_Decay30=decayRelativeStd(:,1);
report.Decay75_STD_over_mean_Decay75=decayRelativeStd(:,2);
report.MaximumDecay30_STD_over_mean_Decay30=repmat(maximumDecayRelativeStd(1),n,1);
report.MaximumDecay75_STD_over_mean_Decay75=repmat(maximumDecayRelativeStd(2),n,1);
report.Decay30RelativeStdPass=decayPass(:,1);report.Decay75RelativeStdPass=decayPass(:,2);
report.DecayRelativeStdPass=all(decayPass,2);
report.DecayRelativeStdStage(:)="before interactive cycle screening";
end

function [value, valueRFU, referenceAmplitude] = ...
        preNormalizationCycleSD(result)
if ~isfield(result, 'beatMatrixUnnormalized')
    error('CAND2:ReprocessRequired', ...
        'Reprocess the ND2 file before applying Ca group filters.');
end
[value, valueRFU, referenceAmplitude] = ...
    nd2_group_cycle_sd(result.beatMatrixUnnormalized);
end
