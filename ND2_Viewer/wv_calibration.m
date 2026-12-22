function folder=wv_calibration(results,grouping,outputDirectory,mode)
%WV_CALIBRATION Long-form selected curves, source measurements and conditions.
% No implicit unit conversion, interpolation, smoothing or physiological fitting.
arguments
    results (1,:) cell
    grouping (1,1) struct
    outputDirectory (1,1) string
    mode (1,1) string {mustBeMember(mode,["ap","calcium"])}
end
n=numel(results);
if n==0 || numel(grouping.labels)~=n
    error('WV:MissingLabels','Provide one final group path per retained recording.');
end
folder=fullfile(outputDirectory,'Calibration');
if isfolder(folder),error('WV:ExistingCalibration','Choose a new directory for calibration data.');end
metadata=wv_environment();
metadata.schema='waveform-viewer.calibration/1.0';
metadata.analysisMode=mode;
metadata.timeUnit='ms relative to the alignment reference';
metadata.signal='Processed fluorescence. Optical measurements require an observation model.';
metadata.missing='NaN or empty cell';
metadata.files=cell(n,1);
records=cell(n,1);
features=cell(n,1);
for k=1:n
    r=results{k};
    isCa=isfield(r,'analysisType') && strcmpi(r.analysisType,'calcium');
    if isCa~=(mode=="calcium")
        error('WV:ModeMismatch','Each recording must match the requested analysis mode.');
    end
    t=r.beatTime(:)*1000;
    y=r.selectedBeatMatrix;
    selected=find(r.selectedBeatMask(:));
    source=selected;
    if isfield(r,'alignmentBeatIndices'),source=reshape(r.alignmentBeatIndices(selected),[],1);end
    if isempty(source) || any(~isfinite(source) | source<1 | source>height(r.perBeat) | source~=fix(source)) || ...
            numel(t)<2 || any(~isfinite(t)) || any(diff(t)<=0) || size(y,1)~=numel(t) || ...
            any(~isfinite(y),'all') || isempty(y)
        error('WV:InvalidCurve','Recording %d has incomplete cycle data or invalid time coordinates.',k);
    end
    aggregation=string(r.cycleOutputMode);
    if (aggregation=="individual" && size(y,2)~=numel(source)) || ...
            (aggregation=="per_file_mean" && size(y,2)~=1) || ...
            ~ismember(aggregation,["individual","per_file_mean"])
        error('WV:InvalidCurveCount','Check the output mode and selected cycles in recording %d.',k);
    end
    units="normalized";
    if isCa
        if cand2_output_info(r)=="rfu",units="RFU";end
        fields=["Decay30_ms","Decay50_ms","Decay75_ms","Upstroke_ms"];
        recipe="legacy_calcium";
    else
        fields=["APD30_ms","APD50_ms","APD80_ms","APD90_ms","Upstroke_ms"];
        recipe=apnd2_measurement_recipe(r);
        if recipe~="lab_v1_1_0"
            error('WV:UnknownRecipe','Reprocess older AP data with lab v1.1.0 before calibration export.');
        end
    end
    data=r.perBeat(source,cellstr(fields));
    data.Properties.VariableNames{end}='OnsetToPeak_ms';
    if isCa
        [checks,reviewed]=wv_ca_onset_status(r);
        data.OnsetReview=checks(source);
        data.ReviewedUPD_ms=reviewed(source);
        for key=[wv_ca_metrics() {'TauR2','TauNRMSE','CaOnset5_s','Rise10_s','Rise90_s'}]
            name=key{1};
            data.(name)=nan(numel(source),1);
            if ismember(name,r.perBeat.Properties.VariableNames)
                data.(name)=r.perBeat.(name)(source);
            end
        end
        for name=["KineticsQC","TauStatus"]
            data.(name)=repmat("Unavailable",numel(source),1);
            if ismember(name,r.perBeat.Properties.VariableNames)
                data.(name)=r.perBeat.(name)(source);
            end
        end
    end
    curve=(1:numel(source))';
    if aggregation=="per_file_mean",curve(:)=1;end
    features{k}=[table(repmat(k,numel(source),1),curve,source, ...
        'VariableNames',{'RecordingID','Curve','SourceBeat'}),data];
    records{k}=table(k,string(r.baseName),string(grouping.labels(k)),recipe, ...
        string(r.alignmentMethod),aggregation,units,numel(source),size(y,2), ...
        r.frameRate_Hz,r.summary.beatRate_bpm,wv_qc(r), ...
        'VariableNames',{'RecordingID','Recording','Group','Method','Alignment', ...
        'Aggregation','SignalUnit','RetainedBeats','Curves','SamplingRate_Hz','BPM','Review'});
    entry=struct('RecordingID',k);
    for key={'options','processingOptions','metricDefinitions','traceNormalizationEnabled', ...
            'traceNormalizationScaleRFU','software','temporalFilterMethod','alignmentDefinition'}
        if isfield(r,key{1}),entry.(key{1})=r.(key{1});end
    end
    if isfield(r,'info')
        for key={'timeSource','bioFormatsVersion','series','channel','zPlane','roiMode'}
            if isfield(r.info,key{1}),entry.(key{1})=r.info.(key{1});end
        end
    end
    metadata.files{k}=entry;
end
recordings=vertcat(records{:});
beats=vertcat(features{:});
if numel(unique(recordings.SignalUnit))>1 || numel(unique(recordings.Alignment))>1 || ...
        numel(unique(recordings.Aggregation))>1
    error('WV:IncompatibleCurves','Use matching units, alignment and aggregation for calibration.');
end
mkdir(folder);
writetable(recordings,fullfile(folder,'recordings.csv'));
writetable(beats,fullfile(folder,'beats.csv'));
% Bound memory use to one recording. Curve IDs are local to RecordingID.
file=fullfile(folder,'waveforms.csv');
for k=1:n
    r=results{k};
    y=r.selectedBeatMatrix;
    [m,p]=size(y);
    samples=table(repmat(k,m*p,1),repelem((1:p)',m,1), ...
        repmat(r.beatTime(:)*1000,p,1),y(:), ...
        'VariableNames',{'RecordingID','Curve','Time_ms','Signal'});
    if k==1,writetable(samples,file);else,writetable(samples,file,'WriteMode','append');end
end
wv_write_json(fullfile(folder,'metadata.json'),metadata);
end
