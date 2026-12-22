function tests=test_priority_high
tests=functiontests(localfunctions);
end

function setupOnce(test)
root=fileparts(fileparts(mfilename('fullpath')));
for folder=["ND2_Viewer","validation","examples"]
    test.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,folder)));
end
d=test.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
test.TestData.root=string(d.Folder);
end

function testAPOnsetAndPolarity(test)
[t,y]=wv_synthetic("ap",200,0,0,"short",17);
a=apnd2_analyze_trace(t,y);
b=apnd2_analyze_trace(t,y,struct('OnsetPercent',70,'Polarity','auto'));
c=apnd2_analyze_trace(t,-y,struct('Polarity','negative'));
test.verifyNotEmpty(a.perBeat);
test.verifyEqual(a.perBeat,b.perBeat);
test.verifyEqual(a.perBeat,c.perBeat);
test.verifyEqual(a.alignmentReferenceTimes,b.alignmentReferenceTimes);
test.verifyEqual(a.f0_RFU,a.baseline(a.perBeat.LocalBaselineIndex(1)));
test.verifyTrue(contains(b.polarityLabel,'no detection'));
a.repairedSampleIndices=a.sourceFrameIndices(a.minimumIndices(1));
test.verifyTrue(contains(wv_qc(a),'F0 reference'));
end

function testROIReview(test)
[m,d]=nd2_make_activity_mask(ones(10),zeros(10),.20);
test.verifyTrue(d.intensityFallback);
test.verifyGreaterThan(nnz(m),0);
r=struct('beatMatrix',ones(3,1),'info',struct('roiDiagnostics',d));
test.verifyTrue(contains(wv_qc(r),'eligible pixels'));
[small,d]=nd2_make_activity_mask(ones(3),ones(3),.20);
test.verifyTrue(d.rankFallback);
test.verifyTrue(all(small,'all'));
test.verifyError(@()nd2_make_activity_mask(nan(3),nan(3),.2),'APND2:NoValidROIPixels');
end

function testOnsetReview(test)
[t,y]=wv_synthetic("calcium",200,0,0,"short",21);
r=cand2_analyze_trace(t,y);
b=r.perBeat;
test.verifyEqual(r.f0_RFU,r.baseline(r.minimumIndices(1)));
a=cand2_analyze_trace(t,y,struct('Polarity','auto'));
neg=cand2_analyze_trace(t,-y,struct('Polarity','negative'));
test.verifyEqual(a.perBeat,b);
test.verifyEqual(neg.perBeat,b);
[status,v]=wv_ca_onset_status(r);
test.verifyTrue(all(isnan(v)));
status(1:2)=["Confirmed";"Flagged"];
r.caOnsetReview=struct('onset',b.OnsetIndex,'peak',b.PeakIndex,'upd',b.Upstroke_ms,'status',status);
[~,v]=wv_ca_onset_status(r);
test.verifyEqual(v(1),b.Upstroke_ms(1));
test.verifyTrue(all(isnan(v(2:end))));
r.perBeat.OnsetIndex(1)=b.OnsetIndex(1)+1;
[~,v]=wv_ca_onset_status(r);
test.verifyTrue(all(isnan(v)));
end

function testReferenceWorkflow(test)
for mode=["ap","calcium"]
    [p,r]=wv_demo(mode,false,fullfile(test.TestData.root,mode));
    folder=fullfile(test.TestData.root,mode+"_forms");
    wv_compare_reference(p,folder);
    test.verifyError(@()wv_compare_reference(p,folder),'WV:ExistingForms');
    path=fullfile(folder,'recordings.csv');
    form=readtable(path,'TextType','string');
    form.Detected=zeros(4,1);form.Detected(1)=2;form.Detected(2)=2;
    form.F0_RFU(1)=r{1}.f0_RFU+3;
    writetable(form,path);
    path=fullfile(folder,'beats.csv');
    tableHead=split(strtrim(string(fileread(path))),",");
    peaks=array2table(nan(4,numel(tableHead)),'VariableNames',cellstr(tableHead));
    peaks.ID=[1;1;2;2];
    k=r{1}.sourceFrameIndices(r{1}.perBeat.PeakIndex(1));
    j=r{2}.sourceFrameIndices(r{2}.perBeat.PeakIndex(1));
    peaks.PeakFrame=[k;1;j;j+1];
    peaks.UPD_ms(1)=r{1}.perBeat.Upstroke_ms(1);
    writetable(peaks,path);
    path=fullfile(folder,'limits.csv');
    limits=readtable(path,'TextType','string');
    limits.AbsTolerance=ones(height(limits),1);
    writetable(limits,path);
    imwrite(logical(r{1}.roiMask),fullfile(folder,'mask_0001.png'));
    result=wv_compare_reference(p,folder,2);
    overlap=readtable(fullfile(folder,'comparison','roi_overlap.csv'));
    test.verifyEqual(overlap.Dice(1),1);
    test.verifyTrue(isnan(overlap.Dice(2)));
    test.verifyTrue(any(result.Decision=="Outside" & result.Metric=="F0_RFU"));
    test.verifyTrue(any(result.Decision=="Within" & result.Metric=="UPD_ms"));
    test.verifyTrue(any(result.Decision=="NoReference"));
    matches=readtable(fullfile(folder,'comparison','matching.csv'));
    test.verifyEqual(matches.Missing(1),1);
    test.verifyEqual(matches.AmbiguousReference(2),2);
    test.verifyGreaterThan(matches.Extra(3),0);
    test.verifyError(@()wv_compare_reference(p,folder,2),'WV:ExistingComparison');
end
end
