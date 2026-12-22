function [summary,detail,key]=wv_compare_compiled(session,book,folder)
%WV_COMPARE_COMPILED Compare pre-screening recording means with legacy tables.
% Inputs are a viewer snapshot or trusted project path, XLSX and new folder.
% No beat-level truth or acceptance criteria can be inferred from row means.
arguments
    session
    book (1,1) string
    folder (1,1) string
end
if ~isstruct(session),session=nd2_load_viewer_session(session,"auto");end
if isfolder(folder)||isfile(folder),error('WV:Exists','Choose a new comparison folder.');end
ca=strcmpi(session.analysisMode,'calcium');
if ca
    suffix="_amp5";metrics=["Ca_Amp","Decay30","Decay50","Decay75","UPD","BPM","AUC","f0","delF_f0"];
    fields=["CaAmplitude_RFU","Decay30_ms","Decay50_ms","Decay75_ms","Upstroke_ms"];
    units=["RFU","ms","ms","ms","ms","bpm","RFU s","RFU","ratio"];
else
    suffix="_amp20";metrics=["Amp","APD30","APD50","APD80","APD90","UPD","BPM","f0","delF_f0"];
    fields=["Amplitude_RFU","APD30_ms","APD50_ms","APD80_ms","APD90_ms","Upstroke_ms"];
    units=["RFU","ms","ms","ms","ms","ms","bpm","RFU","ratio"];
end
if ~isfile(book)||~endsWith(lower(book),".xlsx")
    error('WV:Workbook','Select a compiled .xlsx reference workbook.');
end
cells=readcell(book,'Sheet',1,'UseExcel',false);
if size(cells,1)<2,error('WV:Workbook','The first worksheet has no reference rows.');end
headers=strip(string(cells(1,:)));required=["Row",metrics];
[found,col]=ismember(required,headers);
if ~all(found)||any(arrayfun(@(x)nnz(headers==x)~=1,required))
    error('WV:Workbook','Choose the matching AP or Ca workbook with unique Row and measurement headers.');
end
names=strip(string(cells(2:end,col(1))));
if any(ismissing(names)|~endsWith(names,suffix,'IgnoreCase',true)|strlength(names)<=strlength(suffix))
    error('WV:RowID','Every Row must end in %s and have a recording name.',suffix);
end
refs=extractBefore(names,strlength(names)-strlength(suffix)+1);
[~,stem]=fileparts(string(session.files(:)));
if numel(unique(lower(refs)))~=numel(refs)||numel(unique(lower(stem)))~=numel(stem)
    error('WV:DuplicateFile','Recording stems must be unique on each side. Separate repeated filenames first.');
end
[matched,idx]=ismember(lower(refs),lower(stem));
if ~any(matched),error('WV:NoMatch','No recording names match. Check the project and reference workbook.');end
n=numel(refs);p=numel(metrics);
reference=nan(n,p);current=reference;historical=reference;
state=repmat("Reference only",n,1);beats=nan(n,1);oldCount=beats;
for k=1:n
    for j=1:p
        val=cells{k+1,col(j+1)};
        if isempty(val)||all(ismissing(val),'all'),continue;end
        if ischar(val)||isstring(val)
            if any(strcmpi(strip(string(val)),["","NaN","N/A"])),continue;end
            val=str2double(val);
        end
        if ~isnumeric(val)||~isscalar(val)||~isfinite(val)
            error('WV:Value','Check row %d, column %s. Expected a number or blank.',k+1,metrics(j));
        end
        reference(k,j)=val;
    end
    if ~matched(k),continue;end
    r=session.results{idx(k)};
    if isempty(r),state(k)="Unprocessed";continue;end
    if ~isfield(r,'traceNormalizationEnabled')||r.traceNormalizationEnabled|| ...
            (~ca && apnd2_measurement_recipe(r)~="lab_v1_1_0")|| ...
            (ca && (~isfield(r,'preFraction')||abs(r.preFraction-.05)>1e-9))
        error('WV:Recipe','Use unscaled lab v1 AP or 5%% onset Ca recordings for comparison.');
    end
    a=r.perBeat;beats(k)=height(a);state(k)="Compared";
    if isempty(a),state(k)="No measured beats";end
    for j=1:numel(fields)
        current(k,j)=mean(a.(fields(j)),'omitnan');
    end
    if height(a)>1
        current(k,metrics=="BPM")=60/mean(diff(a.PeakTime_s));
    end
    current(k,end-1:end)=[r.f0_RFU mean(a.Amplitude_dFF,'omitnan')];
    if ca
        current(k,7)=mean(a.AUC_RFU_s,'omitnan');
        if isfield(r,'acquisitionTime_s') && numel(r.acquisitionTime_s)>1
            stepMs=1000*diff(r.acquisitionTime_s(1:2));
            if isfinite(stepMs) && stepMs>0 && ~isempty(a)
                frames=round(a{:,cellstr(fields(2:5))}/(1000*r.frameIntervalSeconds));
                historical(k,2:5)=round(mean(frames,1,'omitnan')*stepMs);
            end
        end
    else
        [historical(k,1:7),oldCount(k)]=wv_amp20_comparison(r);
    end
end
extra=stem(~ismember(lower(stem),lower(refs)));
blank=nan(numel(extra),1);
key=table([refs;extra],[(2:n+1)';blank],[state;repmat("Viewer only",numel(extra),1)], ...
    [beats;blank],[oldCount;blank],'VariableNames',{'Recording','ReferenceRow','State','ViewerBeats','Amp20Beats'});
toCol=@(x)reshape(x.',[],1);
detail=table(repelem(refs,p,1),repelem((2:n+1)',p,1),repmat(metrics',n,1),repmat(units',n,1), ...
    toCol(reference),toCol(current),toCol(current-reference),toCol(historical),toCol(historical-reference), ...
    'VariableNames',{'Recording','ReferenceRow','Metric','Unit','Reference','Viewer','ViewerMinusReference', ...
    'HistoricalCheck','HistoricalMinusReference'});
summary=table();
for recipe=["Viewer","HistoricalCheck"]
    for j=1:p
        if recipe=="HistoricalCheck" && ((ca && ~ismember(j,2:5))||(~ca && j>7)),continue;end
        delta=detail.(recipe)(detail.Metric==metrics(j))-reference(:,j);
        x=delta(isfinite(delta));
        if isempty(x),largest=NaN;else,largest=max(abs(x));end
        row=table(recipe,metrics(j),units(j),n,numel(x),mean(x),mean(abs(x)),median(abs(x)), ...
            sqrt(mean(x.^2)),largest,'VariableNames',{'Method','Metric','Unit','ReferenceRows','Pairs', ...
            'Bias','MAE','MedianAbsoluteDifference','RMSE','MaxAbsoluteDifference'});
        summary=[summary;row]; %#ok<AGROW>
    end
end
[ok,msg]=mkdir(folder);
if ~ok||~isempty(msg),error('WV:Output','Cannot create comparison folder. %s',msg);end
writetable(key,fullfile(folder,'recordings.csv'));
writetable(detail,fullfile(folder,'paired_values.csv'));
writetable(summary,fullfile(folder,'summary.csv'));
wv_write_json(fullfile(folder,'methods.json'),struct('software',wv_version(),'mode',session.analysisMode, ...
    'suffix',suffix,'matchedNames',nnz(matched),'viewerOnly',numel(extra), ...
    'scope','All measured beats before screening. File means, no acceptance criteria.', ...
    'historicalCheck','Diagnostic only. First interval and rounded durations. AP uses amp20 with discrete crossings. Ca reuses detected beats. No historical AUC reconstruction.', ...
    'interpretation','Viewer minus reference. Different definitions can cause systematic differences. Review unmatched recordings and missing pairs.'));
end


