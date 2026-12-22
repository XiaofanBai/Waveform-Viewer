function tests=test_compiled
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

function testCompiledAP(test)
root=test.TestData.root;book=fullfile(root,'ref.xlsx');out=fullfile(root,'AP_result');
[p,results]=wv_demo("ap",false,fullfile(root,'ap'));
headers={'Row','Amp','APD30','APD50','APD80','APD90','UPD','BPM','f0','delF_f0'};
rows={'Synthetic_Long_3_amp20',1,2,3,4,5,6,7,8,9;'Absent_amp20',1,2,3,4,5,6,7,8,9};
writecell([headers;rows],book);
[a,b,key]=wv_compare_compiled(p,book,out);
test.verifyEqual(nnz(key.State=="Viewer only"),3);
test.verifyEqual(nnz(key.State=="Reference only"),1);
test.verifyEqual(a.Pairs,ones(height(a),1));
test.verifyEqual(b.ViewerMinusReference(4),mean(results{3}.perBeat.APD80_ms)-4,'AbsTol',1e-8);
test.verifyTrue(isfinite(b.HistoricalCheck(4)));
test.verifyError(@()wv_compare_compiled(p,book,out),'WV:Exists');
writecell([headers;rows(1,:);rows(1,:)],book);
test.verifyError(@()wv_compare_compiled(p,book,out+"2"),'WV:DuplicateFile');
rows{1,2}='Invalid';
writecell([headers;rows],book);
test.verifyError(@()wv_compare_compiled(p,book,out+"2"),'WV:Value');
end

function testCompiledCa(test)
root=test.TestData.root;book=fullfile(root,'cal.xlsx');
[p,r]=wv_demo("calcium",false,fullfile(root,'ca'));
headers={'Row','Ca_Amp','Decay30','Decay50','Decay75','UPD','BPM','AUC','f0','delF_f0'};
row={'Synthetic_Short_1_amp5',1,2,3,4,5,NaN,7,8,9};
writecell([headers;row],book);
[a,b]=wv_compare_compiled(p,book,fullfile(root,'ca_result'));
test.verifyEqual(a.Pairs(a.Metric=="BPM"),0);
test.verifyEqual(b.Viewer(7),mean(r{1}.perBeat.AUC_RFU_s),'AbsTol',1e-8);
test.verifyTrue(isnan(b.HistoricalCheck(7)));
% The fixture averages 36.5 frame intervals at exactly 5 ms per frame.
test.verifyEqual(mean(r{1}.perBeat.Decay75_ms),182.5,'AbsTol',1e-8);
test.verifyEqual(b.HistoricalCheck(4),183);
end

function testThresholdGuide(test)
root=fullfile(test.TestData.root,'view');
[p,r]=wv_demo("calcium",false,root);
f=ND2_Viewer(pwd,'Visible','off','SessionFile',p,'AnalysisMode','calcium');
test.addTeardown(@()delete(f));
test.verifyNotEmpty(findall(f,'Tag','wvCompareCompiled'));
menu=findall(f,'Tag','wvCaThreshold');
test.verifyEmpty(findall(f,'Tag','wvPeakGuide'));
menu.MenuSelectedFcn(menu,[]);
guide=findall(f,'Tag','wvPeakGuide');
test.verifyEqual(guide.YData(1),60*max(r{1}.dff),'AbsTol',1e-8);
btn=findall(f,'Tag','viewerExportTrace');
btn.Callback(btn,fullfile(root,'guide.png'));
t=readtable(fullfile(root,'guide.csv'));
test.verifyEqual(t{:,end},repmat(guide.YData(1),height(t),1),'AbsTol',1e-8);
menu.MenuSelectedFcn(menu,[]);
test.verifyEmpty(findall(f,'Tag','wvPeakGuide'));
end

function testUnbracketed(test)
r=struct('corrected',[.2 .6 1 0 .1 0 1 0],'minimumIndices',[1 4 8], ...
    'peakIndices',[3 7],'analysisType','calcium','beatMatrix',ones(4,2));
test.verifyEqual(wv_ca_crossings(r),[0;2]);
test.verifyTrue(contains(wv_qc(r),"No bracketed Ca onset crossing for beat(s) 1"));
test.verifyTrue(contains(wv_qc(r),"Multiple onset crossings"));
end

