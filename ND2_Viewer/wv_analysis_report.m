function report=wv_analysis_report(folder,s,indices,labels,failures)
%WV_ANALYSIS_REPORT Export recorded decisions without rerunning screening.
folder=string(folder);
target=fullfile(folder,'Redacted');
if isfolder(target) || isfile(target)
    error('WV:RedactedFolder','Use a fresh batch folder to avoid mixing reports.');
end
labels=string(labels(:));
n=numel(s.files);
assert(numel(labels)==n && numel(s.results)==n,'Each recording needs a group and a result slot.');
keep=false(n,1);keep(indices)=true;
setup=s.analysisSetup;
report=struct();
report.schemaVersion=1;
report.software=wv_environment();
report.citation=wv_citation(report.software);
report.exportedUTC=char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm:ss'));
report.mode=s.analysisMode;
report.setup=setup;
report.exportGrouping=s.exportGrouping;
report.exportOptions=getField(s,'exportOptions',struct());
report.sourceArchives=getField(s,'sourceArchives',strings(0,1));
report.sourceProjects=getField(s,'sourceProjects',{});
report.screening=[];
if ~isempty(s.groupScreeningReport),report.screening=table2struct(s.groupScreeningReport);end
report.manualCode='Step*_manual: 1 = keep, -1 = exclude, 0 = automatic, null = not evaluated.';
report.missingValues='Unavailable or nonfinite numbers are null. See retention.limitMode for uncapped analyses.';
names=["Correlation","Shape error","Pre-upstroke level","Tail level","Roughness","APD30","APD50","APD80"];
if strcmpi(s.analysisMode,'calcium'),names(6:8)=["Decay30","Decay50","Decay75"];end
report.enabledMethods=names(nd2_cycle_selection_flags(getField(setup,'cycleSelectionMethods',[]),s.analysisMode));
report.counts=struct('initial',n,'retained',nnz(keep),'excluded',0,'failed',0,'unprocessed',0, ...
    'manualDecisions',0,'individualExportFailures',failures);
rows=cell(n,1);
for k=1:n
    r=s.results{k};
    row=struct('file',s.files{k},'group',labels(k),'retained',keep(k),'decision',"", ...
        'reason',"",'manualKeep',0,'manualExclude',0,'intervalMs',NaN,'retainedCycles',0);
    if isempty(r)
        if isempty(s.errors{k})
            row.decision="Unprocessed";report.counts.unprocessed=report.counts.unprocessed+1;
        else
            row.decision="Failed";row.reason=string(s.errors{k});report.counts.failed=report.counts.failed+1;
        end
    else
        row.qualityReview=wv_qc(r);
        row.f0=getField(r,'f0_RFU',NaN);
        if isfield(r,'minimumIndices') && ~isempty(r.minimumIndices)
            row.f0ReferenceIndex=r.minimumIndices(1);
        end
        if strcmpi(s.analysisMode,'calcium') && isfield(r,'perBeat')
            [row.onsetReview,row.reviewedUPD_ms]=wv_ca_onset_status(r);
            if isfield(r,'summary') && isfield(r.summary,'Tau_ms')
                for fieldName=wv_ca_metrics()
                    key=fieldName{1};
                    row.experimentalCK1.(key)=r.summary.(key);
                    row.experimentalCK1.([key '_N'])=r.summary.([key '_N']);
                end
                row.experimentalCK1.KineticsReview_N=r.summary.KineticsReview_N;
            end
        end
        row.intervalMs=1000*getField(r,'frameIntervalSeconds',NaN);
        row.processedUTC=getField(r,'processedUTC','Unknown');
        for field={'software','info','options','alignmentMethod','analysisMethod','polarityLabel', ...
                'importedSelectionLocked','selectedBeatMask','cycleOutputMode','metricDefinitions', ...
                'peakAudit','timingAudit','temporalFilterMethod','derivativeMethod','cycleAggregationMethod','alignmentDefinition'}
            if isfield(r,field{1}),row.(field{1})=r.(field{1});end
        end
        if isfield(r,'caOnsetReview') && isfield(r.caOnsetReview,'savedUTC')
            row.onsetReviewSavedUTC=r.caOnsetReview.savedUTC;
        end
        valid=all(isfinite(r.beatMatrix),1);
        row.alignedCycles=size(r.beatMatrix,2);
        if keep(k)
            row.decision="Retained";
            mask=getField(r,'selectedBeatMask',true(size(valid)));
            row.retainedCycles=nnz(valid & logical(mask(:)'));
        else
            row.decision="Excluded";
            row.reason=string(nd2_workbook_exclusion_reason(r,valid));
            report.counts.excluded=report.counts.excluded+1;
        end
        if isfield(r,'cycleScreeningAudit') && istable(r.cycleScreeningAudit)
            audit=r.cycleScreeningAudit;
            cols=endsWith(audit.Properties.VariableNames,'_manual');
            if any(cols)
                codes=audit{:,cols};
                row.manualKeep=nnz(codes>0);row.manualExclude=nnz(codes<0);
            end
            row.audit=table2struct(audit);
        end
    end
    rows{k}=row;
    report.counts.manualDecisions=report.counts.manualDecisions+row.manualKeep+row.manualExclude;
end
report.recordings=rows;
alignment=strings(0,1);
for k=reshape(indices,1,[])
    alignment(end+1,1)=string(getField(rows{k},'alignmentMethod','Unknown')); %#ok<AGROW>
end
report.retainedAlignment=unique(alignment,'stable');
groups=unique(labels,'stable');
report.groups=cell(numel(groups),1);
for j=1:numel(groups)
    members=labels==groups(j);
    report.groups{j}=struct('name',groups(j),'initial',nnz(members),'retained',nnz(members & keep));
end
wv_write_json(fullfile(folder,'Analysis_Report.json'),report);
writePDF(fullfile(folder,'Analysis_Report.pdf'),report);
% Keep the full report and source log local. Never copy arbitrary log lines.
[summary,lines]=wv_redacted_report(report);
[ok,msg,id]=mkdir(target);
if ~ok || ~isempty(id)
    error('WV:RedactedFolder','Use a fresh batch folder for redacted output. %s',msg);
end
wv_write_json(fullfile(target,'Analysis_Summary.json'),summary);
renderPDF(fullfile(target,'Analysis_Summary.pdf'),summary,lines);
writeLogSummary(fullfile(target,'Processing_Summary.txt'),summary.counts);
end

function writeLogSummary(path,c)
[fid,msg]=fopen(path,'w','n','UTF-8');
if fid<0,error('WV:SummaryWrite','Cannot write the processing summary. %s',msg);end
guard=onCleanup(@()fclose(fid));
fprintf(fid,'Waveform Viewer | Redacted processing summary\n');
fprintf(fid,'Final counts only. Messages and file identifiers are omitted.\n');
fprintf(fid,'Initial recordings: %d\nRetained: %d\nExcluded: %d\n',c.initial,c.retained,c.excluded);
fprintf(fid,'Failed: %d\nUnprocessed: %d\nIndividual export failures: %d\n', ...
    c.failed,c.unprocessed,c.individualExportFailures);
[msg,code]=ferror(fid);
if code~=0,error('WV:SummaryWrite','Cannot write the processing summary. %s',msg);end
end

function value=getField(s,name,fallback)
value=fallback;
if isfield(s,name),value=s.(name);end
end

function writePDF(path,r)
a=r.setup;e=a.extraction;c=r.counts;
% Older archives can omit fields. Never infer a historical parameter from a new default.
for key={'Series','Channel','ZPlane','SpatialMedianDimension','SpatialGaussianDimension', ...
        'SpatialGaussianSigma','SpatialGaussianPasses','MedianWindowFrames','BaselineOrder','BaselineThreshold'}
    if ~isfield(e,key{1}),e.(key{1})=NaN;end
end
normalization="Unknown";
if isfield(e,'NormalizeFullTrace'),normalization=string(logical(e.NormalizeFullTrace));end
enabled="None";
if ~isfield(a,'cycleSelectionMethods'),enabled="Unknown";end
if ~isempty(r.enabledMethods),enabled=join(r.enabledMethods,", ");end
cap="Unknown";
if strcmp(getField(a.retention,'limitMode',''),'maximum'),cap=string(a.retention.maximumPerRecording);end
if strcmp(getField(a.retention,'limitMode',''),'all'),cap="All";end
filters="Skipped";
if ~getField(a,'skipPreliminaryFilters',false)
    filters=string(sprintf('Target %.4g +/- %.4g BPM',getField(a,'targetBPM',NaN),getField(a,'bpmTolerance',NaN)));
    if strcmpi(r.mode,'calcium')
        filters=filters+sprintf(' | Cycle SD %.4g%% | Decay30/75 SD/mean %s', ...
            getField(a,'maximumCycleSD',NaN),mat2str(getField(a,'maximumDecayRelativeStd',[])));
    else
        filters=filters+" | APD30/50/80/90 SD/mean "+mat2str(getField(a,'maximumAPDRelativeStd',[]));
    end
end
lines=["#Analysis overview"
    "Exported "+string(r.exportedUTC)+" UTC   |   "+upper(string(r.mode))+"   |   "+string(r.software.platform)
    string(sprintf('%d initial   /   %d retained   /   %d excluded   /   %d failed   /   %d unprocessed', ...
        c.initial,c.retained,c.excluded,c.failed,c.unprocessed))
    string(sprintf('%d manual screening decisions   |   %d individual export failures',c.manualDecisions,c.individualExportFailures))
    "#Workspace settings"
    "ROI: "+string(getField(e,'ROIMode','Unknown'))+"   |   Polarity: "+string(getField(e,'Polarity','Unknown'))+"   |   Series / channel / Z: "+ ...
        string(e.Series)+" / "+string(e.Channel)+" / "+string(e.ZPlane)
    string(sprintf('Spatial median %d px | Gaussian %d px, sigma %g, %d passes | Temporal median %d frames', ...
        e.SpatialMedianDimension,e.SpatialGaussianDimension,e.SpatialGaussianSigma,e.SpatialGaussianPasses,e.MedianWindowFrames))
    string(sprintf('Baseline: backcor (%s), order %d, threshold %g | Full-trace normalization: %s', ...
        getField(e,'BaselineMethod','Unknown'),e.BaselineOrder,e.BaselineThreshold,normalization))
    "Alignment: "+join(r.retainedAlignment,", ")+"   |   Cycle limit: "+cap+"   |   Output: "+string(getField(a.retention,'outputMode','Unknown'))
    "Preliminary filters: "+filters
    "Cycle screening: "+enabled
    "Imported settings may differ. See Analysis_Report.json for details."
    "#Groups   /   retained of initial"];
if strcmpi(r.mode,'calcium')
    lines=[lines(1:end-1); "Review Ca onset markers before reporting UPD. Use confirmed beats only."; lines(end)];
end
pos=numel(lines);
lines(pos+1:pos+numel(r.groups)+1+4*numel(r.recordings))="";
for k=1:numel(r.groups)
    g=r.groups{k};
    pos=pos+1;lines(pos)=g.name+"   |   "+string(g.retained)+" of "+string(g.initial);
end
pos=pos+1;lines(pos)="#Recording decisions";
for k=1:numel(r.recordings)
    x=r.recordings{k};
    [~,name,ext]=fileparts(x.file);
    line=string(k)+". "+string(name)+string(ext)+"  |  "+x.group+"  |  "+x.decision;
    if isfinite(x.intervalMs),line=line+sprintf('  |  %.5g ms/frame',x.intervalMs);end
    if isfield(x,'processedUTC') && ~strcmp(x.processedUTC,'Unknown')
        line=line+"  |  Processed "+string(x.processedUTC)+" UTC";
    end
    if x.retained,line=line+"  |  "+string(x.retainedCycles)+" cycles";end
    if x.manualKeep+x.manualExclude>0
        line=line+sprintf('  |  Manual keep %d, exclude %d',x.manualKeep,x.manualExclude);
    end
    pos=pos+1;lines(pos)=line;
    if x.retained && isfield(x,'experimentalCK1')
        d=x.experimentalCK1;
        pos=pos+1;
        lines(pos)=sprintf(['    Experimental (ms)  CaTD30/50/75 %.2f / %.2f / %.2f  |  ' ...
            'Rise 10-90%% %.2f  |  Tau %.2f  |  Review %d beats'], ...
            d.CaTD30_ms,d.CaTD50_ms,d.CaTD75_ms,d.Rise10_90_ms,d.Tau_ms,d.KineticsReview_N);
    end
    if isfield(x,'qualityReview') && x.qualityReview~="No flags"
        pos=pos+1;lines(pos)="    Review: "+x.qualityReview;
    end
    if strlength(x.reason)>0,pos=pos+1;lines(pos)="    "+x.reason;end
end
renderPDF(path,r,lines(1:pos));
end

function renderPDF(path,r,lines)
% Fixed line width, page breaks and literal text keep long paths readable.
body=strings(0,1);
for i=1:numel(lines)
    line=regexprep(lines(i),'[\r\n\t]',' ');
    while strlength(line)>88
        splitAt=find(char(extractBefore(line,89))==' ',1,'last');
        if isempty(splitAt) || splitAt<40,splitAt=88;end
        body(end+1,1)=extractBefore(line,splitAt+1); %#ok<AGROW>
        line="    "+extractAfter(line,splitAt);
    end
    body(end+1,1)=line; %#ok<AGROW>
end
f=figure('Visible','off','Color','w','Units','pixels','Position',[40 40 820 1080], ...
    'MenuBar','none','ToolBar','none','HandleVisibility','off');
guard=onCleanup(@()delete(f));
ax=axes(f,'Position',[0 0 1 1],'Visible','off','XLim',[0 1],'YLim',[0 1]);
pages=ceil(numel(body)/45)+1;
for page=1:pages
    cla(ax);
    % Keep the page size and margins stable when exportgraphics crops to content.
    rectangle(ax,'Position',[0 0 1 1],'FaceColor','w','EdgeColor','none');
    text(ax,.05,.955,'Waveform Viewer    /    Analysis report','FontSize',17, ...
        'FontWeight','bold','Color',[.08 .19 .33]);
    text(ax,.05,.919,sprintf('Version %s     |     For research use only     |     %d / %d', ...
        r.software.version,page,pages),'FontSize',10,'Color',[.32 .41 .52]);
    if page==pages
        drawCitation(ax,r.citation,r.software.license);
    else
        drawBody(ax,body,(page-1)*45+1);
    end
    exportgraphics(f,path,'ContentType','vector','BackgroundColor','white','Append',page>1);
end
end

function drawBody(ax,body,start)
    for j=start:min(start+44,numel(body))
        line=body(j);y=.875-(j-start)*.0189;
        if startsWith(line,"#")
            text(ax,.05,y,extractAfter(line,1),'FontSize',11,'FontWeight','bold','Color',[.08 .34 .62]);
        else
            text(ax,.05,y,line,'Interpreter','none','FontName','FixedWidth','FontSize',9,'Color',[.10 .17 .26]);
        end
    end
end

function drawCitation(ax,c,licenseID)
navy=[.08 .19 .33];blue=[.08 .34 .62];ink=[.10 .17 .26];
text(ax,.05,.835,c.heading,'FontSize',21,'FontWeight','bold','Color',navy);
text(ax,.05,.762,{c.request;c.scope},'FontSize',12,'Color',ink);
rectangle(ax,'Position',[.05 .495 .90 .195],'FaceColor',[.945 .968 .995],'EdgeColor','none');
line(ax,[.05 .05],[.495 .69],'Color',blue,'LineWidth',3);
text(ax,.08,.65,'Suggested reference','FontSize',12,'FontWeight','bold','Color',blue);
text(ax,.08,.571,{c.authors;c.title;c.publisher},'FontSize',12,'Color',ink,'Interpreter','none');
text(ax,.05,.433,'Reporting your analysis','FontSize',14,'FontWeight','bold','Color',navy);
text(ax,.05,.369,{'Describe the region of interest, baseline correction, cycle alignment'; ...
    'and screening criteria. Specify whether each recording or each cycle'; ...
    'contributed equally to the group summary.'},'FontSize',11,'Color',ink);
text(ax,.05,.279,{'For imported data, also report the original processing versions and'; ...
    'settings when available. The reference above identifies the software'; ...
    'that exported this report.'},'FontSize',11,'Color',ink);
line(ax,[.05 .95],[.19 .19],'Color',[.8 .86 .92]);
text(ax,.05,.148,['Software license    /    ' licenseID],'FontSize',11,'FontWeight','bold', ...
    'Color',blue,'Interpreter','none');
text(ax,.05,.108,c.voluntary,'FontSize',11,'Color',ink);
text(ax,.05,.07,'See CITATION.cff in the software distribution for citation metadata.', ...
    'FontSize',10,'Color',[.32 .41 .52]);
end
