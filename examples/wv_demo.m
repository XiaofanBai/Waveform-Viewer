function [projectPath,results]=wv_demo(mode,showViewer,root)
%WV_DEMO Work through synthetic traces without ND2 files or experimental data.
arguments
    mode (1,1) string {mustBeMember(mode,["ap","calcium"])} = "ap"
    showViewer (1,1) logical = true
    root (1,1) string = string(tempname)
end
if isfolder(root) || isfile(root),error('WV:OutputExists','Choose a new demo folder.');end
mkdir(root);
setup=nd2_workspace_defaults(mode);
setup.skipPreliminaryFilters=true;
setup.cycleSelectionMethods=false(1,8);
results=cell(1,4);
files=cell(1,4);
labels=["Short";"Short";"Long";"Long"];
for k=1:4
    [t,y]=wv_synthetic(mode,200,.01,-80,lower(labels(k)),100+k);
    if mode=="ap",r=apnd2_analyze_trace(t,y);else,r=cand2_analyze_trace(t,y);end
    if mode=="calcium",r=cand2_set_output_scale(r,setup.calciumOutputScale);end
    r.baseName=char("Synthetic_"+labels(k)+"_"+k);
    r.fileName=[r.baseName '.nd2'];
    files{k}=char(fullfile(root,r.fileName));
    r.filePath=files{k};
    r.preview=ones(16,16);
    r.roiMask=true(16,16);
    r.info=struct('frames',numel(t),'roiMode','full','roiPercent',100, ...
        'roiPixels',256,'timeSource','Synthetic uniform time');
    r.options=setup.extraction;
    r.software=wv_version();
    r.synthetic=true;
    results{k}=r;
    writetable(table(t,y,'VariableNames',{'Time_s','Fluorescence_RFU'}), ...
        fullfile(root,string(r.baseName)+".csv"));
end
setup.grouping=nd2_reconcile_workspace_groups(files,root, ...
    struct('groupNames',["Short";"Long"],'groupNumbers',[1;1;2;2],'filePaths',string(files(:))));
[results,initial,report]=nd2_workspace_screening(results,{},setup);
selector=@(x,t,name)nd2_select_cycles(x,t,name,struct('EnabledMethods',false(1,8)));
if mode=="calcium"
    selector=@(x,t,name)cand2_select_cycles(x,t,name,struct('EnabledMethods',false(1,8)));
end
[results,summary,ok]=nd2_screen_grouped_cycles(results,1:4,setup.grouping,setup.retention,selector);
assert(ok,summary.message);
grouping=struct('labels',labels,'groupNames',["Short";"Long"], ...
    'groupColors',[0 .33 .60;.82 .32 .02],'meanMode',"per_group");
snapshot=struct('analysisMode',char(mode),'rootDirectory',char(root),'files',{files}, ...
    'results',{results},'errors',{cell(1,4)},'analysisSetup',setup, ...
    'initialSnapshot',{initial},'groupScreeningReport',report,'currentIndex',1, ...
    'needsScreening',false,'lastOutputDirectory',char(root),'exportGrouping',grouping);
projectPath=fullfile(root,"Synthetic_"+mode+"_complete_project.mat");
nd2_save_analysis_project(projectPath,results,1:4,grouping,setup,report,strings(0,1),snapshot);
if showViewer,ND2_Viewer(root,'AnalysisMode',mode,'SessionFile',projectPath);end
end
