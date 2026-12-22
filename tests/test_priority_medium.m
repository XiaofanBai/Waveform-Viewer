function tests=test_priority_medium
tests=functiontests(localfunctions);
end

function setupOnce(test)
root=fileparts(fileparts(mfilename('fullpath')));
for p=["ND2_Viewer","validation","examples"]
    test.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,p)));
end
fixture=test.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
test.TestData.root=string(fixture.Folder);
end

function testCaClock(test)
[t,y]=wv_synthetic("calcium",200,0,0,"short",17);
a=cand2_analyze_trace(t,y);
test.verifyEqual(a.timingAudit.irregularCount,0);
t(120:end)=t(120:end)+.005;
b=cand2_analyze_trace(t,y);
test.verifyEqual(b.timingAudit.irregularCount,1);
test.verifyEqual(b.timingAudit.maxDeviationPercent,100,'AbsTol',1e-7);
test.verifyTrue(contains(wv_qc(b),"Irregular Ca timing"));
test.verifyEqual(b.acquisitionTime_s,t(:));
test.verifyEqual(b.time,(1:numel(t))'*.005,'AbsTol',1e-10);
test.verifyEqual(b.perBeat.PeakIndex,a.perBeat.PeakIndex);
test.verifyEqual(b.perBeat.Decay50_ms,a.perBeat.Decay50_ms,'AbsTol',1e-7);
end

function testAPCandidateFilters(test)
t=(0:0.005:4)';
y=zeros(size(t));
for p=[11 201 241 401 791]
    y(p-3:p+3)=1+double(p==201);
end
m=apnd2_measure_v1(t,y);
test.verifyEqual(m.peakAudit.distanceRejected,241);
test.verifyEqual(m.peakAudit.startRejected,11);
test.verifyEqual(m.peakAudit.endRejected,791);
test.verifyEqual([m.beats.peak_idx],[201 401]);
test.verifyTrue(contains(wv_qc(struct('peakAudit',m.peakAudit,'beatMatrix',ones(3,1))),"1 spacing"));
m=apnd2_measure_v1(t,zeros(size(t)));
test.verifyEmpty(m.peakAudit.distanceRejected);
end

function testExportIsolation(test)
for mode=["ap","calcium"]
    [~,results]=wv_demo(mode,false);
    parent=fullfile(test.TestData.root,mode);
    writer=@apnd2_export_individual_results;
    prefix="AP";
    if mode=="calcium",writer=@cand2_export_individual_results;prefix="Ca";end
    opt=structfun(@(~)false,nd2_individual_export_options(),'UniformOutput',false);
    opt.beatsCsv=true;
    [out,status,n]=writer({[],struct(),results{1}},parent,"",true,[],opt);
    test.verifyEqual(n,1);
    test.verifyEqual(status.Status,["SKIPPED";"FAILED";"EXPORTED"]);
    test.verifyEqual(status.SourceIndex,(1:3)');
    test.verifyTrue(isfile(fullfile(out,prefix+"_individual_export_errors.csv")));
    csv=dir(fullfile(status.OutputFolder(3),'*_beats.csv'));
    data=readtable(fullfile(csv.folder,csv.name),'TextType','string');
    test.verifyTrue(all(data.FluorescenceUnits=="RFU"));
    [out2,rows,n]=writer({[]},parent,"",true,[],opt);
    test.verifyEqual(out2,out+"_002");
    test.verifyEqual(n,0);
    test.verifyEqual(rows.Status,"SKIPPED");
    test.verifyFalse(isfile(fullfile(out2,prefix+"_individual_export_errors.csv")));
    test.verifyTrue(isfile(fullfile(csv.folder,csv.name)));
    test.verifyWarning(@()writer({struct()},parent,"",true,[],opt), ...
        char(upper(prefix)+"ND2:IndividualExportFailure"));
end
end

function testMetricSheets(test)
for mode=["ap","calcium"]
    [~,results]=wv_demo(mode,false);
    f=fullfile(test.TestData.root,mode+".xlsx");
    if mode=="calcium"
        cand2_export_trace_workbook(results,f);
        b=results{1}.perBeat;
        test.verifyEqual(b.TotalWidth_ms,(b.TotalWidth_frames-1)*5,'AbsTol',1e-7);
    else
        apnd2_export_trace_workbook(results,f);
    end
    fields=readcell(f,'Sheet','Field definitions');
    test.verifyTrue(any(contains(string(fields(:,1)),'PeakTime_ms')));
    test.verifyTrue(any(contains(string(fields(:,1)),'TotalWidth')));
    if mode=="calcium"
        test.verifyTrue(any(contains(string(fields(:,3)),'through Decay75')));
    end
end
end

function testGuideButtons(test)
page=wv_help('User Guide');
test.addTeardown(@()delete(page));
for key=["groups","screening","export"]
    btn=findall(page,'Tag',char("wvGuide_"+key));
    test.assertNumElements(btn,1);
    btn.Callback(btn,[]);
    fig=findall(groot,'Tag','wvGuideExample');
    test.assertNumElements(fig,1);
    test.verifyNumElements(findall(fig,'Type','image'),1);
    delete(fig);
end
btn=findall(page,'Tag','wvDictionary');
btn.Callback(btn,[]);
doc=findall(groot,'Tag','wvHelpPage','-not','Name',page.Name);
test.assertNumElements(doc,1);
body=findall(doc,'Tag','wvHelpText');
test.verifyTrue(any(contains(string(body.String),'TotalWidth_ms')));
delete(doc);
end
