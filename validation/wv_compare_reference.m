function result=wv_compare_reference(project,folder,peakToleranceFrames)
%WV_COMPARE_REFERENCE Create blank reference forms or compare a trusted project.
% Two arguments create templates. A third argument runs a frozen comparison.
arguments
    project (1,1) string
    folder (1,1) string
    peakToleranceFrames (1,1) double {mustBeFinite,mustBeNonnegative,mustBeInteger} = 0
end
s=nd2_load_viewer_session(project,"auto");
n=numel(s.files);
if n==0,error('WV:NoRecordings','The project contains no recordings.');end
ca=strcmpi(s.analysisMode,'calcium');
rm=["FrameInterval_ms","ROIPercent","Polarity","F0_RFU","Detected","Excluded","DiscardedBeats"];
bm=["PeakFrame","Peak_s","Onset_s","Alignment_s","UPD_ms","Amplitude_RFU","BaselineAtPeak_RFU"];
if ca
    bm=[bm,"Decay30_ms","Decay50_ms","Decay75_ms","AUC_RFU_s"];
    % Retain compatibility with frozen forms from before CK1.
    if nargin<3 || contains(string(fileread(fullfile(folder,'beats.csv'))),'CaTD30_ms')
        bm=[bm string(wv_ca_metrics())];
    end
else
    bm=[bm,"APD30_ms","APD50_ms","APD80_ms","APD90_ms"];
end
metrics=[rm,bm];
id=(1:n)';
names=strings(n,1);
for k=1:n
    [~,stem,ext]=fileparts(string(s.files{k}));
    names(k)=stem+ext;
end
if numel(unique(lower(names)))~=n
    error('WV:DuplicateFile','Use unambiguous recording names or separate projects for duplicate filenames.');
end
key=table(id,names,repmat(string(s.analysisMode),n,1),'VariableNames',{'ID','Recording','Mode'});
recFile=fullfile(folder,'recordings.csv');
beatFile=fullfile(folder,'beats.csv');
limitsFile=fullfile(folder,'limits.csv');
if nargin<3
    if isfolder(folder)||isfile(folder),error('WV:ExistingForms','Choose a new reference folder.');end
    mkdir(folder)
    writetable([key,array2table(nan(n,numel(rm)),'VariableNames',cellstr(rm))],recFile);
    writetable(array2table(zeros(0,1+numel(bm)),'VariableNames',cellstr(["ID",bm])),beatFile);
    writetable(table(metrics',nan(numel(metrics),1),'VariableNames',{'Metric','AbsTolerance'}),limitsFile);
    result=key;
    return
end
out=fullfile(folder,'comparison');
if isfolder(out)||isfile(out),error('WV:ExistingComparison','Use a new copy of the frozen forms.');end
ref=readForm(recFile,["ID","Recording","Mode",rm],["Recording","Mode"]);
beats=readForm(beatFile,["ID",bm],strings(0,1));
limits=readForm(limitsFile,["Metric","AbsTolerance"],"Metric");
ref=sortrows(ref,'ID');
if ~isequal(ref(:,1:3),key) || ~isequal(limits.Metric,metrics') || ...
        any(limits.AbsTolerance<0 | isinf(limits.AbsTolerance)) || ...
        any(~ismember(beats.ID,id)) || any(~isfinite(beats.PeakFrame) | beats.PeakFrame<1 | mod(beats.PeakFrame,1)~=0)
    error('WV:ReferenceMismatch','Check recording identity, mode, metric order, frame numbers and tolerances.');
end
if any(~isnan(ref.Polarity) & ~ismember(ref.Polarity,[-1 1])) || ...
        any(~isnan(ref.Excluded) & ~ismember(ref.Excluded,[0 1])) || ...
        any(ref.ROIPercent<0 | ref.ROIPercent>100) || any(ref.FrameInterval_ms<=0)
    error('WV:InvalidReference','Check polarity, inclusion, ROI coverage and timing.');
end
maskStats=nan(n,4);
records=cell(n,1);
matches=cell(n,1);
for k=1:n
    r=s.results{k};
    b=beats(beats.ID==k,:);
    if height(b)~=ref.Detected(k) || numel(unique(b.PeakFrame))~=height(b)
        error('WV:ReferenceBeats','ID %d needs one distinct peak frame per reference beat. Set Detected explicitly.',k);
    end
    obs=nan(1,numel(rm));pv=nan(0,numel(bm));
    state="Processed";
    if isempty(r)
        state="Unprocessed";
        if ~isempty(s.errors{k}),state="Failed";end
    else
        if ~all(isfield(r,{'traceNormalizationEnabled','acquisitionTime_s','alignmentBeatIndices', ...
                'alignmentReferenceTimes','sourceFrameIndices','selectedBeatMask','groupIncluded','roiMask'}))
            error('WV:MissingProvenance','Reprocess ID %d with the current software before comparison.',k);
        end
        if ~ca && apnd2_measurement_recipe(r)~="lab_v1_1_0"
            error('WV:ReferenceRecipe','Use lab v1 AP measurements for this comparison.');
        end
        maskFile=fullfile(folder,sprintf('mask_%04d.png',k));
        if isfile(maskFile)
            mask=imread(maskFile);
            if ~ismatrix(mask)||~isequal(size(mask),size(r.roiMask)) || ...
                    any(~ismember(double(mask(:)),[0 1 255 65535]))||~any(mask(:))
                error('WV:ReferenceMask','Use a nonempty binary grayscale mask matching the source dimensions for ID %d.',k);
            end
            mask=mask>0;
            common=nnz(mask & r.roiMask);
            maskStats(k,:)=[nnz(mask),nnz(r.roiMask),common,2*common/(nnz(mask)+nnz(r.roiMask))];
        end
        if r.traceNormalizationEnabled
            error('WV:ReferenceScale','ID %d uses whole-trace normalization. Use unscaled RFU for this protocol.',k);
        end
        if any(b.PeakFrame>numel(r.acquisitionTime_s))
            error('WV:ReferenceFrame','Reference peak beyond the recording for ID %d.',k);
        end
        a=r.perBeat;count=height(a);
        retained=nnz(r.selectedBeatMask);
        excluded=~r.groupIncluded || retained==0;
        if excluded,retained=0;end
        obs=[1000*r.frameIntervalSeconds,r.info.roiPercent,r.polarity,r.f0_RFU,count,double(excluded),count-retained];
        align=nan(count,1);
        align(r.alignmentBeatIndices)=r.alignmentReferenceTimes;
        if ca
            amp=a.CaAmplitude_RFU;
        else
            amp=a.Amplitude_RFU;
        end
        pv=[reshape(r.sourceFrameIndices(a.PeakIndex),[],1),a.PeakTime_s,a.OnsetTime_s,align, ...
            a.Upstroke_ms,amp,reshape(r.baseline(a.PeakIndex),[],1),a{:,cellstr(bm(8:end))}];
    end
    candidates=abs(b.PeakFrame-pv(:,1)')<=peakToleranceFrames;
    % A match must be unique in both directions. Never choose a convenient tie.
    one=candidates & sum(candidates,2)==1 & sum(candidates,1)==1;
    measured=nan(height(b),numel(bm));
    [bi,pi]=find(one);
    measured(bi,:)=pv(pi,:);
    nr=numel(rm);
    records{k}=[compare(k,0,rm,ref{k,cellstr(rm)},obs,limits.AbsTolerance(1:nr)); ...
        compare(k,b.PeakFrame,bm,b{:,cellstr(bm)},measured,limits.AbsTolerance(nr+1:end))];
    matches{k}=table(k,state,height(b),size(pv,1),numel(pi),nnz(~any(candidates,2)), ...
        nnz(any(candidates,2) & ~any(one,2)),nnz(~any(candidates,1)),nnz(any(candidates,1) & ~any(one,1)), ...
        'VariableNames',{'ID','State','ReferenceBeats','SoftwareBeats','Matched','Missing','AmbiguousReference','Extra','AmbiguousSoftware'});
end
result=vertcat(records{:});
stats=cell(numel(metrics),1);
for j=1:numel(metrics)
    sel=result.Metric==metrics(j);
    d=result.Error(sel & isfinite(result.Error));
    stats{j}=table(metrics(j),nnz(sel),numel(d),mean(d),mean(abs(d)),sqrt(mean(d.^2)), ...
        nnz(sel & result.Decision=="Within"),nnz(sel & result.Decision=="Outside"), ...
        'VariableNames',{'Metric','Rows','Compared','Bias','MAE','RMSE','Within','Outside'});
end
mkdir(out);
writetable(result,fullfile(out,'differences.csv'));
writetable([key,array2table(maskStats,'VariableNames',{'ReferencePixels','SoftwarePixels', ...
    'IntersectionPixels','Dice'})],fullfile(out,'roi_overlap.csv'));
for k=find(isfinite(maskStats(:,4)))'
    copyfile(fullfile(folder,sprintf('mask_%04d.png',k)),out);
end
writetable(vertcat(matches{:}),fullfile(out,'matching.csv'));
writetable(vertcat(stats{:}),fullfile(out,'summary.csv'));
for src=[recFile,beatFile,limitsFile],copyfile(src,out);end
meta=struct('software',wv_version(),'mode',s.analysisMode,'peakToleranceFrames',peakToleranceFrames, ...
    'analysisSetup',s.analysisSetup.extraction, ...
    'matching','Unique in both directions using original one-based peak frames', ...
    'error','Software minus reference. Missing and ambiguous observations never pass.');
wv_write_json(fullfile(out,'protocol.json'),meta);
end

function t=readForm(path,columns,textNames)
opts=detectImportOptions(path,'VariableNamingRule','preserve','Delimiter',',');
if ~isequal(string(opts.VariableNames),columns)
    error('WV:ReferenceColumns','Use the original headers in %s.',path);
end
opts=setvartype(opts,cellstr(columns),'string');
t=readtable(path,opts);
for field=columns(~ismember(columns,textNames))
    raw=strip(t.(field));values=str2double(raw);
    if ~isreal(values)||any(~ismissing(raw) & strlength(raw)>0 & ~strcmpi(raw,"NaN") & ~isfinite(values))
        error('WV:ReferenceNumber','Invalid numeric value in %s.',field);
    end
    t.(field)=values;
end
end

function t=compare(id,peaks,metrics,reference,observed,limits)
n=numel(reference);
tol=repmat(limits(:),size(reference,1),1);
actual=reshape(observed',[],1);ref=reshape(reference',[],1);
delta=actual-ref;
decision=repmat("NoLimit",n,1);
eligible=isfinite(delta)&isfinite(tol);
decision(eligible & abs(delta)<=tol)="Within";
decision(eligible & abs(delta)>tol)="Outside";
decision(~isfinite(actual))="MissingSoftware";
decision(~isfinite(ref))="NoReference";
t=table(repmat(id,n,1),reshape(repelem(peaks(:),numel(metrics)),[],1),repmat(metrics',size(reference,1),1), ...
    ref,actual,delta,tol,decision,'VariableNames', ...
    {'ID','ReferencePeakFrame','Metric','Reference','Software','Error','AbsTolerance','Decision'});
end
