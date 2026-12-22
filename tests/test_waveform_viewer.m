function tests=test_waveform_viewer
tests=functiontests(localfunctions);
end

function setupOnce(test)
root=fileparts(fileparts(mfilename('fullpath')));
test.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'ND2_Viewer')));
test.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'validation')));
test.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
temporary=test.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
test.TestData.root=string(temporary.Folder);
end

function testAnalyticDurations(test)
t=(-100:400)';
y=max(0,min(1,(t+1))).*max(0,1-max(0,t-40)/200);
for p=[30 50 80 90]
    [duration,points]=apnd2_duration_landmarks(y,t,p);
    test.verifyEqual(points.onsetTime_ms,-1);
    test.verifyEqual(duration,41+2*p,'AbsTol',1e-9);
end
ca=cand2_cycle_metrics(y',t);
test.verifyEqual(ca{1,6:8},[100 140 190],'AbsTol',1);
end

function testSyntheticPipeline(test)
state=rng;
for fs=[100 200 500]
    for mode=["ap","calcium"]
        [t,y,truth]=wv_synthetic(mode,fs,0,0,"short",7);
        if mode=="ap"
            r=apnd2_analyze_trace(t,y);
            a=r.perBeat{:,7:10};
        else
            r=cand2_analyze_trace(t,y);
            a=r.perBeat{:,7:9};
        end
        test.verifyEqual(height(r.perBeat),8);
        test.verifyEqual(r.summary.beatRate_bpm,60,'AbsTol',1);
        % Regression bounds for these clean synthetic shapes only.
        test.verifyLessThanOrEqual(max(abs(a-truth.ms(1:size(a,2))),[],'all'),30);
        test.verifyEqual(numel(r.beatTime),1001);
        test.verifyTrue(all(isfinite(r.beatMatrix),'all'));
    end
end
test.verifyEqual(rng,state);
end

function testTimeAndMissingSamples(test)
[t,y]=wv_synthetic("ap",200,0,0,"short",1);
bad=t;bad(10)=bad(9);
test.verifyError(@()apnd2_analyze_trace(bad,y),'APND2:InvalidTime');
test.verifyError(@()cand2_analyze_trace(bad,y),'CAND2:InvalidTime');
bad(10)=NaN;
test.verifyError(@()cand2_analyze_trace(bad,y),'CAND2:InvalidTime');
for analyze={@apnd2_analyze_trace,@cand2_analyze_trace}
    f=analyze{1};
    test.verifyError(@()f(t,[1;nan(numel(t)-1,1)]),'WV:TooFewValidSamples');
    flat=f(t,zeros(size(t)));
    test.verifyEmpty(flat.beatMatrix);
    test.verifyTrue(contains(wv_qc(flat),'No finite cycles'));
    gapped=y;gapped(22)=NaN;
    z=f(t,gapped);
    test.verifyEqual(z.repairedSampleIndices,22);
    test.verifyTrue(all(isfinite(z.raw)));
end
end

function testCaAlignmentScaleAndReview(test)
[t,y]=wv_synthetic("calcium",200,.05,-80,"long",5);
r=cand2_analyze_trace(t,y);
z=cand2_analyze_trace(t,y,struct('CalciumAlignment','dvdt_zero'));
test.verifyEqual(r.perBeat,z.perBeat);
test.verifyEqual(z.alignmentReferenceTimes,z.time(z.minimumIndices(1:end-1)));
test.verifyEqual(r.alignmentReferenceTimes,r.perBeat.OnsetTime_s);
a=cand2_set_output_scale(r,'rfu');
b=cand2_set_output_scale(r,'normalized');
test.verifyEqual(a.beatMatrix,b.beatMatrix);
test.verifyGreaterThan(max(a.selectedBeatMatrix,[],'all'),10);
test.verifyTrue(contains(wv_qc(r),'onset crossings'));
end

function testRepresentativeAndStatistics(test)
y=[1 0 1;1 1 1;2 1 0;20 3 7];
[avg,se,w]=nd2_robust_cycle_summary(y);
test.verifyEqual(avg,mean(y,1)');
test.verifyEqual(se,std(y,0,1)'/2);
test.verifyEqual(w,.25*ones(4,1));
test.verifyEqual(nd2_closest_to_median(y),2);
[~,rows,~]=nd2_append_workbook_cv({'X','X_std'},{2,1;0,1},cell(0,2));
test.verifyEqual(rows{1,3},.5);
test.verifyTrue(isnan(rows{2,3}));
end

function testNestedGrouping(test)
g=struct('groupNames',["A";"B";"Vehicle";"Vehicle"], ...
    'parentGroups',[0;0;1;2],'matchKeywords',["A_";"B_";"dmso";"dmso"]);
[matched,report]=nd2_match_workspace_groups({'A_DMSO.nd2','B_DMSO.nd2'},g);
test.verifyEqual(matched.groupNumbers,[3;4]);
test.verifyEqual(report.matchedCount,2);
g.parentGroups(1)=3;
test.verifyError(@()nd2_group_hierarchy(g),'ND2:InvalidGroupHierarchy');
end

function testArchiveAndExports(test)
for mode=["ap","calcium"]
    root=fullfile(test.TestData.root,mode);
    [p,r]=wv_demo(mode,false,root);
    bundle=nd2_load_analysis_project(p,mode);
    x=nd2_load_viewer_session(p,mode);
    test.verifyEqual(bundle.software.version,'1.0.0');
    test.verifyEqual(x.results,r);
    test.verifyEqual(bundle.finalIndices,1:4);
    test.verifyEqual(x.analysisSetup.grouping.groupNumbers,[1;1;2;2]);
    options=nd2_batch_export_options();
    test.verifyFalse(options.review || options.pdf || options.calibration);
    names=fieldnames(options);
    for j=1:numel(names),options.(names{j})=false;end
    options.images=true;options.pdf=true;options.withSubtitle=true;options.noSubtitle=true;
    options.calibration=true;options.review=true;options.metricsCsv=true;
    options.finalWorkbook=true;options.batchMat=true;options.meanCsv=true;options.assignmentsCsv=true;
    g=bundle.exportGrouping;
    g.figureModes="median_only";
    screened=[r r(4)];
    screened{5}.filePath=char(fullfile(root,'Excluded.nd2'));
    screened{5}.baseName='Excluded';
    screened{5}.groupIncluded=false;
    screened{5}.groupExclusionReason='Synthetic exclusion for workbook verification';
    if mode=="ap"
        out=apnd2_export_batch(r,root,r,"test",true,g,[],false,[],screened,r,[],struct(),options);
    else
        out=cand2_export_batch(r,root,r,"test",true,g,[],[],false,[],screened,r,struct(),options);
    end
    test.verifyTrue(isfile(out.traceWorkbook) && isfile(out.csv));
    book=readcell(out.traceWorkbook,'Sheet','Sheet1');
    nsr=find(strcmp(book(2,:),'Noise-to-Signal Ratio'));
    test.assertEqual(nsr,size(book,2)-1);
    test.assertEqual(nsr+1,find(strcmp(book(2,:),'Exclusion reason')));
    test.verifyFalse(any(startsWith(string(book(2,:)),"COR")));
    test.verifyTrue(endsWith(string(book{2,nsr-1}),"_CV"));
    test.verifyEqual(book{3,nsr},std(r{1}.raw-r{1}.smoothed,0)/book{3,2},'AbsTol',1e-10);
    removed=size(book,1);
    test.assertTrue(startsWith(string(book{removed,1}),"Excluded"));
    test.verifyEqual(book{removed,nsr},std(r{4}.raw-r{4}.smoothed,0)/book{removed,2},'AbsTol',1e-10);
    test.verifyTrue(contains(string(book{removed,nsr+1}),'Synthetic exclusion'));
    for sheetFile=[out.groupedMetrics,out.groupedMeans,out.groupedAssignments]
        test.verifyEqual(sheetnames(sheetFile),["Short";"Long"]);
    end
    short=readtable(out.groupedMetrics,'Sheet','Short');
    test.verifyEqual(string(short{:,1}),string({r{1}.baseName;r{2}.baseName}));
    long=readtable(out.groupedMeans,'Sheet','Long');
    allCurves=readtable(out.robustMeanCsv);
    test.verifyEqual(long{:,:},allCurves{:,[1 3]},'AbsTol',1e-9);
    test.verifyTrue(isfile(out.summaryFigureFiles.PDF) && isfile(out.summaryFigureFiles.NoSubtitlePDF));
    test.verifyEmpty(dir(fullfile(root,'*.png')));
    data=readtable(fullfile(out.calibration,'waveforms.csv'));
    test.verifyEqual(height(data),4004);
    test.verifyEqual(data.Signal(1:1001),r{1}.selectedBeatMatrix,'AbsTol',1e-12);
    test.verifyEqual(data.Time_ms(1:1001),1000*r{1}.beatTime,'AbsTol',1e-9);
    beats=readtable(fullfile(out.calibration,'beats.csv'));
    test.verifyEqual(height(beats),20);
    test.verifyEqual(beats.SourceBeat(1:5),find(r{1}.selectedBeatMask(:)));
    m=jsondecode(fileread(fullfile(out.calibration,'metadata.json')));
    test.verifyEqual(m.schema,'waveform-viewer.calibration/1.0');
    summary=readtable(fullfile(out.review,'conditions.csv'));
    test.verifyTrue(all(summary.Recordings==2));
    test.verifyTrue(isfile(fullfile(out.review,'screen_0001.csv')));
    test.verifyError(@()wv_calibration(r,g,root,mode),'WV:ExistingCalibration');
    test.verifyError(@()nd2_save_viewer_session(fullfile(root,'input.nd2'),x),'WV:InvalidMatPath');
    project=load(p,'project');project=project.project;
    project.results{1}.beatTime(3)=NaN;
    broken=fullfile(root,'damaged.mat');
    save(broken,'project');
    test.verifyError(@()nd2_load_analysis_project(broken,mode),'APND2:InvalidProject');
end
end

function testBatchResume(test)
root=fullfile(test.TestData.root,'resume');
mkdir(root);
work=struct('setup',nd2_workspace_defaults('ap'),'initialSnapshot',{{}});
work.files=cellstr(fullfile(root,["a.nd2","b.nd2","c.nd2","locked.nd2"]));
work.errors=cell(1,4);work.results=cell(1,4);
for k=1:4
    fid=fopen(work.files{k},'w');fprintf(fid,'fixture');fclose(fid);
    work.results{k}=struct('filePath',work.files{k},'index',k);
end
work.results{4}.importedSelectionLocked=true;
folder=wv_recovery('begin',root,work,1:3);
test.verifyEqual(wv_recovery('list',root),{folder});
wv_recovery('record',folder,work,1,wv_recovery('stamp',work.files{1}));
work.results{2}=[];work.errors{2}='Synthetic error';
wv_recovery('record',folder,work,2,wv_recovery('stamp',work.files{2}));
work.setup.targetBPM=75;
wv_recovery('settings',folder,work.setup);
[prior,done]=wv_recovery('restore',folder);
test.verifyEqual(done,[true false false false]);
test.verifyEqual(prior.results([1 4]),work.results([1 4]));
test.verifyEmpty(prior.results{3});
test.verifyEqual(prior.setup.targetBPM,75);
test.verifyEqual(prior.errors{2},'Synthetic error');
fid=fopen(work.files{1},'a');fprintf(fid,' changed');fclose(fid);
[prior,done]=wv_recovery('restore',folder);
test.verifyFalse(any(done));
test.verifyEmpty(prior.results{1});
wv_recovery('log',folder,'Recovery test');
wv_recovery('finish',folder);
test.verifyEmpty(wv_recovery('list',root));
test.verifyTrue(contains(fileread(fullfile(folder,'Processing_Log.txt')),'Recovery test'));
test.verifyTrue(all(isfile(work.files)));
end

function testAnalysisReport(test)
for mode=["ap","calcium"]
    folder=fullfile(test.TestData.root,mode+"_report");
    p=wv_demo(mode,false,folder);
    s=nd2_load_viewer_session(p,mode);
    s.results{1}.cycleScreeningAudit=table([1;-1;NaN],'VariableNames',{'Step1_manual'});
    s.results{3}.groupIncluded=false;s.results{3}.groupExclusionReason='Synthetic rejection';
    s.results{4}=[];s.errors{4}='Synthetic reader failure';
    labels=s.exportGrouping.labels;
    s.exportGrouping.labels=labels(1:2);
    s.analysisSetup.skipPreliminaryFilters=false;
    s.analysisSetup.cycleSelectionMethods=true(1,8);
    s.errors{4}=repmat(s.errors{4},1,160);
    wv_analysis_report(folder,s,1:2,labels,0);
    report=jsondecode(fileread(fullfile(folder,'Analysis_Report.json')));
    test.verifyEqual(report.software.license,'GPL-2.0-or-later');
    test.verifyEqual(report.citation.heading,'How to Cite This Software');
    test.verifyTrue(contains(report.citation.request,'strongly recommend citing'));
    test.verifyTrue(contains(report.citation.voluntary,'Citation is voluntary'));
    test.verifyEqual(report.citation.reference, ...
        ['Bai, X., Marquez, E., Huebsch, N., Khokhlova, A., & Silva, J. (2026). ' ...
        'Waveform Viewer (Version ' report.software.version ') [Computer software]. ' ...
        'Silva Lab, Washington University in St. Louis.']);
    test.verifyEqual(report.counts.manualDecisions,2);
    test.verifyEqual(report.counts.excluded,1);
    test.verifyEqual(report.counts.failed,1);
    test.verifyEqual(report.counts.retained,2);
    test.verifyEqual(report.groups(2).retained,0);
    test.verifyNumElements(report.enabledMethods,8);
    test.verifyTrue(contains(fileread(fullfile(folder,'Analysis_Report.json')),'Synthetic rejection'));
    pdf=dir(fullfile(folder,'Analysis_Report.pdf'));
    test.verifyGreaterThan(pdf.bytes,1000);
end
end

function testViewerCentering(test)
monitors=[1 1 1600 1000;-1919 1 1920 1080;1 1001 1366 768;1601 -299 1280 720];
bars=[0 48 0 0;60 0 0 0;0 0 0 30;0 40 0 0];
for k=1:size(monitors,1)
    m=monitors(k,:);b=bars(k,:);
    bounds=wv_viewer_bounds(monitors,m(1:2)+100,b);
    lower=bounds(1:2)-m(1:2)-b(1:2);
    upper=m(1:2)+m(3:4)-b(3:4)-bounds(1:2)-bounds(3:4);
    test.verifyTrue(all(lower>0 & upper>0));
    test.verifyLessThanOrEqual(max(abs(lower-upper)),1);
end
end

function testHelpAndRecovery(test)
for mode=["ap","calcium"]
    p=wv_demo(mode,false,fullfile(test.TestData.root,mode+"_viewer"));
    f=ND2_Viewer(pwd,'Visible','off','SessionFile',p,'AnalysisMode',mode);
    test.addTeardown(@()delete(f));
    test.verifyTrue(contains(f.Name,'Waveform Viewer | Version 1.0.0'));
    if mode=="calcium",test.verifyNotEmpty(findall(f,'Tag','wvCaOnset'));end
    menu=findall(f,'Tag','wvHelp');
    test.verifyNumElements(menu.Children,4);
    for item=reshape(menu.Children,1,[])
        item.MenuSelectedFcn(item,[]);
        page=findall(groot,'Tag','wvHelpPage');
        test.assertNumElements(page,1);
        body=findall(page,'Tag','wvHelpText');
        test.verifyFalse(any(contains(string(body.String),'Missing document')));
        if strcmp(item.Text,'About')
            test.verifyTrue(any(contains(string(body.String), ...
                'Xiaofan Bai, Erica Marquez, Nathaniel Huebsch, Anastasia Khokhlova, and Jonathan Silva')));
        elseif strcmp(item.Text,'How to Cite')
            test.verifyTrue(any(contains(string(body.String),'strongly recommend citing')));
            test.verifyTrue(any(contains(string(body.String),'Citation is voluntary')));
            test.verifyTrue(any(contains(string(body.String), ...
                'Bai, X., Marquez, E., Huebsch, N., Khokhlova, A., & Silva, J.')));
        elseif strcmp(item.Text,'License')
            test.verifyTrue(any(contains(string(body.String),'GPL-2.0-or-later')));
            test.verifyTrue(any(contains(string(body.String),'END OF TERMS AND CONDITIONS')));
        end
        button=findall(page,'Tag','wvHelpClose');
        button.Callback(button,[]);
    end
    open=findall(f,'Tag','viewerOpenSession');
    open.Callback(open,fullfile(test.TestData.root,'absent.mat'));
    test.verifyEqual(numel(findall(f,'Tag','viewerRepresentativeCycle')),1);
    delete(f);
end
end

function testExternalReaderAndFileGuards(test)
root=fileparts(fileparts(mfilename('fullpath')));
bf=fullfile(prefdir,'WaveformViewer','BioFormats-8.5.0','bfmatlab');
test.applyFixture(matlab.unittest.fixtures.PathFixture(bf));
test.verifyError(@()nd2_process(fullfile(root,'README.md')),'APND2:WrongFileType');
test.verifyError(@()nd2_process(fullfile(test.TestData.root,'absent.nd2')),'APND2:FileNotFound');
[ready,readerVersion]=bfCheckJavaPath();
test.assertTrue(ready);
test.verifyEqual(char(readerVersion),'8.5.0');
reader=bfGetReader('synthetic&sizeX=16&sizeY=12&sizeT=5.fake');
test.addTeardown(@()reader.close());
test.verifyEqual(double(reader.getSizeT()),5);
test.verifySize(bfGetPlane(reader,5),[12 16]);
end

function testIndividualCalibrationAndEmptyGroups(test)
root=fullfile(test.TestData.root,'individual');
[~,r]=wv_demo('calcium',false,root);
r=r(1:2);
g=struct('labels',["A";"A"],'groupNames',["A";"Empty"]);
for k=1:2
    r{k}=nd2_set_cycle_output(cand2_set_output_scale(r{k},'rfu'),"individual");
end
bad=r;
bad{1}=cand2_set_output_scale(bad{1},'normalized');
test.verifyError(@()wv_calibration(bad,g,root,"calcium"),'WV:IncompatibleCurves');
folder=wv_calibration(r,g,root,"calcium");
samples=readtable(fullfile(folder,'waveforms.csv'));
beats=readtable(fullfile(folder,'beats.csv'));
test.verifyEqual(height(samples),10010);
test.verifyEqual(samples.Signal(samples.RecordingID==2 & samples.Curve==4), ...
    r{2}.selectedBeatMatrix(:,4),'AbsTol',1e-9);
test.verifyEqual(beats.Curve,(repmat((1:5)',2,1)));
report=wv_review(r,g,r,root,"calcium");
stats=readtable(fullfile(report,'conditions.csv'));
test.verifyTrue(all(string(stats.Group)=="A" & stats.Recordings==2));
end

function testWelcomeProjectModes(test)
for mode=["ap","calcium"]
    root=fullfile(test.TestData.root,mode+"_welcome");
    p=wv_demo(mode,false,root);
    anonymous=fullfile(root,'renamed.mat');
    copyfile(p,anonymous);
    snapshot=nd2_load_viewer_session(anonymous,"auto");
    test.verifyEqual(string(snapshot.analysisMode),mode);
    session=nd2_save_viewer_session(fullfile(root,'session.mat'),snapshot);
    restored=nd2_load_viewer_session(session,"auto");
    test.verifyEqual(restored,snapshot);
    f=ND2_Viewer(root,'Visible','off','SessionFile',anonymous,'AnalysisMode','auto');
    test.addTeardown(@()delete(f));
    label="Optical action potentials";
    if mode=="calcium",label="Calcium transients";end
    test.verifyTrue(contains(f.Name,label));
    test.verifyNumElements(findall(f,'Tag','viewerRepresentativeCycle'),1);
    delete(f);
    if mode=="calcium"
        test.verifyError(@()nd2_load_viewer_session(anonymous,"ap"),'APND2:IncompatibleProject');
    end
end
bad=fullfile(test.TestData.root,'unknown.mat');
unknown=0;
save(bad,'unknown');
test.verifyError(@()nd2_load_viewer_session(bad,"auto"),'ND2:InvalidViewerSession');
end

function testRecordingPlotData(test)
for mode=["ap","calcium"]
    root=fullfile(test.TestData.root,mode+"_plots");
    [p,r]=wv_demo(mode,false,root);
    f=ND2_Viewer(pwd,'Visible','off','SessionFile',p,'AnalysisMode',mode);
    test.addTeardown(@()delete(f));
    for tag=["viewerExportTrace","viewerExportCycles"]
        button=findall(f,'Tag',tag);
        png=fullfile(root,tag+".png");
        csv=fullfile(root,tag+".csv");
        button.Callback(button,png);
        test.assertTrue(isfile(png) && isfile(csv));
        data=readtable(csv);
        if tag=="viewerExportTrace"
            test.verifyEqual(data.Time_s,r{1}.time(:),'AbsTol',1e-10);
            test.verifyEqual(find(data.IsPeak),r{1}.peakIndices(:));
            if mode=="ap"
                test.verifyEqual(data.Raw_RFU,r{1}.raw(:),'AbsTol',1e-9);
            else
                test.verifyTrue(ismember('IsCaOnset',data.Properties.VariableNames));
            end
        else
            line=findall(f,'Tag','viewerRepresentativeCycle');
            bold=endsWith(data.Properties.VariableNames,'_ClosestToMedian');
            test.verifyEqual(sum(bold),1);
            test.verifyEqual(data{:,bold},line.YData(:),'AbsTol',1e-9);
            test.verifyEqual(data.Time_ms,line.XData(:),'AbsTol',1e-9);
            test.verifyEqual(width(data),nnz(r{1}.selectedBeatMask)+1);
        end
    end
    delete(f);
end
end

function testExportEdgeCases(test)
r=struct('raw',[0 1 2],'smoothed',[1 1 1]');
test.verifyEqual(wv_noise_ratio(r,2),.5);
test.verifyTrue(isnan(wv_noise_ratio(r,0)) && isnan(wv_noise_ratio(struct(),1)));
csv=fullfile(test.TestData.root,'groups.csv');
data=table((1:4)','VariableNames',{'ID'});
test.verifyEmpty(char(wv_group_sheets(csv,data,repmat("A",4,1))));
names=["Atrials / Baseline / Long subgroup 1";"Atrials / Baseline / Long subgroup 2"; ...
    "Ventricles / Baseline / Ca: test?";"History"];
book=wv_group_sheets(csv,data,names);
sheets=sheetnames(book);
test.verifyNumElements(unique(lower(sheets)),4);
test.verifyTrue(all(strlength(sheets)<=31));
for k=1:4
    rows=readtable(book,'Sheet',sheets(k));
    test.verifyEqual(rows.ID,k);
    test.verifyEqual(string(rows.ExperimentalGroup),names(k));
end
end

function testPooledMeanSheets(test)
t=(-4:4)';
labels=["A / Trial";"B / Trial"];
g=struct('meanMode',"pooled",'groupNames',labels);
y=[0 0 0 0 1 .8 .6 .4 .2];
summary=nd2_grouped_mean_data([y;2*y],labels,g);
csv=fullfile(test.TestData.root,'pooled.csv');
xlsx=wv_export_mean_trajectories(t,summary,csv);
test.verifyEqual(sheetnames(xlsx),["A - Trial";"B - Trial"]);
pooled=readtable(csv);a=readtable(xlsx,'Sheet',1,'VariableNamingRule','preserve');
b=readtable(xlsx,'Sheet',2,'VariableNamingRule','preserve');
test.verifyEqual(max(pooled{:,2}),1.5,'AbsTol',1e-10);
test.verifyEqual(max(a{:,2}),1,'AbsTol',1e-10);
test.verifyEqual(max(b{:,2}),2,'AbsTol',1e-10);
end
