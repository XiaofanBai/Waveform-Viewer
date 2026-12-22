function tests=test_priority_low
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

function testRedactedExports(test)
for mode=["ap","calcium"]
    folder=fullfile(test.TestData.root,mode);
    project=wv_demo(mode,false,folder);
    s=nd2_load_viewer_session(project,mode);
    marker="PRIVATE_SENTINEL";
    s.files{1}=char(fullfile(tempdir,marker,"input.nd2"));
    s.sourceProjects={struct('origin',marker)};
    s.sourceArchives=marker;
    s.analysisSetup.grouping.matchKeywords=marker;
    s.results{1}.info.privateNote=marker;
    s.results{4}=[];
    s.errors{4}=char("Cannot open "+marker);
    s.exportOptions.imageName=marker;
    labels=marker+["A";"A";"B";"B"];
    report=wv_analysis_report(folder,s,1:2,labels,1);
    test.verifyTrue(contains(fileread(fullfile(folder,'Analysis_Report.json')),marker));
    target=fullfile(folder,'Redacted');
    text=fileread(fullfile(target,'Analysis_Summary.json'));
    log=fileread(fullfile(target,'Processing_Summary.txt'));
    [~,lines]=wv_redacted_report(report);
    test.verifyFalse(any(contains([string(text);string(log);lines], ...
        [marker,string(tempdir),"Synthetic_"])));
    data=jsondecode(text);
    test.verifyEqual(data.counts.failed,1);
    test.verifyEqual(data.counts.excluded,1);
    test.verifyEqual(data.counts.retained,2);
    test.verifyEqual(data.counts.individualExportFailures,1);
    test.verifyFalse(isfield(data,'recordings'));
    test.verifyEqual(data.groups(1).name,'Group 001');
    test.verifyEqual(data.groups(2).retained,0);
    test.verifyTrue(contains(log,'Failed: 1'));
    test.verifyTrue(isfile(fullfile(target,'Analysis_Summary.pdf')));
end
end

function testUnexpectedTextIsExcluded(test)
c=struct('initial',0,'retained',0,'excluded',0,'unprocessed',0,'failed',0, ...
    'manualDecisions',0,'individualExportFailures',0,'note','PRIVATE_SENTINEL');
r=struct('mode','ap','counts',c,'groups',{{}},'software','PRIVATE_SENTINEL');
[d,lines]=wv_redacted_report(r);
test.verifyFalse(contains(jsonencode(d),'PRIVATE_SENTINEL'));
test.verifyFalse(any(contains(lines,'PRIVATE_SENTINEL')));
r.counts.failed='PRIVATE_SENTINEL';
test.verifyError(@()wv_redacted_report(r),'WV:InvalidSummaryCount');
end
