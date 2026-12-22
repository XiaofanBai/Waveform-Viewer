function tests=test_ca_kinetics
tests=functiontests(localfunctions);
end

function setupOnce(test)
root=fileparts(fileparts(mfilename('fullpath')));
for folder=["ND2_Viewer","examples","validation"]
    test.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,folder)));
end
tmp=test.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
test.TestData.root=string(tmp.Folder);
end

function testAnalytic(test)
for dt=[2 5 10]
    x=(-150:dt:1100)';
    y=max(0,1+x/100);
    y(x>=0)=exp(-x(x>=0)/160);
    q=wv_ca_kinetics(x/1000,2+5*y,[1 numel(x)],find(x==0));
    test.verifyEqual(q{1,wv_ca_metrics()},[95-160*log([.7 .5 .25]) 80 160],'AbsTol',.15);
    test.verifyEqual(q.TauStatus,"OK");
    test.verifyEqual(q.Tau_ms,160,'AbsTol',1e-4);
    test.verifyGreaterThan(q.TauR2,.999999);
end
end

function testRejections(test)
t=(1:7)';
q=wv_ca_kinetics(t,[.2 .5 1 .8 .5 .25 0],[1 7],3);
test.verifyTrue(all(isnan(q{1,1:5})));
test.verifyEqual(q.TauStatus,"Too few samples");
test.verifyTrue(contains(q.KineticsQC,"Missing 5%"));
q=wv_ca_kinetics(t,[0 .5 1 .8 .6 .4 .3],[1 7],3);
test.verifyTrue(isfinite(q.CaTD50_ms) && isnan(q.CaTD75_ms));
test.verifyEqual(q.TauStatus,"Missing decay window");
q=wv_ca_kinetics(t,ones(7,1),[1 7],3);
test.verifyEqual(q.TauStatus,"Invalid segment");
q=wv_ca_kinetics(t,[0 .6 .02 .5 1 .5 0],[1 7],5);
test.verifyTrue(contains(q.KineticsQC,"Repeated rise"));
test.verifyEqual(q.CaOnset5_s,3+.03/.48,'AbsTol',1e-10);
test.verifyEmpty(wv_ca_kinetics([],[],[],[]));
end

function testScreenAndArchive(test)
[p,rs]=wv_demo("calcium",false);
s=nd2_load_viewer_session(p,"calcium");
r=rs{1};b=r.perBeat;
test.verifyEqual(s.results{1}.perBeat,b);
r.selectedBeatMask(:)=false;r.selectedBeatMask(2)=true;
r=cand2_refresh_selected_summary(r);
test.verifyEqual(r.summary.Rise10_90_ms,b.Rise10_90_ms(r.alignmentBeatIndices(2)));
test.verifyEqual(r.summary.Rise10_90_ms_N,1);
book=fullfile(test.TestData.root,'kinetics.xlsx');
cand2_export_trace_workbook({r},book);
a=readtable(book,'Sheet','Ca kinetics');
test.verifyEqual(nnz(a.UsedInRow),1);
test.verifyEqual(a.Rise10_90_ms,b.Rise10_90_ms,'AbsTol',1e-8);
r.selectedBeatMask(:)=false;
r=cand2_refresh_selected_summary(r);
test.verifyTrue(isnan(r.summary.CaTD50_ms));
test.verifyEqual(r.summary.Tau_ms_N,0);
end

function testInspector(test)
[~,rs]=wv_demo("calcium",false);
f=wv_ca_inspect(rs{1});
test.addTeardown(@()delete(f));
h=findobj(f,'Tag','ckNext');
h.Callback(h,[]);
test.verifyEqual(findobj(f,'Tag','ckPrevious').Enable,'on');
test.verifyNotEmpty(findobj(f,'DisplayName','Corrected Ca'));
end
