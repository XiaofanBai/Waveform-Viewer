function [output, action] = nd2_analysis_workspace(input, processor, onSave)
%ND2_ANALYSIS_WORKSPACE Prepare and review AP or Ca files in one window.
% The input/output holds files, results, errors, rootDirectory and setup.
% action is cancel, save or screen. The optional onSave callback applies
% saved settings immediately while this workspace remains open.
if nargin < 2, processor = @nd2_process; end
if nargin < 3, onSave = []; end
output = input;
action = 'cancel';
work = input;
if ~isfield(work,'recoveryFolder'),work.recoveryFolder='';end
recoveryFailure='';
resumeAvailable=~isempty(work.recoveryFolder) && ...
    isfile(fullfile(work.recoveryFolder,'batch.mat')) && ...
    ~isfile(fullfile(work.recoveryFolder,'screened.mat'));
if ~isfield(work,'initialSnapshot'),work.initialSnapshot={};end
if ~isfield(work,'sourceProjects'),work.sourceProjects={};end
if ~isfield(work,'sourceArchives'),work.sourceArchives=strings(0,1);end
isCalcium = isfield(work.setup, 'extraction') && ...
    isfield(work.setup.extraction, 'AnalysisMode') && ...
    strcmpi(string(work.setup.extraction.AnalysisMode), 'calcium');
if isCalcium
    analysisMode = 'calcium';
    analysisLabel = 'Ca-transient';
else
    analysisMode = 'ap';
    analysisLabel = 'AP';
end
if ~isfield(work.setup, 'grouping')
    work.setup.grouping = struct();
end
methodFlags=false(1,8);
if ~isCalcium,methodFlags(:)=true;end
if isfield(work.setup,'cycleSelectionMethods') && ~isempty(work.setup.cycleSelectionMethods)
    methodFlags=work.setup.cycleSelectionMethods;
end
work.setup.cycleSelectionMethods=nd2_cycle_selection_flags(methodFlags,analysisMode);
expectedMethodCount=numel(work.setup.cycleSelectionMethods);
individualOutputs=struct();
if isfield(work.setup.policy,'individualOutputs')
    individualOutputs=work.setup.policy.individualOutputs;
end
[work.setup.policy.individualOutputs, outputCatalog]= ...
    nd2_individual_export_options(individualOutputs);
groupingDraft = nd2_reconcile_workspace_groups( ...
    work.files, work.rootDirectory, work.setup.grouping);
selectedGroupIndex = 1;
overviewNode = 0; % Zero shows all recordings.
overviewOrder = [];
overviewRows = [];
groupSelectionPaths = strings(0,1); % Transient batch selection, keyed by file path.
highlightedAssignmentPaths = strings(0,1);
highlightedMemberPaths = strings(0,1);
groupMatchModes = ["any","all","combinations"];
groupRulesDirty = false;
savedOutput = input;
hasSaved = false;
if ~isfield(work.setup,'maximumAPDRelativeStd')
    work.setup.maximumAPDRelativeStd=nan(1,4);
end
if isCalcium && ~isfield(work.setup,'maximumCycleSD')
    work.setup.maximumCycleSD=NaN;
end
if isCalcium && ~isfield(work.setup,'maximumDecayRelativeStd')
    work.setup.maximumDecayRelativeStd=nan(1,2);
end
if ~isfield(work.setup.extraction,'NormalizeFullTrace')
    work.setup.extraction.NormalizeFullTrace=false;
end
if isCalcium && ~isfield(work.setup.extraction,'CalciumAlignment')
    work.setup.extraction.CalciumAlignment='amp5';
end
if isCalcium && ~isfield(work.setup,'calciumOutputScale')
    work.setup.calciumOutputScale='normalized';
end
busy = false;
stopRequested = false;
cancelAfterStop = false;
batchPosition = 0;
batchTotal = 0;
batchCompleted = 0;
batchFailed = 0;
currentProcessingIndex = 0;
lastProgressUpdate = tic;
removalRows = []; % Checkbox selections are for removal only, never processing.
theme = nd2_ui_theme();
screen = get(groot, 'ScreenSize');
window = figure('Name', ['Waveform Viewer | ' analysisLabel ' analysis workspace'], 'Tag', 'apnd2AnalysisWorkspace', ...
    'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none', ...
    'Color', theme.background, 'WindowStyle', 'modal', 'Resize', 'on', ...
    'Position', [40 60 min(1380,screen(3)-80) min(900,screen(4)-110)], ...
    'CloseRequestFcn', @closeWorkspace);
set(window, 'DefaultUicontrolFontName', theme.font, 'DefaultUicontrolFontSize', 10);
movegui(window, 'center');
label(window, [0.025 0.929 0.95 0.047], ...
    ['Prepare your ' analysisLabel ' analysis'], 20, true);
label(window, [0.025 0.889 0.95 0.030], ...
    'Assign recordings to groups, process them, then choose cycle screening methods.', 10, false);

extract = panel([0.025 0.625 0.30 0.245], '01  Signal extraction');
label(extract, [0.035 0.73 0.40 0.13], 'Spatial ROI', 10, false);
roi = popup(extract, [0.43 0.73 0.53 0.15], ...
    {'Entire field (legacy)', 'Automatic ROI'}, 'workspaceROI');
set(roi, 'Value', 1+strcmpi(work.setup.extraction.ROIMode,'auto'));
label(extract, [0.035 0.55 0.40 0.13], 'Polarity', 10, false);
polarity = popup(extract, [0.43 0.55 0.53 0.15], ...
    {'Positive', 'Negative', 'Legacy Auto = positive'}, 'workspacePolarity');
set(polarity,'TooltipString','Choose Negative for falling signals. Legacy Auto uses Positive without detection.');
set(roi,'TooltipString','Automatic ROI selects variable pixels. Inspect the outline for motion, noise and gaps.');
set(polarity,'Value',find(strcmpi(work.setup.extraction.Polarity,{'positive','negative','auto'}),1));
label(extract, [0.035 0.37 0.65 0.13], 'Temporal median (frames)', 10, false);
medianEdit = edit(extract,[0.74 0.37 0.22 0.15],num2str(work.setup.extraction.MedianWindowFrames),'workspaceMedian');
label(extract, [0.035 0.19 0.44 0.13], 'Series / Channel / Z', 9, false);
series = edit(extract,[0.47 0.19 0.15 0.15],num2str(work.setup.extraction.Series),'workspaceSeries');
channel = edit(extract,[0.64 0.19 0.15 0.15],num2str(work.setup.extraction.Channel),'workspaceChannel');
zplane = edit(extract,[0.81 0.19 0.15 0.15],num2str(work.setup.extraction.ZPlane),'workspaceZ');
normalizeTrace = uicontrol(extract,'Style','checkbox','Units','normalized', ...
    'Position',[0.035 0.015 0.92 0.15], ...
    'String','Normalize full trace before analysis', ...
    'Value',logical(work.setup.extraction.NormalizeFullTrace), ...
    'Tag','workspaceNormalizeFullTrace','BackgroundColor',theme.surface, ...
    'TooltipString',['Off by default. Divide all frames by the maximum absolute RFU ' ...
    'before smoothing, cycle detection and all metrics; no offset is subtracted.']);

filter = panel([0.34 0.625 0.31 0.245], '02  Whole-recording filters');
skipPreliminary = uicontrol(filter,'Style','checkbox','Units','normalized', ...
    'Position',[0.035 0.89 0.93 0.10],'String','Skip preliminary filters', ...
    'Value',isfield(work.setup,'skipPreliminaryFilters') && work.setup.skipPreliminaryFilters, ...
    'BackgroundColor',theme.surface,'Callback',@refresh,'Tag','workspaceSkipPreliminary', ...
    'TooltipString','Skip BPM and variability limits. Cycle selection is configured separately.');
if isCalcium
    filterNames = {'Target BPM', '+/- BPM', 'Maximum Ca-cycle SD (%)', ...
        'Decay30 STD / Decay30','Decay75 STD / Decay75'};
    filterValues = [work.setup.targetBPM work.setup.bpmTolerance ...
        work.setup.maximumCycleSD work.setup.maximumDecayRelativeStd];
else
    filterNames = {'Target BPM', '+/- BPM', 'APD30 STD / APD30', ...
        'APD50 STD / APD50', 'APD80 STD / APD80', 'APD90 STD / APD90'};
    filterValues = [work.setup.targetBPM work.setup.bpmTolerance ...
        work.setup.maximumAPDRelativeStd];
end
filterEdits = gobjects(1,numel(filterNames));
for k = 1:numel(filterNames)
    column = mod(k-1,2); row = floor((k-1)/2);
    x = 0.035+column*0.49; y = 0.62-row*0.265;
    label(filter,[x y+0.14 0.44 0.115],filterNames{k},9,false);
    if isfinite(filterValues(k))
        if k<=2,value=sprintf('%.3f',filterValues(k));else,value=sprintf('%.4f',filterValues(k));end
    else
        value='Auto';
    end
    filterEdits(k) = edit(filter,[x y 0.43 0.145],value,sprintf('workspaceFilter%d',k));
    if isCalcium && k>=4
        set(filterEdits(k),'TooltipString',sprintf( ...
            ['Maximum sample SD / mean %s across valid cycles before manual screening. ' ...
            'Dimensionless ratio: 0.10 = 10%%. All recording filters must pass.'], ...
            char(extractBefore(string(filterNames{k}),' STD'))));
    end
end
if isCalcium
    label(filter,[0.525 0.23 0.44 0.115], 'Cycle alignment (time zero)',9,false);
    caAlignment=popup(filter,[0.525 0.09 0.43 0.145], ...
        {'amp5 (default)','Pre-peak trough (dv/dt=0)'},'workspaceCaAlignment');
    set(caAlignment,'Value',1+strcmpi(work.setup.extraction.CalciumAlignment,'dvdt_zero'), ...
        'TooltipString',['Choose amp5 or the retained local minimum before each Ca peak. ' ...
        'The trough approximates the negative-to-positive derivative zero. ' ...
        'Changing alignment requires reprocessing. UPD and AUC still use amp5.']);
end

retention = panel([0.665 0.625 0.31 0.245], '03  Retention & averaging');
limitMode = popup(retention,[0.035 0.69 0.64 0.17], ...
    {'Keep up to N cycles per file','Keep all screened cycles'},'workspaceLimitMode');
maximum = work.setup.retention.maximumPerRecording;
if ~isfinite(maximum), maximum=5; end
maximumEdit = edit(retention,[0.73 0.69 0.23 0.17],num2str(maximum),'workspaceMaximum');
set(limitMode,'Value',1+strcmp(work.setup.retention.limitMode,'all'));
meanMode = popup(retention,[0.035 0.40 0.93 0.18], ...
    {'Individual cycles | Equal cycle weight','Per-file mean | Equal ND2 weight'},'workspaceMeanMode');
set(meanMode,'Value',1+strcmp(work.setup.retention.outputMode,'per_file_mean'));
weightHelp = label(retention,[0.04 0.045 0.92 0.28],'',9,false);
if isCalcium
    set(weightHelp,'Position',[0.04 0.30 0.92 0.10],'FontSize',8);
    label(retention,[0.035 0.17 0.93 0.12],'Representative curve units',9,false);
    caOutputScale=popup(retention,[0.035 0.02 0.93 0.15], ...
        {'Normalized (0-1, default)','Filtered + baseline-corrected RFU'}, ...
        'workspaceCaOutputScale');
    set(caOutputScale,'Value',1+strcmpi(work.setup.calciumOutputScale,'rfu'), ...
        'TooltipString',['RFU preserves filtered, baseline-corrected amplitudes. ' ...
        'Screening still uses normalized cycles. Can be changed after processing: ' ...
        'click Save or continue to cycle selection; no ND2 reread is needed.']);
end

policyPanel = panel([0.025 0.406 0.95 0.198], '04  Save policy for individual ND2 results');
individual = uicontrol(policyPanel,'Style','checkbox','Units','normalized', ...
    'Position',[0.015 0.77 0.43 0.18],'String','Create individual ND2 result folders', ...
    'Value',work.setup.policy.exportIndividualResults,'Tag','workspaceIndividual', ...
    'BackgroundColor',theme.surface,'Callback',@updateIndividualPolicy);
scope = popup(policyPanel,[0.46 0.77 0.525 0.20], ...
    {'All successfully processed ND2 files','Only ND2 files/cycles retained after screening'},'workspaceScope');
set(scope,'Value',1+(work.setup.policy.nd2ExportScope=="selected_only"));
set(scope,'Callback',@updateIndividualPolicy);
outputHeaders={'PNG images','Editable MATLAB figures','CSV / Excel tables','Analysis data'};
for outputColumn=1:numel(outputHeaders)
    label(policyPanel,[0.02+0.24*(outputColumn-1) 0.60 0.225 0.14], ...
        outputHeaders{outputColumn},9,true);
end
outputChecks=gobjects(1,numel(outputCatalog));
outputRows=zeros(1,numel(outputHeaders));
for outputIndex=1:numel(outputCatalog)
    definition=outputCatalog(outputIndex);
    outputRows(definition.column)=outputRows(definition.column)+1;
    x=0.02+0.24*(definition.column-1);
    y=0.47-0.15*(outputRows(definition.column)-1);
    outputChecks(outputIndex)=uicontrol(policyPanel,'Style','checkbox', ...
        'Units','normalized','Position',[x y 0.225 0.13], ...
        'String',definition.label,'FontSize',9, ...
        'Value',work.setup.policy.individualOutputs.(definition.key), ...
        'Tag',['workspaceOutput_' definition.key], ...
        'TooltipString',definition.description,'BackgroundColor',theme.surface, ...
        'Callback',@updateIndividualPolicy);
end
outputAll=button(policyPanel,[0.74 0.16 0.105 0.15], ...
    'Select all',@selectAllIndividualOutputs,false,'workspaceOutputAll');
outputNone=button(policyPanel,[0.855 0.16 0.105 0.15], ...
    'Clear all',@clearIndividualOutputs,false,'workspaceOutputNone');
set([outputAll outputNone],'FontSize',8);
policyHelp = label(policyPanel,[0.02 0.015 0.96 0.14],'',9,false);
set(policyHelp,'Tag','workspaceIndividualHelp');

addButton=button(window,[0.025 0.351 0.105 0.040], ...
    'Add ND2 files',@addFiles,false,'workspaceAdd');
removeButton=button(window,[0.025 0.351 0.15 0.040],'Remove selected', ...
    @removeSelectedFiles,false,'workspaceRemove');
set(removeButton,'Enable','off','TooltipString', ...
    ['Check one or more boxes in the Remove column, then click here. ' ...
    'Only workspace records are removed; original ND2 files are not deleted.']);
folderButton=button(window,[0.28 0.351 0.115 0.040], ...
    'Choose folder',@chooseFolder,false,'workspaceFolder');
processButton=button(window,[0.187 0.351 0.26 0.040], ...
    'Process all recordings',@processFiles,true,'workspaceProcess');
set(processButton,'TooltipString', ...
    'Process every recording in the list. Remove checkboxes do not affect processing.');
suggestButton=button(window,[0.46 0.351 0.29 0.040], ...
    'Use suggested filter limits',@suggestLimits,false,'workspaceSuggest');
stopButton = button(window,[0.765 0.351 0.21 0.040],'Stop processing',@stop,false,'workspaceStop');
set(stopButton,'Enable','off');
if isCalcium
    tableHeaders={'Remove','ND2 recording','Status / filter decision', ...
        'BPM','Ca-cycle SD (%)','Decay30 STD/Decay30','Decay75 STD/Decay75'};
else
    tableHeaders={'Remove','ND2 recording','Status / filter decision','BPM', ...
        'APD30 STD/APD30','APD50 STD/APD50','APD80 STD/APD80','APD90 STD/APD90'};
end
tableColumnCount=numel(tableHeaders);
fileTable = uitable(window,'Units','normalized','Position',[0.025 0.159 0.715 0.178], ...
    'Data',cell(0,tableColumnCount), ...
    'ColumnName',tableHeaders, ...
    'ColumnEditable',[true false(1,tableColumnCount-1)], ...
    'ColumnFormat',[{'logical','char','char'},repmat({'numeric'},1,tableColumnCount-3)], ...
    'RowName',[],'Tag','workspaceFiles','CellEditCallback',@selectRemovalRows);

monitor = panel([0.755 0.159 0.22 0.178], '05  Processing monitor');
monitorHeadline = label(monitor,[0.045 0.74 0.91 0.18],'Ready to process',10,true);
set(monitorHeadline,'Tag','workspaceProgressHeadline');
monitorFile = label(monitor,[0.045 0.575 0.91 0.16],'No active recording',9,false);
set(monitorFile,'Tag','workspaceProgressFile');
monitorStep = label(monitor,[0.045 0.425 0.91 0.145], ...
    'The current processing step will appear here.',8,false);
set(monitorStep,'Tag','workspaceProgressStep');
progressTrack = uipanel(monitor,'Units','normalized','Position',[0.045 0.37 0.91 0.055], ...
    'BorderType','none','BackgroundColor',theme.border);
progressFill = uipanel(progressTrack,'Units','normalized','Position',[0 0 0.001 1], ...
    'BorderType','none','BackgroundColor',theme.primary,'Tag','workspaceProgressFill');
monitorLog = uicontrol(monitor,'Style','listbox','Units','normalized', ...
    'Position',[0.045 0.035 0.91 0.305],'String',{'Waiting for processing to start.'}, ...
    'Value',1,'BackgroundColor','w','ForegroundColor',theme.muted, ...
    'HorizontalAlignment','left','Tag','workspaceProcessLog');
status = label(window,[0.025 0.104 0.95 0.043],'',10,false);
set(status,'Tag','workspaceStatus');
button(window,[0.025 0.028 0.14 0.051],'Cancel',@cancel,false,'workspaceCancel');
button(window,[0.59 0.028 0.16 0.051],'Save',@saveOnly,false,'workspaceSave');
screenButton=button(window,[0.765 0.028 0.21 0.051], ...
    'Next: Setup & processing',@advanceWorkflow,true,'workspaceScreen');
pages=uitabgroup(window,'Units','normalized', ...
    'Position',[0.025 0.15 0.95 0.645],'Visible','off','Tag','workspacePages');
groupsPage=uitab(pages,'Title','01  Experimental groups');
setupPage=uitab(pages,'Title','02  Setup & processing');
methodsPage=uitab(pages,'Title','03  Cycle selection methods');
% Keep SelectedTab as the single navigation state, but use larger, styled
% buttons instead of the small native tab strip. Content remains separate
% from the hidden native tabs so no header overlays or clips the controls.
pageTabs=[groupsPage setupPage methodsPage];
pageContents=gobjects(1,3);
pageButtons=gobjects(1,3);
pageTitles={'01  Experimental groups','02  Setup & processing', ...
    '03  Cycle selection methods'};
for pageIndex=1:3
    pageContents(pageIndex)=uipanel(window,'Units','normalized', ...
        'Position',[0.025 0.15 0.95 0.645], ...
        'BackgroundColor',theme.background,'BorderType','none', ...
        'Visible','off','Tag',sprintf('workspacePageContent%d',pageIndex));
    pageButtons(pageIndex)=button(window, ...
        [0.025+(pageIndex-1)*0.322 0.81 0.306 0.06], ...
        pageTitles{pageIndex},@(~,~)selectWorkspacePage(pageIndex), ...
        false,sprintf('workspacePageButton%d',pageIndex));
    set(pageButtons(pageIndex),'FontSize',13,'FontWeight','bold', ...
        'TooltipString',pageTitles{pageIndex});
end
setappdata(window,'workspacePageListener', ...
    addlistener(pages,'SelectedTab','PostSet',@updatePageNavigation));
setupControls={extract filter retention policyPanel removeButton ...
    processButton suggestButton stopButton fileTable monitor};
for controlIndex=1:numel(setupControls)
    control=setupControls{controlIndex};
    oldPosition=get(control,'Position');
    set(control,'Parent',pageContents(2),'Position', ...
        [(oldPosition(1)-0.025)/0.95 (oldPosition(2)-0.15)/0.72 ...
        oldPosition(3)/0.95 oldPosition(4)/0.72]);
end

set(addButton,'Parent',pageContents(1),'Position',[0.485 0.895 0.135 0.085]);
set(folderButton,'Parent',pageContents(1),'Position',[0.63 0.895 0.155 0.085]);
groupCard=uipanel(pageContents(1),'Units','normalized', ...
    'Position',[0.015 0.025 0.97 0.85],'Visible','off', ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border);
label(groupCard,[0.025 0.925 0.80 0.055], ...
    'Experimental groups',17,true);
label(groupCard,[0.025 0.875 0.94 0.045], ...
    'Build parent groups and subgroups. Child rules run within their parent; final subgroups are screened separately.',10,false);
label(groupCard,[0.025 0.815 0.49 0.045], ...
    'ND2 recordings  |  select files to assign together',11,true);
groupAssignments=uitable(groupCard,'Units','normalized', ...
    'Position',[0.025 0.35 0.48 0.46], ...
    'Data',cell(0,4),'ColumnName',{'Select','ND2 recording','Group','Match status'}, ...
    'ColumnEditable',[true false true false], ...
    'ColumnFormat',{'logical','char',{'1'},'char'},'RowName',[], ...
    'Tag','workspaceGroupAssignments', ...
    'CellEditCallback',@assignmentEdited, ...
    'CellSelectionCallback',@highlightAssignmentRows);
checkHighlightedAssignments=button(groupCard,[0.025 0.29 0.22 0.045], ...
    'Check highlighted',@checkAssignmentHighlights,false,'groupCheckHighlighted');
set(checkHighlightedAssignments,'Enable','off');
groupSelectAll=uicontrol(groupCard,'Style','checkbox', ...
    'Units','normalized','Position',[0.025 0.225 0.105 0.055], ...
    'String','Select all','Value',0,'BackgroundColor',theme.surface, ...
    'Tag','workspaceGroupSelectAll','Callback',@selectAllGroupFiles);
groupSelectionCount=label(groupCard,[0.135 0.225 0.12 0.055], ...
    '0 selected',9,false);
set(groupSelectionCount,'Tag','workspaceGroupSelectionCount');
groupBatchTarget=uicontrol(groupCard,'Style','popupmenu', ...
    'Units','normalized','Position',[0.255 0.225 0.13 0.055], ...
    'String',{'1 | Group 1'},'Value',1,'BackgroundColor','w', ...
    'Tag','workspaceGroupBatchTarget','TooltipString','Choose the destination group for all checked ND2 files.');
groupBatchApply=button(groupCard,[0.395 0.225 0.11 0.055], ...
    'Assign group',@assignSelectedGroupFiles,true,'workspaceGroupBatchApply');
label(groupCard,[0.025 0.165 0.48 0.05], ...
    'Check files, choose a group, then Assign group. Individual Group cells remain editable.',9,false);
label(groupCard,[0.535 0.815 0.28 0.045], ...
    'Group hierarchy',11,true);
label(groupCard,[0.83 0.815 0.06 0.045], ...
    'Count',10,false);
groupCountPopup=uicontrol(groupCard,'Style','popupmenu', ...
    'Units','normalized','Position',[0.89 0.813 0.08 0.052], ...
    'String',{'1'},'Value',1,'BackgroundColor','w', ...
    'Tag','workspaceGroupCount','Callback',@groupCountChanged);
groupDefinitions=uitable(groupCard,'Units','normalized', ...
    'Position',[0.535 0.555 0.435 0.25], ...
    'Data',cell(0,4),'ColumnName',{'#','Group / subgroup name','Parent #','ND2 files'}, ...
    'ColumnEditable',[false true true false], ...
    'ColumnFormat',{'char','char',{'0'},'numeric'},'RowName',[], ...
    'Tag','workspaceGroupDefinitions', ...
    'CellEditCallback',@groupNameEdited, ...
    'CellSelectionCallback',@selectGroupRule);
button(groupCard,[0.535 0.495 0.21 0.047], ...
    'Add top-level group',@(~,~)addGroupNode(0),false,'workspaceGroupAddRoot');
button(groupCard,[0.755 0.495 0.215 0.047], ...
    'Add subgroup to selected',@addChildGroup,false,'workspaceGroupAddChild');
ruleCard=uipanel(groupCard,'Units','normalized', ...
    'Position',[0.535 0.125 0.435 0.355], ...
    'Title','Matching rule | Group 1','FontName',theme.font, ...
    'FontSize',10,'FontWeight','bold','BackgroundColor',theme.surface, ...
    'HighlightColor',theme.border,'Tag','workspaceGroupRuleCard');
label(ruleCard,[0.035 0.80 0.19 0.17],'Match mode',9,false);
ruleMode=uicontrol(ruleCard,'Style','popupmenu','Units','normalized', ...
    'Position',[0.245 0.80 0.72 0.17],'BackgroundColor','w', ...
    'String',{'Any keyword (OR)','All keywords (AND)', ...
    'Any combination (OR of AND)'},'Value',1, ...
    'Tag','workspaceGroupMatchMode','Callback',@groupRuleEdited);
label(ruleCard,[0.035 0.59 0.19 0.17],'Keywords',9,false);
ruleKeywords=uicontrol(ruleCard,'Style','edit','Units','normalized', ...
    'Position',[0.245 0.49 0.72 0.27],'Min',0,'Max',2, ...
    'HorizontalAlignment','left','BackgroundColor','w', ...
    'String','','Tag','workspaceGroupKeywords','Callback',@groupRuleEdited);
label(ruleCard,[0.035 0.28 0.19 0.17],'Exclude any',9,false);
ruleExclusions=uicontrol(ruleCard,'Style','edit','Units','normalized', ...
    'Position',[0.245 0.28 0.72 0.17],'HorizontalAlignment','left', ...
    'BackgroundColor','w','String','','Tag','workspaceGroupExclusions', ...
    'TooltipString','Optional comma-separated keywords. Any match excludes the file from this group.', ...
    'Callback',@groupRuleEdited);
ruleHelp=label(ruleCard,[0.035 0.025 0.93 0.225],'',9,false);
set(ruleHelp,'Tag','workspaceGroupRuleHelp');
keepManualAssignments=uicontrol(groupCard,'Style','checkbox', ...
    'Units','normalized','Position',[0.535 0.075 0.435 0.041], ...
    'String','Keep manual assignments when applying rules','Value',1, ...
    'BackgroundColor',theme.surface,'Tag','workspaceGroupKeepManual');
button(groupCard,[0.535 0.015 0.435 0.050], ...
    'Apply matching rules',@rematchAllGroups,true, ...
    'workspaceGroupAutoAssign');
label(groupCard,[0.025 0.10 0.48 0.06], ...
    {'Parent # = 0: top level. Select a parent, then Add subgroup.', ...
    'Assign every file to a final subgroup. Colors are chosen when exporting.'},9,false);
groupStatus=label(groupCard,[0.025 0.015 0.48 0.075],'',9,false);
set(groupStatus,'Tag','workspaceGroupStatus');
overviewTab=button(pageContents(1),[0.015 0.895 0.21 0.085], ...
    'Group overview',@(~,~)showGroupView(true),true,'workspaceGroupOverviewTab');
editorTab=button(pageContents(1),[0.235 0.895 0.24 0.085], ...
    'Edit groups & matching rules',@(~,~)showGroupView(false),false,'workspaceGroupEditorTab');
overview=uipanel(pageContents(1),'Units','normalized','Position',get(groupCard,'Position'), ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border);
label(overview,[0.025 0.89 0.94 0.075],'Experimental groups',17,true);
overviewSummary=label(overview,[0.025 0.82 0.95 0.06],'',10,false);
button(pageContents(1),[0.795 0.895 0.19 0.085], ...
    'Import prior project...',@importPriorProject,false,'workspaceImportProject');
label(overview,[0.025 0.735 0.34 0.06],'Groups   |   Ctrl / Shift to select multiple',10,true);
branchList=uicontrol(overview,'Style','listbox','Units','normalized', ...
    'Position',[0.025 0.265 0.325 0.465],'BackgroundColor','w','FontName','Consolas', ...
    'FontSize',11,'Min',0,'Max',2,'Tag','groupBranchList','Callback',@chooseBranch);
copySubgroupsButton=button(overview,[0.025 0.185 0.325 0.06], ...
    'Copy subgroup structure...',@copySubgroups,false,'groupCopySubgroups');
set(copySubgroupsButton,'TooltipString', ...
    'Select a source group, then copy all its subgroup levels and matching rules to other groups.');
button(overview,[0.025 0.10 0.155 0.072],'New top-level group', ...
    @(~,~)newNamedGroup(false),false,'groupNewRoot');
childButton=button(overview,[0.19 0.10 0.16 0.072],'New subgroup', ...
    @(~,~)newNamedGroup(true),false,'groupNewChild');
branchHeading=label(overview,[0.38 0.735 0.59 0.06],'All recordings',11,true);
memberTable=uitable(overview,'Units','normalized','Position',[0.38 0.34 0.59 0.39], ...
    'ColumnName',{'Select','ND2 recording','Assigned group','Review'}, ...
    'ColumnEditable',[true false false false],'ColumnFormat',{'logical','char','char','char'}, ...
    'RowName',[],'Tag','groupBranchMembers','CellEditCallback',@checkBranchMember, ...
    'CellSelectionCallback',@highlightMemberRows);
checkHighlightedMembers=button(overview,[0.38 0.265 0.22 0.055], ...
    'Check highlighted',@checkMemberHighlights,false,'groupCheckHighlightedMembers');
set(checkHighlightedMembers,'Enable','off');
branchAll=uicontrol(overview,'Style','checkbox','Units','normalized', ...
    'Position',[0.38 0.19 0.17 0.063],'String','Select all shown','BackgroundColor',theme.surface, ...
    'Callback',@checkShownMembers,'Tag','groupSelectShown');
branchCount=label(overview,[0.56 0.19 0.39 0.063],'',10,false);
destination=uicontrol(overview,'Style','popupmenu','Units','normalized', ...
    'Position',[0.38 0.10 0.37 0.072],'String',{'Choose destination...'}, ...
    'BackgroundColor','w','Tag','groupDestination','Callback',@updateBranchButtons);
moveButton=button(overview,[0.76 0.10 0.21 0.072],'Move selected files', ...
    @moveBranchMembers,true,'groupMoveSelected');
deleteGroupsButton=button(overview,[0.025 0.012 0.325 0.066], ...
    'Delete selected groups...',@deleteBranches,false,'groupDeleteSelected');
removeMembersButton=button(overview,[0.38 0.012 0.30 0.066], ...
    'Remove checked recordings',@removeCheckedMembers,false,'groupRemoveMembers');
set(removeMembersButton,'TooltipString','Remove checked rows from this analysis. Keep the source files on disk.');
methodCard=uipanel(pageContents(3),'Units','normalized', ...
    'Position',[0.015 0.035 0.97 0.93], ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border);
label(methodCard,[0.025 0.91 0.90 0.055], ...
    'Choose cycle-screening methods',17,true);
methodHelp='All methods are selected by default. Uncheck any method to skip it; applied separately for each group.';
if isCalcium
    methodHelp='All methods are off by default. Only checked methods are applied, separately for each group.';
end
label(methodCard,[0.025 0.855 0.92 0.050],methodHelp,10,false);
qualityCard=uipanel(methodCard,'Units','normalized', ...
    'Position',[0.025 0.175 0.54 0.645],'Title','Shape & boundary quality', ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border, ...
    'FontName',theme.font,'FontSize',11,'FontWeight','bold');
durationCard=uipanel(methodCard,'Units','normalized', ...
    'Position',[0.59 0.175 0.385 0.645],'Title',[analysisLabel ' duration ranges'], ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border, ...
    'FontName',theme.font,'FontSize',11,'FontWeight','bold');
if isCalcium
    durationLabels={'Decay30 range','Decay50 range','Decay75 range'};
    durationHelp={'Keeps cycles within selected Decay30 limits.', ...
        'Keeps cycles within selected Decay50 limits.', ...
        'Keeps cycles within selected Decay75 limits.'};
else
    durationLabels={'APD30 range','APD50 range','APD80 range'};
    durationHelp={'Keeps cycles within selected APD30 limits.', ...
        'Keeps cycles within selected APD50 limits.', ...
        'Keeps cycles within selected APD80 limits.'};
end
methodLabels=[{'Correlation to median cycle', 'Shape error (MSE / IQR)', ...
    'Pre-upstroke level', 'End-of-cycle tail level', 'Roughness'},durationLabels];
methodHelp=[{'Removes cycles whose overall shape differs from the median.', ...
    'Removes unusually large shape-error outliers.', ...
    'Limits signal elevation before the upstroke.', ...
    'Limits residual signal at the end of a cycle.', ...
    'Removes jagged or noisy cycles.'},durationHelp];
methodChecks=gobjects(1,expectedMethodCount);
for methodIndex=1:expectedMethodCount
    if methodIndex<=5
        parent=qualityCard;localIndex=methodIndex;
        y=0.81-(localIndex-1)*0.175;
    else
        parent=durationCard;localIndex=methodIndex-5;
        y=0.79-(localIndex-1)*0.29;
    end
    methodChecks(methodIndex)=uicontrol(parent,'Style','checkbox', ...
        'Units','normalized','Position',[0.035 y 0.93 0.09], ...
        'String',methodLabels{methodIndex}, ...
        'Value',logical(work.setup.cycleSelectionMethods(methodIndex)), ...
        'BackgroundColor',theme.surface, ...
        'Tag',sprintf('workspaceMethod%d',methodIndex), ...
        'Callback',@updateMethodSummary);
    label(parent,[0.085 y-0.065 0.88 0.065], ...
        methodHelp{methodIndex},9,false);
end
methodsSummary=label(methodCard,[0.025 0.06 0.92 0.07],'',10,true);
set(methodsSummary,'Tag','workspaceMethodSummary');
renderGroups();
updateMethodSummary();
nd2_style_window(window);
updatePageNavigation();
set(window,'SizeChangedFcn',@resize);
resize();
if resumeAvailable
    set(pages,'SelectedTab',setupPage);
    pending=nnz(cellfun(@isempty,work.results));
    if pending>0
        set(processButton,'String','Resume processing...');
        tell(sprintf('Recovered %d of %d recordings. Resume to retry missing or failed files.', ...
            numel(work.files)-pending,numel(work.files)),false);
    else
        fillSuggestions(false);
        tell('All recordings recovered. Continue to cycle selection.',false);
    end
else
    fillSuggestions(false);
end
refresh();
uiwait(window);
if isgraphics(window)
    delete(getappdata(window,'workspacePageListener'));
    delete(window);
end

    function p = panel(position,titleText)
        p=uipanel(window,'Units','normalized','Position',position,'Title',titleText, ...
            'BackgroundColor',theme.surface,'HighlightColor',theme.border, ...
            'FontName',theme.font,'FontSize',11,'FontWeight','bold');
    end

    function h = popup(parent,position,items,tag)
        h=uicontrol(parent,'Style','popupmenu','Units','normalized','Position',position, ...
            'String',items,'BackgroundColor','w','Tag',tag,'Callback',@refresh);
    end

    function h = edit(parent,position,value,tag)
        h=uicontrol(parent,'Style','edit','Units','normalized','Position',position, ...
            'String',value,'BackgroundColor','w','Tag',tag,'Callback',@refresh);
    end

    function renderGroups()
        names=string(groupingDraft.groupNames(:));
        tree=nd2_group_hierarchy(groupingDraft);
        groupCount=numel(names);
        selectedGroupIndex=max(1,min(selectedGroupIndex,groupCount));
        fileCount=numel(work.files);
        availableCount=max([1 fileCount groupCount]);
        set(groupCountPopup,'String',cellstr(string(1:availableCount)), ...
            'Value',groupCount);
        recordings=cell(fileCount,1);
        for recordingIndex=1:fileCount
            filePath=string(work.files{recordingIndex});
            rootPath=strip(string(work.rootDirectory),'right',filesep);
            normalizedFile=replace(filePath,"\","/");
            normalizedRoot=replace(rootPath,"\","/");
            if startsWith(lower(normalizedFile),lower(normalizedRoot+"/"))
                recordings{recordingIndex}=char(extractAfter(normalizedFile,strlength(normalizedRoot)+1));
            else
                recordings{recordingIndex}=char(filePath);
            end
        end
        [suggestedGroups,matchReport]=nd2_match_workspace_groups( ...
            work.files,groupingDraft);
        matchStatus=matchReport.status;
        pending=~groupingDraft.manualOverrides(:) & ...
            suggestedGroups.groupNumbers(:)~=groupingDraft.groupNumbers(:);
        matchStatus(pending)="Rule points to group "+ ...
            string(suggestedGroups.groupNumbers(pending));
        matchStatus(startsWith(matchStatus,"Matched:"))="Rule matched";
        if any(tree.parents)
            matchStatus=tree.paths(groupingDraft.groupNumbers(:))+" | "+matchStatus;
        end
        groupSelectionPaths=groupSelectionPaths(ismember( ...
            lower(groupSelectionPaths),lower(string(work.files(:)))));
        highlightedAssignmentPaths=intersect(highlightedAssignmentPaths,string(work.files(:)),'stable');
        setHighlightButton(checkHighlightedAssignments,highlightedAssignmentPaths);
        selectedFiles=ismember(lower(string(work.files(:))),lower(groupSelectionPaths));
        assignments=[num2cell(selectedFiles) recordings cellstr(string(groupingDraft.groupNumbers(:))) ...
            cellstr(matchStatus)];
        set(groupAssignments,'Data',assignments, ...
            'ColumnFormat',{'logical','char',cellstr(string(1:groupCount)),'char'});
        targetIndex=min(get(groupBatchTarget,'Value'),groupCount);
        set(groupBatchTarget,'String',cellstr(string((1:groupCount)')+" | "+tree.paths), ...
            'Value',targetIndex);
        updateGroupSelectionControls();
        validNumbers=groupingDraft.groupNumbers(:);
        validNumbers=validNumbers(isfinite(validNumbers) & ...
            validNumbers>=1 & validNumbers<=groupCount & ...
            validNumbers==round(validNumbers));
        counts=accumarray(validNumbers,1, ...
            [groupCount 1],@sum,0);
        counts=double(tree.ancestors')*counts;
        displayNames=names;
        for node=1:groupCount
            displayNames(node)=string(repmat(' ',1,3*tree.depth(node)))+names(node);
        end
        definitions=[cellstr(string((1:groupCount)')) ...
            cellstr(displayNames) cellstr(string(tree.parents)) num2cell(counts)];
        set(groupDefinitions,'Data',definitions, ...
            'ColumnFormat',{'char','char',cellstr(string(0:groupCount)),'numeric'});
        layoutGroupTables();
        renderGroupRule();
        if fileCount==0
            message=sprintf(['Add ND2 recordings or import a project to begin.\n' ...
                'Empty keywords use the group name.']);
            color=theme.muted;
        else
            message=sprintf(['%d matched | %d manual | %d no match | %d conflicts | %d pending\n' ...
                '%d file(s) still need a final subgroup.'], ...
                matchReport.matchedCount-nnz(pending),matchReport.manualCount, ...
                matchReport.unmatchedCount,matchReport.ambiguousCount,nnz(pending), ...
                nnz(~tree.isLeaf(groupingDraft.groupNumbers)));
            color=theme.primary;
            if matchReport.ambiguousCount>0 || any(pending) || ...
                    any(~tree.isLeaf(groupingDraft.groupNumbers)),color=theme.danger;end
        end
        set(groupStatus,'String',message,'ForegroundColor',color);
        renderOverview(tree,counts,recordings,matchReport);
    end

    function showGroupView(showOverview)
        groupSelectionPaths=strings(0,1);
        highlightedAssignmentPaths=strings(0,1);
        highlightedMemberPaths=strings(0,1);
        if showOverview
            captureGroupEdits();renderGroups();
            set(groupCard,'Visible','off');set(overview,'Visible','on');
            active=overviewTab;inactive=editorTab;
        else
            if isscalar(overviewNode) && overviewNode>0,selectedGroupIndex=overviewNode;end
            renderGroups();
            set(overview,'Visible','off');set(groupCard,'Visible','on');
            active=editorTab;inactive=overviewTab;
        end
        set(active,'BackgroundColor',theme.primary,'ForegroundColor','w');
        set(inactive,'BackgroundColor',theme.surface,'ForegroundColor',theme.text);
    end

    function importPriorProject(~,event)
        if busy,return;end
        if ischar(event) || isstring(event)
            paths=string(event);
        else
            [names,folder]=uigetfile({'*.mat','Complete or older analysis project (*.mat)'}, ...
                'Import prior project into this workspace',work.rootDirectory,'MultiSelect','on');
            if isequal(names,0),return;end
            paths=string(fullfile(folder,cellstr(string(names))));
        end
        captureGroupEdits();
        [setup,valid,message]=readSetup(false);
        if ~valid,tell(message,true);return;end
        staged=work;staged.setup=setup;staged.setup.grouping=groupingDraft;
        try
            for path=paths(:)'
                staged=nd2_import_workspace_project(staged,path,string(analysisMode));
            end
        catch exception
            tell(['Import failed: ' exception.message],true);return
        end
        if isempty(work.files),staged.rootDirectory=char(fileparts(paths(1)));end
        work=staged;groupingDraft=work.setup.grouping;
        set(limitMode,'Value',1+strcmp(work.setup.retention.limitMode,'all'));
        if isfinite(work.setup.retention.maximumPerRecording)
            set(maximumEdit,'String',num2str(work.setup.retention.maximumPerRecording));
        end
        set(meanMode,'Value',1+strcmp(work.setup.retention.outputMode,'per_file_mean'));
        set(normalizeTrace,'Value',work.setup.extraction.NormalizeFullTrace);
        set(roi,'Value',1+strcmpi(work.setup.extraction.ROIMode,'auto'));
        set(polarity,'Value',find(strcmpi(work.setup.extraction.Polarity,{'positive','negative','auto'}),1));
        set(medianEdit,'String',num2str(work.setup.extraction.MedianWindowFrames));
        set(series,'String',num2str(work.setup.extraction.Series));
        set(channel,'String',num2str(work.setup.extraction.Channel));
        set(zplane,'String',num2str(work.setup.extraction.ZPlane));
        if isCalcium
            set(caAlignment,'Value',1+strcmpi(work.setup.extraction.CalciumAlignment,'dvdt_zero'));
            set(caOutputScale,'Value',1+strcmpi(work.setup.calciumOutputScale,'rfu'));
        end
        overviewNode=0;groupSelectionPaths=strings(0,1);
        renderGroups();refresh();
        tell(sprintf('Imported %d project(s). Saved cycle selections are preserved; review groups here.',numel(paths)),false);
    end

    function renderOverview(tree,counts,recordings,report)
        % Traverse siblings together even when subgroups were created later.
        stack=flipud(find(tree.parents==0));order=zeros(numel(counts),1);
        lines=strings(numel(counts)+1,1);lines(1)="All recordings  ("+numel(work.files)+")";
        for positionIndex=1:numel(counts)
            node=stack(end);stack(end)=[];order(positionIndex)=node;
            stack=[stack(:);flipud(find(tree.parents==node))];
            prefix='';ancestor=node;
            while tree.parents(ancestor)>0
                hasSibling=any(tree.parents(ancestor+1:end)==tree.parents(ancestor));
                if ancestor==node
                    if hasSibling,part='├─ ';else,part='└─ ';end
                elseif hasSibling
                    part='│  ';
                else
                    part='   ';
                end
                prefix=[part prefix]; %#ok<AGROW>
                ancestor=tree.parents(ancestor);
            end
            lines(positionIndex+1)=string(prefix)+groupingDraft.groupNames(node)+"  ("+counts(node)+")";
        end
        overviewOrder=[0;order];
        overviewNode=overviewNode(overviewNode<=numel(counts));
        if isempty(overviewNode),overviewNode=0;end
        set(branchList,'String',cellstr(lines),'Value',find(ismember(overviewOrder,overviewNode)));
        numbers=groupingDraft.groupNumbers(:);
        copyEnable='off';
        if isscalar(overviewNode) && overviewNode>0 && ...
                ~tree.isLeaf(overviewNode) && any(~tree.ancestors(:,overviewNode))
            copyEnable='on';
        end
        set(copySubgroupsButton,'Enable',copyEnable);
        set(deleteGroupsButton,'Enable','on');
        if isequal(overviewNode,0)
            overviewRows=(1:numel(numbers))';heading="All recordings";set(childButton,'Enable','off');
            set(deleteGroupsButton,'Enable','off');
        else
            overviewRows=find(any(tree.ancestors(numbers,overviewNode),2));
            if isscalar(overviewNode)
                heading=tree.paths(overviewNode);set(childButton,'Enable','on');
            else
                heading=string(numel(overviewNode))+" selected groups";set(childButton,'Enable','off');
            end
        end
        set(branchHeading,'String',char(heading+"  ("+numel(overviewRows)+")"),'TooltipString',char(heading));
        unresolved=~tree.isLeaf(numbers);
        set(overviewSummary,'String',sprintf('%d recordings   |   %d top-level groups   |   %d final groups   |   %d still need a subgroup', ...
            numel(numbers),nnz(tree.parents==0),nnz(tree.isLeaf),nnz(unresolved)));
        reviewLabels=report.status;reviewLabels(startsWith(reviewLabels,"Matched:"))="Rule matched";
        reviewLabels(unresolved)="Choose a subgroup";
        checked=ismember(string(work.files(:)),groupSelectionPaths);
        rows=overviewRows;
        highlightedMemberPaths=intersect(highlightedMemberPaths,string(work.files(rows)),'stable');
        setHighlightButton(checkHighlightedMembers,highlightedMemberPaths);
        data=[num2cell(checked(rows)) recordings(rows) cellstr(tree.paths(numbers(rows))) cellstr(reviewLabels(rows))];
        set(memberTable,'Data',data);
        target=get(destination,'UserData');
        if isempty(target)||target>numel(counts),target=0;end
        set(destination,'String',cellstr(["Choose destination...";tree.paths(order)]), ...
            'Value',find(overviewOrder==target,1));
        updateBranchButtons();
    end

    function chooseBranch(~,~)
        overviewNode=overviewOrder(get(branchList,'Value'));
        if isempty(overviewNode) || any(overviewNode==0),overviewNode=0;end
        groupSelectionPaths=strings(0,1);
        highlightedMemberPaths=strings(0,1);
        set(destination,'UserData',0);
        renderGroups();
    end

    function newNamedGroup(isChild)
        parent=0;if isChild,parent=overviewNode;end
        answer=inputdlg('Group name','Create group',1,{''});
        if isempty(answer),return;end
        name=strip(string(answer{1}));
        candidate=groupingDraft;candidate.groupNames(end+1,1)=name;
        candidate.parentGroups(end+1,1)=parent;
        try
            nd2_group_hierarchy(candidate);
        catch exception
            tell(exception.message,true);return
        end
        overviewNode=numel(candidate.groupNames);
        addGroupNode(parent,name);
    end

    function copySubgroups(~,~)
        if busy || ~isscalar(overviewNode) || overviewNode==0,return;end
        captureGroupEdits();
        source=overviewNode;
        tree=nd2_group_hierarchy(groupingDraft);
        destinations=find(~tree.ancestors(:,source));
        if tree.isLeaf(source) || isempty(destinations),return;end
        [choices,accepted]=listdlg('Name','Copy subgroup structure', ...
            'ListString',cellstr(tree.paths(destinations)), ...
            'PromptString',{['Copy all subgroups and rules from ' char(tree.paths(source))], ...
                'Choose one or more destination groups.'}, ...
            'SelectionMode','multiple','ListSize',[480 240],'OKString','Copy');
        if ~accepted,return;end
        targets=destinations(choices);
        try
            [copied,report]=nd2_copy_group_subgroups(groupingDraft,source,targets);
        catch exception
            tell(exception.message,true);return
        end
        groupingDraft=copied;
        overviewNode=targets;
        selectedGroupIndex=targets(1);
        groupSelectionPaths=strings(0,1);
        renderGroups();
        tell(sprintf(['Copied subgroup structure to %d group(s): %d created, %d reused. ' ...
            'Use Apply matching rules to assign recordings.'], ...
            report.destinationCount,report.createdCount,report.reusedCount),false);
    end

    function checkBranchMember(~,event)
        path=string(work.files{overviewRows(event.Indices(1))});
        groupSelectionPaths(groupSelectionPaths==path)=[];
        if event.NewData,groupSelectionPaths(end+1,1)=path;end
        updateBranchButtons();
    end

    function highlightAssignmentRows(~,event)
        if busy || isempty(event.Indices),return;end
        rows=unique(event.Indices(:,1));
        highlightedAssignmentPaths=reshape(string(work.files(rows)),[],1);
        setHighlightButton(checkHighlightedAssignments,highlightedAssignmentPaths);
    end

    function highlightMemberRows(~,event)
        if busy || isempty(event.Indices),return;end
        rows=overviewRows(unique(event.Indices(:,1)));
        highlightedMemberPaths=reshape(string(work.files(rows)),[],1);
        setHighlightButton(checkHighlightedMembers,highlightedMemberPaths);
    end

    function setHighlightButton(control,paths)
        enabled='off';if ~busy && ~isempty(paths),enabled='on';end
        set(control,'Enable',enabled);
    end

    function checkAssignmentHighlights(~,~)
        if busy,return;end
        groupSelectionPaths=union(groupSelectionPaths,highlightedAssignmentPaths,'stable');
        assignments=get(groupAssignments,'Data');
        assignments(:,1)=num2cell(ismember(string(work.files(:)),groupSelectionPaths));
        set(groupAssignments,'Data',assignments);
        updateGroupSelectionControls();
    end

    function checkMemberHighlights(~,~)
        if busy,return;end
        groupSelectionPaths=union(groupSelectionPaths,highlightedMemberPaths,'stable');
        members=get(memberTable,'Data');
        members(:,1)=num2cell(ismember(string(work.files(overviewRows)),groupSelectionPaths));
        set(memberTable,'Data',members);
        updateBranchButtons();
    end

    function checkShownMembers(~,~)
        groupSelectionPaths=strings(0,1);
        if get(branchAll,'Value'),groupSelectionPaths=reshape(string(work.files(overviewRows)),[],1);end
        renderGroups();
    end

    function updateBranchButtons(varargin)
        selected=nnz(ismember(string(work.files(overviewRows)),groupSelectionPaths));
        target=overviewOrder(get(destination,'Value'));set(destination,'UserData',target);
        set(branchCount,'String',sprintf('%d selected',selected));
        set(branchAll,'Value',selected>0 && selected==numel(overviewRows));
        enabled='off';if selected>0 && target>0,enabled='on';end
        set(moveButton,'Enable',enabled);
        if selected>0
            set(removeMembersButton,'Enable','on');
        else
            set(removeMembersButton,'Enable','off');
        end
    end

    function removeCheckedMembers(~,~)
        if busy,return;end
        rows=overviewRows(ismember(string(work.files(overviewRows)),groupSelectionPaths));
        if isempty(rows),return;end
        captureGroupEdits();
        removeRecordingRows(rows);
    end

    function deleteBranches(~,~)
        if busy || any(overviewNode==0),return;end
        tree=nd2_group_hierarchy(groupingDraft);
        deleted=any(tree.ancestors(:,overviewNode),2);
        members=deleted(groupingDraft.groupNumbers);
        survivors=find(~deleted);
        description=sprintf('Delete %d groups including their subgroups.',nnz(deleted));
        target=0;
        if any(members) && ~isempty(survivors)
            [choice,ok]=listdlg('Name','Delete groups','ListString',cellstr(tree.paths(survivors)), ...
                'PromptString',{description,sprintf('Move the %d affected recordings to:',nnz(members))}, ...
                'SelectionMode','single','ListSize',[420 210],'OKString','Move and delete');
            if ~ok,return;end
            target=survivors(choice);
        else
            if isempty(survivors)
                description=sprintf('%s A new Group 1 will hold the remaining %d recordings.',description,numel(work.files));
            end
            if ~strcmp(questdlg(description,'Delete groups','Delete','Cancel','Cancel'),'Delete'),return;end
        end
        groupingDraft=nd2_remove_group_branches(groupingDraft,overviewNode,target);
        selectedGroupIndex=1;overviewNode=0;groupSelectionPaths=strings(0,1);
        set(destination,'UserData',0);renderGroups();
        tell(sprintf('Deleted %d groups. All %d recordings remain in the analysis.',nnz(deleted),numel(work.files)),false);
    end

    function moveBranchMembers(~,~)
        target=get(destination,'UserData');if isempty(target)||target==0,return;end
        rows=overviewRows(ismember(string(work.files(overviewRows)),groupSelectionPaths));
        groupingDraft.groupNumbers(rows)=target;
        groupingDraft.manualOverrides(rows)=true;
        groupSelectionPaths=strings(0,1);renderGroups();
    end

    function layoutGroupTables()
        memberWidth=groupTableWidth(memberTable);
        applyTableWidths(memberTable,{50,max(130,round(memberWidth*.34)), ...
            max(140,round(memberWidth*.31)),max(110,round(memberWidth*.35)-75)});
        tableWidth=groupTableWidth(groupAssignments);
        statusWidth=max(180,min(215,0.38*tableWidth));
        applyTableWidths(groupAssignments, ...
            {48,max(150,tableWidth-statusWidth-138),55,statusWidth});
        definitionWidth=groupTableWidth(groupDefinitions);
        applyTableWidths(groupDefinitions, ...
            {35,max(130,definitionWidth-210),65,75});
    end

    function applyTableWidths(control,widths)
        if isequal(get(control,'ColumnWidth'),widths),return;end
        set(control,'ColumnWidth',widths);
        % Refresh the native table model after changing pixel column widths.
        set(control,'Data',get(control,'Data'));
    end

    function width=groupTableWidth(control)
        % Pixel bounds can still reflect the previous size inside a resize
        % callback. Normalized dimensions follow the new figure size directly.
        windowPosition=get(window,'Position');
        pagesPosition=get(pages,'Position');
        cardPosition=get(groupCard,'Position');
        controlPosition=get(control,'Position');
        width=windowPosition(3)*pagesPosition(3)* ...
            cardPosition(3)*controlPosition(3)-10;
    end

    function captureGroupEdits()
        captureRuleEdits();
        definitions=get(groupDefinitions,'Data');
        if ~isempty(definitions)
            names=strip(string(definitions(:,2)));
            groupRulesDirty=groupRulesDirty || ~isequal(names,groupingDraft.groupNames);
            groupingDraft.groupNames=names;
            parents=str2double(string(definitions(:,3)));
            groupRulesDirty=groupRulesDirty || ~isequal(parents,groupingDraft.parentGroups);
            groupingDraft.parentGroups=parents;
        end
        assignments=get(groupAssignments,'Data');
        if size(assignments,1)==numel(work.files)
            groupingDraft.groupNumbers=str2double(string(assignments(:,3)));
        end
    end

    function captureRuleEdits()
        index=selectedGroupIndex;
        if index<1 || index>numel(groupingDraft.groupNames),return;end
        mode=groupMatchModes(get(ruleMode,'Value'));
        keywords=readKeywordText(ruleKeywords);
        exclusions=readKeywordText(ruleExclusions);
        groupRulesDirty=groupRulesDirty || ...
            mode~=groupingDraft.matchModes(index) || ...
            keywords~=groupingDraft.matchKeywords(index) || ...
            exclusions~=groupingDraft.excludeKeywords(index);
        groupingDraft.matchModes(index,1)=mode;
        groupingDraft.matchKeywords(index,1)=keywords;
        groupingDraft.excludeKeywords(index,1)=exclusions;
    end

    function textValue=readKeywordText(control)
        value=get(control,'String');
        if ischar(value),value=cellstr(value);end
        textValue=strjoin(string(value(:)),newline);
    end

    function renderGroupRule()
        index=selectedGroupIndex;
        tree=nd2_group_hierarchy(groupingDraft);
        set(ruleCard,'Title',sprintf('Matching rule | %d: %s', ...
            index,char(tree.paths(index))));
        mode=find(groupMatchModes==groupingDraft.matchModes(index),1);
        if isempty(mode),mode=1;end
        set(ruleMode,'Value',mode);
        set(ruleKeywords,'String',cellstr(splitlines(groupingDraft.matchKeywords(index))));
        set(ruleExclusions,'String',char(groupingDraft.excludeKeywords(index)));
        if mode==3
            helpText={'One combination per line. Commas mean AND.', ...
                'Example: WTC, DMSO on line 1 and KO, Vehicle on line 2.'};
            tooltip=['Each line is one combination. All comma-separated keywords in a line ' ...
                'must match. A file can match any line. Semicolons also separate combinations.'];
        elseif mode==2
            helpText={'Match file names only. Blank uses the group name.', ...
                'Example: WTC, DMSO requires both keywords.'};
            tooltip='All keywords must occur in the filename. Separate keywords with commas, semicolons or new lines.';
        else
            helpText={'Match file names only. Blank uses the group name.', ...
                'Example: DMSO, Vehicle matches either keyword.'};
            tooltip='Any keyword may occur in the filename. Separate keywords with commas, semicolons or new lines.';
        end
        set(ruleHelp,'String',helpText,'TooltipString',tooltip);
        set(ruleKeywords,'TooltipString',tooltip);
    end

    function selectGroupRule(~,event)
        if isempty(event.Indices),return;end
        captureGroupEdits();
        selectedGroupIndex=event.Indices(1,1);
        if groupRulesDirty
            applyGroupRules();
            renderGroups();
        else
            % Keep the table's native selection/edit focus when choosing a rule.
            renderGroupRule();
        end
    end

    function groupCountChanged(~,~)
        captureGroupEdits();
        previous=groupingDraft;
        count=get(groupCountPopup,'Value');
        oldNames=groupingDraft.groupNames(:);
        if count>numel(oldNames)
            oldNames(end+1:count,1)="Group "+string((numel(oldNames)+1:count)');
        end
        groupingDraft.groupNames=oldNames(1:count);
        parents=groupingDraft.parentGroups;
        if numel(parents)<count,parents(end+1:count,1)=0;end
        parents=parents(1:count);parents(parents>count)=0;
        groupingDraft.parentGroups=parents;
        ruleFields={'matchModes','matchKeywords','excludeKeywords'};
        for fieldIndex=1:numel(ruleFields)
            field=ruleFields{fieldIndex};
            values=groupingDraft.(field);
            fallback="";if strcmp(field,'matchModes'),fallback="any";end
            if numel(values)<count,values(end+1:count,1)=fallback;end
            groupingDraft.(field)=values(1:count);
        end
        groupingDraft.groupNumbers=max(1,min(count, ...
            groupingDraft.groupNumbers(:)));
        selectedGroupIndex=min(selectedGroupIndex,count);
        try
            nd2_group_hierarchy(groupingDraft);
        catch exception
            groupingDraft=previous;renderGroups();tell(exception.message,true);return
        end
        groupRulesDirty=true;
        applyGroupRules();
        renderGroups();
    end

    function groupNameEdited(~,~)
        previous=groupingDraft;
        captureGroupEdits();
        try
            nd2_group_hierarchy(groupingDraft);
        catch exception
            groupingDraft=previous;renderGroups();tell(exception.message,true);return
        end
        applyGroupRules();
        renderGroups();
    end

    function addChildGroup(~,~)
        addGroupNode(selectedGroupIndex);
    end

    function addGroupNode(parent,name)
        if busy,return;end
        captureGroupEdits();
        count=numel(groupingDraft.groupNames)+1;
        if nargin<2,name="Group "+count;end
        while any(strcmpi(name,groupingDraft.groupNames(groupingDraft.parentGroups==parent)))
            name=name+" new";
        end
        groupingDraft.groupNames(count,1)=name;
        groupingDraft.parentGroups(count,1)=parent;
        groupingDraft.matchModes(count,1)="any";
        groupingDraft.matchKeywords(count,1)="";
        groupingDraft.excludeKeywords(count,1)="";
        selectedGroupIndex=count;
        groupRulesDirty=true;
        applyGroupRules();
        renderGroups();
    end

    function groupRuleEdited(~,~)
        captureGroupEdits();
        applyGroupRules();
        renderGroups();
    end

    function assignmentEdited(~,event)
        if busy,return;end
        if ~isempty(event.Indices) && event.Indices(1,2)==1
            row=event.Indices(1,1);
            path=string(work.files{row});
            groupSelectionPaths(strcmpi(groupSelectionPaths,path))=[];
            if logical(event.NewData),groupSelectionPaths(end+1,1)=path;end
            updateGroupSelectionControls();
            return
        end
        captureGroupEdits();
        if ~isempty(event.Indices)
            row=event.Indices(1,1);
            if row<=numel(groupingDraft.manualOverrides)
                groupingDraft.manualOverrides(row)=true;
            end
        end
        renderGroups();
    end

    function updateGroupSelectionControls()
        count=numel(groupSelectionPaths);
        set(groupSelectionCount,'String',sprintf('%d selected',count));
        set(groupSelectAll,'Value',count>0 && count==numel(work.files));
        enable='off';if count>0 && ~busy,enable='on';end
        set([groupBatchTarget groupBatchApply],'Enable',enable);
    end

    function selectAllGroupFiles(~,~)
        if busy,return;end
        if get(groupSelectAll,'Value')
            groupSelectionPaths=string(work.files(:));
        else
            groupSelectionPaths=strings(0,1);
        end
        assignments=get(groupAssignments,'Data');
        assignments(:,1)=num2cell(ismember( ...
            lower(string(work.files(:))),lower(groupSelectionPaths)));
        set(groupAssignments,'Data',assignments);
        updateGroupSelectionControls();
    end

    function assignSelectedGroupFiles(~,~)
        if busy,return;end
        captureGroupEdits();
        rows=ismember(lower(string(work.files(:))),lower(groupSelectionPaths));
        if ~any(rows),return;end
        groupingDraft.groupNumbers(rows)=get(groupBatchTarget,'Value');
        groupingDraft.manualOverrides(rows)=true;
        renderGroups();
    end

    function rematchAllGroups(~,~)
        captureGroupEdits();
        if ~get(keepManualAssignments,'Value')
            groupingDraft.manualOverrides(:)=false;
        end
        applyGroupRules();
        renderGroups();
    end

    function applyGroupRules(unchangedPaths)
        originalNames=groupingDraft.groupNames;
        originalManual=groupingDraft.manualOverrides;
        if nargin>0 && ~groupRulesDirty
            % Added files may use the saved rules without moving existing rows.
            groupingDraft.manualOverrides=originalManual | ...
                ismember(lower(groupingDraft.filePaths),lower(string(unchangedPaths(:))));
        end
        groupingDraft=nd2_match_workspace_groups(work.files,groupingDraft);
        groupingDraft.groupNames=originalNames;
        groupingDraft.manualOverrides=originalManual;
        groupRulesDirty=false;
    end

    function [groups,valid,message]=readGroups(requirePopulated)
        captureGroupEdits();
        if groupRulesDirty,applyGroupRules();renderGroups();end
        groups=groupingDraft;
        valid=false;message='';
        names=strip(string(groups.groupNames(:)));
        try
            tree=nd2_group_hierarchy(groups);
        catch exception
            message=exception.message;return
        end
        numbers=double(groups.groupNumbers(:));
        if numel(numbers)~=numel(work.files) || ...
                any(~isfinite(numbers) | numbers<1 | ...
                numbers>numel(names) | numbers~=round(numbers))
            message='Assign every ND2 recording to a valid group number.';
            return
        end
        if requirePopulated
            if any(~tree.isLeaf(numbers))
                message='Some files are assigned to a parent group. Assign them to a final subgroup before cycle selection.';
                return
            end
            if any(~ismember(find(tree.isLeaf),numbers))
                message='Every final subgroup needs at least one ND2 recording before cycle selection.';
                return
            end
        end
        groups.groupNames=names;
        groups.groupNumbers=numbers;
        groups.filePaths=string(work.files(:));
        valid=true;
    end

    function updateMethodSummary(varargin)
        enabled=logical(arrayfun(@(h)get(h,'Value'),methodChecks));
        activeStages=double(any(enabled(1:4)))+double(enabled(5))+ ...
            sum(enabled(6:end));
        if activeStages==0
            set(methodsSummary,'String', ...
                {'No cycle filters selected | 0 screening windows per group', ...
                'Whole-recording filters and the cycle-retention limit still apply.'}, ...
                'ForegroundColor',theme.muted);
        else
            set(methodsSummary,'String',sprintf( ...
                '%d of %d methods selected  |  %d screening window(s) per included group', ...
                sum(enabled),numel(enabled),activeStages),'ForegroundColor',theme.primary);
        end
        updateWorkflowButton();
    end

    function [setup, valid, message] = readSetup(requireFilters)
        setup=work.setup; valid=false; message='';
        setup.cycleSelectionMethods=logical(arrayfun( ...
            @(h)get(h,'Value'),methodChecks));
        roiValues={'full','auto'}; polarityValues={'positive','negative','auto'};
        setup.extraction.ROIMode=roiValues{get(roi,'Value')};
        setup.extraction.Polarity=polarityValues{get(polarity,'Value')};
        setup.extraction.NormalizeFullTrace=logical(get(normalizeTrace,'Value'));
        if isCalcium
            alignmentValues={'amp5','dvdt_zero'};
            setup.extraction.CalciumAlignment=alignmentValues{get(caAlignment,'Value')};
            scaleValues={'normalized','rfu'};
            setup.calciumOutputScale=scaleValues{get(caOutputScale,'Value')};
        end
        values=arrayfun(@(h)str2double(get(h,'String')),[medianEdit series channel zplane]);
        if ~isreal(values) || any(~isfinite(values)|values<1|values~=round(values))
            message='Extraction settings require positive whole numbers.'; return
        end
        setup.extraction.MedianWindowFrames=values(1); setup.extraction.Series=values(2);
        setup.extraction.Channel=values(3); setup.extraction.ZPlane=values(4);
        setup.retention.limitMode='maximum';
        setup.retention.maximumPerRecording=str2double(get(maximumEdit,'String'));
        if get(limitMode,'Value')==2
            setup.retention.limitMode='all'; setup.retention.maximumPerRecording=Inf;
        elseif ~isreal(setup.retention.maximumPerRecording) || ~isfinite(setup.retention.maximumPerRecording)||setup.retention.maximumPerRecording<1|| ...
                setup.retention.maximumPerRecording~=round(setup.retention.maximumPerRecording)
            message='Cycle maximum must be a positive whole number.'; return
        end
        modes={'individual','per_file_mean'}; setup.retention.outputMode=modes{get(meanMode,'Value')};
        setup.policy.exportIndividualResults=logical(get(individual,'Value'));
        scopes=["all_processed","selected_only"]; setup.policy.nd2ExportScope=scopes(get(scope,'Value'));
        for choiceIndex=1:numel(outputCatalog)
            setup.policy.individualOutputs.(outputCatalog(choiceIndex).key)= ...
                logical(get(outputChecks(choiceIndex),'Value'));
        end
        setup.skipPreliminaryFilters=logical(get(skipPreliminary,'Value'));
        limits=nan(1,numel(filterNames));
        for j=1:numel(filterNames)
            entered=strtrim(get(filterEdits(j),'String'));
            if (~requireFilters || setup.skipPreliminaryFilters) && strcmpi(entered,'Auto'),continue;end
            limits(j)=str2double(entered);
            if ~isreal(limits(j))||~isfinite(limits(j))||limits(j)<0||(j==1&&limits(j)<=0)
                if setup.skipPreliminaryFilters,limits(j)=NaN;continue;end
                message=['Enter a valid ' filterNames{j} '. Process recordings to fill Auto values.'];return
            end
        end
        setup.targetBPM=limits(1);
        setup.bpmTolerance=limits(2);
        if isCalcium
            setup.maximumCycleSD=limits(3);
            setup.maximumDecayRelativeStd=limits(4:5);
        else
            setup.maximumAPDRelativeStd=limits(3:6);
        end
        valid=true;
    end

    function refresh(varargin)
        filterEnable='on';
        if busy || get(skipPreliminary,'Value'),filterEnable='off';end
        set([filterEdits suggestButton],'Enable',filterEnable);
        removalRows=removalRows(removalRows>=1 & removalRows<=numel(work.files));
        updateRemoveButton();
        if get(limitMode,'Value')==2,set(maximumEdit,'Enable','off');else,set(maximumEdit,'Enable','on');end
        if isCalcium && get(meanMode,'Value')==2
            set(weightHelp,'String','Screen one mean curve per ND2.');
        elseif isCalcium
            set(weightHelp,'String','Equal cycle weight: pool retained cycles.');
        elseif get(meanMode,'Value')==2
            set(weightHelp,'String',{'Average each file first, then screen its mean curve.', ...
                'The cycle limit applies before averaging.'});
        else
            set(weightHelp,'String',{'Pool all retained cycles.', 'Files with more retained cycles contribute more.'});
        end
        updateIndividualPolicy();
        updateTable();
    end

    function updateIndividualPolicy(varargin)
        enabled=logical(get(individual,'Value'));
        if enabled && ~busy,controlEnable='on';else,controlEnable='off';end
        set([outputChecks outputAll outputNone],'Enable',controlEnable);
        count=sum(arrayfun(@(h)logical(get(h,'Value')),outputChecks));
        if ~enabled
            message='Individual ND2 export is off. Enable it above, then choose one or more file types.';
        elseif count==0
            message='Choose at least one file type to save for each ND2, or turn off individual export.';
        elseif get(scope,'Value')==1
            message=sprintf(['%d file types per ND2 | Uses all valid pre-screen cycles; ' ...
                'later screening does not change these files.'],count);
        else
            message=sprintf('%d file types per ND2 | Uses final retained ND2 files and cycles.',count);
        end
        color=theme.muted;
        if enabled && count==0,color=theme.danger;end
        set(policyHelp,'String',message,'TooltipString',message,'ForegroundColor',color);
    end

    function selectAllIndividualOutputs(~,~)
        if busy,return;end
        set(outputChecks,'Value',1);
        updateIndividualPolicy();
    end

    function clearIndividualOutputs(~,~)
        if busy,return;end
        set(outputChecks,'Value',0);
        updateIndividualPolicy();
    end

    function valid=validateIndividualOutputs(setup)
        valid=~setup.policy.exportIndividualResults || ...
            any(structfun(@logical,setup.policy.individualOutputs));
        if ~valid
            set(pages,'SelectedTab',setupPage);
            tell('Choose at least one per-ND2 file type, or turn off individual ND2 export.',true);
        end
    end

    function updateTable()
        checked=false(numel(work.files),1);
        checked(removalRows)=true;
        data=cell(numel(work.files),tableColumnCount); passed=0; ready=0;
        [setup,valid]=readSetup(true);
        [extractSetup,extractValid]=readSetup(false);
        for j=1:numel(work.files)
            [~,name]=fileparts(work.files{j});
            data(j,:)=[{checked(j),name,'Not processed'}, ...
                num2cell(nan(1,tableColumnCount-3))];
            if isempty(work.results{j})
                if ~isempty(work.errors{j}),data{j,3}=['Failed: ' work.errors{j}];end
                continue
            end
            r=work.results{j}; bp=r.summary.beatRate_bpm;
            if isCalcium
                [~,~,decayRelativeStd]=cand2_decay_std_metrics(r,false);
                if isfield(r,'beatMatrixUnnormalized')
                    cycleSD=nd2_group_cycle_sd(r.beatMatrixUnnormalized);
                else
                    cycleSD=NaN;
                end
                relativeStd=[cycleSD decayRelativeStd];
            else
                [~,~,relativeStd]=apnd2_apd_std_metrics(r,false);
            end
            data(j,4:end)=num2cell([bp relativeStd]);
            if isfield(r,'importedSelectionLocked') && r.importedSelectionLocked
                ready=ready+1;passed=passed+(~isfield(r,'groupIncluded') || r.groupIncluded);
                data{j,3}='Imported: saved selection preserved';continue
            end
            if ~extractValid || ~matchesExtraction(r,extractSetup.extraction)
                data{j,3}='Extraction changed: reprocess';continue
            end
            ready=ready+1;
            if setup.skipPreliminaryFilters
                data{j,3}='Ready: preliminary filters skipped';passed=passed+1;continue
            end
            if ~valid,data{j,3}='Processed: set filter limits';continue;end
            if ~isfinite(bp)||abs(bp-setup.targetBPM)>setup.bpmTolerance
                data{j,3}='Excluded: BPM';
            elseif isCalcium && (~isfinite(relativeStd(1))|| ...
                    relativeStd(1)>setup.maximumCycleSD)
                data{j,3}='Excluded: Ca-cycle variability';
            elseif isCalcium && (any(~isfinite(relativeStd(2:3))) || ...
                    any(relativeStd(2:3)>setup.maximumDecayRelativeStd))
                labels=["Decay30","Decay75"];
                failed=~isfinite(relativeStd(2:3)) | relativeStd(2:3)>setup.maximumDecayRelativeStd;
                data{j,3}=char("Excluded: "+join(labels(failed)," + ")+" variability");
            elseif ~isCalcium && (any(~isfinite(relativeStd))|| ...
                    any(relativeStd>setup.maximumAPDRelativeStd))
                data{j,3}='Excluded: relative APD variability';
            else
                data{j,3}='Pass: ready for cycle selection';passed=passed+1;
            end
        end
        set(fileTable,'Data',data);
        tell(sprintf('%d recordings | %d processed with these settings | %d pass the current limits',numel(work.files),ready,passed),false);
    end

    function processFiles(~,~)
        if busy,return;end
        [setup,valid,message]=readSetup(false);
        if ~valid,tell(message,true);return;end
        if isempty(work.files),tell('Add ND2 files or choose a folder first.',true);return;end
        indices=1:numel(work.files);
        indices=indices(~cellfun(@isImportedLocked,work.results));
        for sourceIndex=1:numel(work.sourceProjects)
            source=work.sourceProjects{sourceIndex};
            if isfield(source,'files')
                archivedFailure=ismember(lower(string(work.files(indices))),lower(string(source.files))) & ...
                    ~cellfun(@isempty,work.errors(indices));
                indices=indices(~archivedFailure);
            end
        end
        if isempty(indices)
            tell('Imported recordings already have processed results. Continue to grouping and export.',false);
            return
        end
        [groups,valid,message]=readGroups(true);
        if ~valid,tell(message,true);return;end
        setup.grouping=groups;
        if ~isdeployed && isequal(processor,@nd2_process) && ~wv_ensure_reader()
            tell('Processing paused. Install Bio-Formats to read ND2 recordings, then retry.',true);
            return
        end
        recoveryFailure='';
        try
            resume=false;
            if resumeAvailable
                [prior,done]=wv_recovery('restore',work.recoveryFolder);
                if isequal(prior.files,work.files) && isequaln(prior.setup.extraction,setup.extraction)
                    pending=indices(~done(indices));
                    if ~isempty(pending)
                        choice=questdlg(sprintf('Reuse %d completed recordings and process %d remaining or failed recordings?', ...
                            numel(indices)-numel(pending),numel(pending)), ...
                            'Resume processing','Resume','Process all','Cancel','Resume');
                        if isempty(choice) || strcmp(choice,'Cancel'),return;end
                        resume=strcmp(choice,'Resume');
                    end
                else
                    choice=questdlg('The files or extraction settings changed. Start a new batch?', ...
                        'Recovery','Process all','Cancel','Cancel');
                    if ~strcmp(choice,'Process all'),return;end
                end
            end
            if resume
                wv_recovery('settings',work.recoveryFolder,setup);
                wv_recovery('log',work.recoveryFolder,sprintf( ...
                    'Resumed | %d reused | %d remaining or failed',numel(indices)-numel(pending),numel(pending)));
                work.results(indices)=prior.results(indices);
                work.errors(indices)=prior.errors(indices);
                indices=pending;
            else
                base=work;base.setup=setup;
                work.recoveryFolder=wv_recovery('begin',wv_recovery('root',analysisMode),base,indices);
                clear base
            end
            clear prior
            resumeAvailable=true;
        catch problem
            errordlg(['Could not prepare automatic recovery. ' problem.message],'Processing paused');
            return
        end
        work.results(indices)={[]};work.errors(indices)={[]};
        if ~isempty(work.initialSnapshot),work.initialSnapshot(indices)={[]};end
        busy=true;stopRequested=false; toggleBusy(true);
        resetProcessMonitor(numel(indices));
        appendProcessLog(sprintf('Processing %d recordings. Checkpoints enabled.',numel(indices)));
        batchStartedAt=tic;
        work.processedDuringSession=true;
        cleanup=onCleanup(@finishBusy);
        for position=1:numel(indices)
            fileIndex=indices(position);
            if stopRequested,break;end
            batchPosition=position;
            currentProcessingIndex=fileIndex;
            lastProgressUpdate=tic;
            fileStartedAt=tic;
            opts=setup.extraction; opts.ProgressFcn=@progress;
            [~,recordingName]=fileparts(work.files{fileIndex});
            updateProcessMonitor(0,'Starting ND2 reader...');
            stamp=wv_recovery('stamp',work.files{fileIndex});
            appendProcessLog(sprintf('Started: %s',work.files{fileIndex}));
            tell(sprintf('Processing %s',work.files{fileIndex}),false);drawnow;
            work.results{fileIndex}=[]; work.errors{fileIndex}=[];
            try
                work.results{fileIndex}=processor(string(work.files{fileIndex}),opts);
                if isCalcium
                    work.results{fileIndex}=cand2_set_output_scale( ...
                        work.results{fileIndex},setup.calciumOutputScale);
                end
                batchCompleted=batchCompleted+1;
                result=work.results{fileIndex};
                completedMessage=sprintf('Completed in %.1f s: %d cycles | %.2f BPM', ...
                    toc(fileStartedAt),size(result.beatMatrix,2),result.summary.beatRate_bpm);
                if mod(position, 10)==0 || position==numel(indices)
                    updateTable();
                end
                updateProcessMonitor(1,completedMessage);
                appendProcessLog(sprintf('Completed: %s (%.1f s)', ...
                    recordingName,toc(fileStartedAt)));
            catch exception
                work.results{fileIndex}=[];
                if strcmp(exception.identifier,'APND2:Cancelled')
                    stopRequested=true;
                    appendProcessLog(sprintf('Stopped while processing: %s',recordingName));
                else
                    work.errors{fileIndex}=exception.message;
                    batchFailed=batchFailed+1;
                    if mod(position, 10)==0 || position==numel(indices)
                        updateTable();
                    end
                    updateProcessMonitor(1,'Failed; see the file table for details.');
                    appendProcessLog(sprintf('Failed: %s (%.1f s) | %s', ...
                        recordingName,toc(fileStartedAt),exception.message));
                end
            end
            if ~isempty(work.results{fileIndex}) || ~isempty(work.errors{fileIndex})
                try
                    wv_recovery('record',work.recoveryFolder,work,fileIndex,stamp);
                catch problem
                    recoveryFailure=problem.message;stopRequested=true;
                end
            end
        end
        if ~stopRequested,fillSuggestions(false);end
        clear cleanup;
        finishProcessMonitor(stopRequested);
        if stopRequested
            tell(sprintf(['Processing stopped after %.1f min. Completed ' ...
                'recordings remain available.'],toc(batchStartedAt)/60),false);
        else
            tell(sprintf('Processing complete in %.1f min: %d succeeded, %d failed.', ...
                toc(batchStartedAt)/60,batchCompleted,batchFailed),batchFailed>0);
        end
        if stopRequested || batchFailed>0
            set(processButton,'String','Resume processing...');
        else
            set(processButton,'String','Process all recordings');
        end
        if ~isempty(recoveryFailure)
            errordlg(['Recovery write failed. Keep this window open. ' recoveryFailure],'Automatic recovery');
            return
        end
        if cancelAfterStop,finishClosing();end
    end

    function keepGoing = progress(fraction,message)
        refreshInterval=0.15;
        if batchTotal>=50,refreshInterval=0.35;end
        if fraction>=1 || toc(lastProgressUpdate)>=refreshInterval
            updateProcessMonitor(fraction,message);
            tell(sprintf('%3.0f%%  %s',fraction*100,message),false);
            drawnow limitrate;
            lastProgressUpdate=tic;
        end
        keepGoing=~stopRequested && isgraphics(window);
    end

    function resetProcessMonitor(totalCount)
        batchPosition=0;
        batchTotal=totalCount;
        batchCompleted=0;
        batchFailed=0;
        currentProcessingIndex=0;
        set(monitorHeadline,'String',sprintf('Preparing %d recordings',totalCount));
        set(monitorFile,'String','Starting batch...','TooltipString','Starting batch...');
        set(monitorStep,'String','Initializing processing.','TooltipString','Initializing processing.');
        set(progressFill,'Position',[0 0 0.001 1]);
        timestamp=char(datetime('now','Format','HH:mm:ss'));
        set(monitorLog,'String',{sprintf('%s  Processing started (%d recordings).', ...
            timestamp,totalCount)},'Value',1,'ForegroundColor',theme.muted);
        drawnow;
    end

    function updateProcessMonitor(fileFraction,message)
        if batchTotal<1 || currentProcessingIndex<1 || ~isgraphics(window),return;end
        fileFraction=max(0,min(1,double(fileFraction)));
        overall=((batchPosition-1)+fileFraction)/batchTotal;
        [~,recordingName]=fileparts(work.files{currentProcessingIndex});
        headline=sprintf('File %d of %d  |  %3.0f%% overall', ...
            batchPosition,batchTotal,100*overall);
        fileText=sprintf('%s  |  %3.0f%%',recordingName,100*fileFraction);
        set(monitorHeadline,'String',headline,'TooltipString',headline);
        set(monitorFile,'String',fileText,'TooltipString',work.files{currentProcessingIndex});
        set(monitorStep,'String',message,'TooltipString',message);
        set(progressFill,'Position',[0 0 max(0.001,overall) 1]);
    end

    function appendProcessLog(message)
        if ~isempty(work.recoveryFolder)
            try
                wv_recovery('log',work.recoveryFolder,message);
            catch problem
                recoveryFailure=problem.message;stopRequested=true;
            end
        end
        if ~isgraphics(monitorLog),return;end
        entries=get(monitorLog,'String');
        if ischar(entries)
            entries={entries};
        end
        timestamp=char(datetime('now','Format','HH:mm:ss'));
        entries=[entries(:); {sprintf('%s  %s',timestamp,message)}];
        if numel(entries)>100
            entries=entries(end-99:end);
        end
        set(monitorLog,'String',entries,'Value',numel(entries));
        drawnow limitrate;
    end

    function finishProcessMonitor(wasStopped)
        attempted=batchCompleted+batchFailed;
        if wasStopped
            headline=sprintf('Stopped  |  %d of %d attempted',attempted,batchTotal);
            message=sprintf('%d succeeded, %d failed; completed results were kept.', ...
                batchCompleted,batchFailed);
            appendProcessLog(sprintf('Stopped: %d succeeded, %d failed.', ...
                batchCompleted,batchFailed));
        else
            headline=sprintf('Complete  |  %d of %d processed',attempted,batchTotal);
            message=sprintf('%d succeeded, %d failed.',batchCompleted,batchFailed);
            set(progressFill,'Position',[0 0 1 1]);
            appendProcessLog(sprintf('Batch complete: %d succeeded, %d failed.', ...
                batchCompleted,batchFailed));
        end
        set(monitorHeadline,'String',headline,'TooltipString',headline);
        set(monitorStep,'String',message,'TooltipString',message);
    end

    function finishBusy()
        busy=false; %#ok<MOCUP> Cleanup is explicitly cleared before processing returns.
        if isgraphics(window),toggleBusy(false);end
    end

    function toggleBusy(value)
        controls=findall(window,'Type','uicontrol');
        if value,enable='off';else,enable='on';end
        set(controls,'Enable',enable);
        set(fileTable,'ColumnEditable',[~value false(1,tableColumnCount-1)]);
        if value
            set(stopButton,'Enable','on');
            set(monitorLog,'Enable','on');
        else
            set(stopButton,'Enable','off');refresh();
            updateGroupSelectionControls();
        end
    end

    function suggestLimits(~,~)
        fillSuggestions(true);refresh();
    end

    function fillSuggestions(force)
        if get(skipPreliminary,'Value'),return;end
        indices=find(~cellfun(@isempty,work.results));
        if isempty(indices),return;end
        bpm=cellfun(@(r)r.summary.beatRate_bpm,work.results(indices));
        finite=bpm(isfinite(bpm)); if isempty(finite),return;end
        target=round(median(finite),2); tolerance=round(max(2,0.05*target),2);
        putSuggestion(1,target,force);putSuggestion(2,tolerance,force);
        target=str2double(get(filterEdits(1),'String')); tolerance=str2double(get(filterEdits(2),'String'));
        relativeStd=nan(numel(indices),numel(filterNames)-2);
        for j=1:numel(indices)
            if isCalcium
                r=work.results{indices(j)};
                if isfield(r,'beatMatrixUnnormalized')
                    relativeStd(j,1)=nd2_group_cycle_sd(r.beatMatrixUnnormalized);
                end
                [~,~,relativeStd(j,2:3)]=cand2_decay_std_metrics(r,false);
            else
                [~,~,relativeStd(j,:)]= ...
                    apnd2_apd_std_metrics(work.results{indices(j)},false);
            end
        end
        eligible=isfinite(bpm(:))&abs(bpm(:)-target)<=tolerance& ...
            all(isfinite(relativeStd),2);
        if ~any(eligible),return;end
        for j=1:size(relativeStd,2)
            values=relativeStd(eligible,j);
            center=median(values); madValue=median(abs(values-center));
            if numel(values)<3 || madValue<=eps
                limit=max(values)*1.05+eps;
            else
                limit=center+2.5*madValue;
            end
            limit=max(0,limit);
            putSuggestion(j+2,limit,force);
        end
    end

    function putSuggestion(index,value,force)
        if force||strcmpi(strtrim(get(filterEdits(index),'String')),'Auto')
            if index>=3
                value=ceil(value*10000)/10000;
                set(filterEdits(index),'String',sprintf('%.4f',value));
            else
                set(filterEdits(index),'String',sprintf('%.3f',value));
            end
        end
    end

    function [setup,ready]=readScreenSetup()
        ready=false;
        setup=work.setup;
        indices=find(~cellfun(@isempty,work.results));
        if isempty(indices),tell('Process at least one recording before continuing.',true);return;end
        fillSuggestions(false);
        [setup,valid,message]=readSetup(true);
        if ~valid,tell(message,true);return;end
        if ~validateIndividualOutputs(setup),return;end
        [groups,valid,message]=readGroups(true);
        if ~valid,set(pages,'SelectedTab',groupsPage);tell(message,true);return;end
        setup.grouping=groups;
        current=indices(~cellfun(@isImportedLocked,work.results(indices)));
        if any(~cellfun(@(r)matchesExtraction(r,setup.extraction),work.results(current)))
            tell('Extraction settings changed. Reprocess the affected recordings first.',true);return
        end
        ready=true;
    end

    function startScreen()
        [setup,ready]=readScreenSetup();
        if ~ready,return;end
        [~,~,report]=nd2_workspace_screening(work.results,alignedInitial(),setup);
        if ~any(report.Included)
            set(pages,'SelectedTab',setupPage);
            tell('No recording passes all limits. Adjust the filters before continuing.',true);return
        end
        try
            work.results=resultsWithOutputScale(work.results,setup);
        catch exception
            tell(exception.message,true);return
        end
        rememberSettings(setup);
        work.setup=setup; output=work; action='screen'; uiresume(window);
    end

    function rememberSettings(setup)
        if ~resumeAvailable,return;end
        try
            data=load(fullfile(work.recoveryFolder,'batch.mat'),'payload');
            original=data.payload.work;
            if isequal(original.files,work.files) && isequaln(original.setup.extraction,setup.extraction)
                wv_recovery('settings',work.recoveryFolder,setup);
            else
                work.recoveryFolder='';resumeAvailable=false;
            end
        catch problem
            errordlg(['Could not update recovery settings. ' problem.message],'Automatic recovery');
        end
    end

    function saveOnly(~,~)
        [setup,valid,message]=readSetup(false);
        if ~valid,tell(message,true);return;end
        if ~validateIndividualOutputs(setup),return;end
        [groups,valid,message]=readGroups(false);
        if ~valid,set(pages,'SelectedTab',groupsPage);tell(message,true);return;end
        setup.grouping=groups;
        rememberSettings(setup);
        candidate=work;
        candidate.setup=setup;
        try
            candidate.results=resultsWithOutputScale(candidate.results,setup);
        catch exception
            tell(exception.message,true);return
        end
        if ~isempty(onSave)
            onSave(candidate);
        end
        work=candidate;
        savedOutput=work;
        hasSaved=true;
        tell('Saved. Continue editing, start cycle selection, or close with X.',false);
    end

    function results=resultsWithOutputScale(results,setup)
        if ~isCalcium,return;end
        for resultIndex=find(~cellfun(@isempty,results))
            if isImportedLocked(results{resultIndex}),continue;end
            results{resultIndex}=cand2_set_output_scale( ...
                results{resultIndex},setup.calciumOutputScale);
        end
    end

    function initial=alignedInitial()
        initial=cell(size(work.files));
        if numel(work.initialSnapshot)==numel(work.files),initial=work.initialSnapshot;end
    end

    function addFiles(~,~)
        captureGroupEdits();
        unchangedPaths=groupingDraft.filePaths;
        [names,folder]=uigetfile({'*.nd2','Nikon ND2 (*.nd2)'},'Add recordings',work.rootDirectory,'MultiSelect','on');
        if isequal(names,0),return;end
        if ischar(names),names={names};end
        if isempty(work.files),work.rootDirectory=folder;end
        work.initialSnapshot=alignedInitial();
        for j=1:numel(names)
            path=fullfile(folder,names{j});
            if ~any(strcmpi(path,work.files))
                work.files{end+1}=path;work.results{end+1}=[];work.errors{end+1}=[];
                work.initialSnapshot{end+1}=[];
            end
        end
        groupingDraft=nd2_reconcile_workspace_groups( ...
            work.files,work.rootDirectory,groupingDraft);
        applyGroupRules(unchangedPaths);
        renderGroups();
        refresh();
    end

    function selectRemovalRows(~,event)
        if busy || isempty(event.Indices) || event.Indices(2)~=1,return;end
        row=event.Indices(1);
        if row<1 || row>numel(work.files),return;end
        if logical(event.NewData)
            removalRows=union(removalRows,row);
        else
            removalRows(removalRows==row)=[];
        end
        updateRemoveButton();
    end

    function updateRemoveButton()
        count=numel(removalRows);
        caption='Remove selected';
        if count>0,caption=sprintf('Remove selected (%d)',count);end
        set(removeButton,'String',caption);
        if busy || count==0
            set(removeButton,'Enable','off');
        else
            set(removeButton,'Enable','on');
        end
    end

    function removeSelectedFiles(~,~)
        if busy,return;end
        captureGroupEdits();
        rows=unique(removalRows(removalRows>=1 & ...
            removalRows<=numel(work.files)));
        if isempty(rows)
            tell('Check one or more boxes in the Remove column first.',true);
            return
        end
        removeRecordingRows(rows);
    end

    function removeRecordingRows(rows)
        work.initialSnapshot=alignedInitial();work.initialSnapshot(rows)=[];
        work.files(rows)=[];
        work.results(rows)=[];
        work.errors(rows)=[];
        groupingDraft=nd2_reconcile_workspace_groups( ...
            work.files,work.rootDirectory,groupingDraft);
        renderGroups();
        removedCount=numel(rows);
        removalRows=[];
        refresh();
        tell(sprintf(['Removed %d recording(s) from this workspace. ' ...
            'Original ND2 files were not deleted.'],removedCount),false);
    end

    function chooseFolder(~,~)
        captureGroupEdits();
        unchangedPaths=groupingDraft.filePaths;
        folder=uigetdir(work.rootDirectory,'Choose a folder of ND2 recordings');
        if isequal(folder,0),return;end
        entries=dir(fullfile(folder,'**','*'));
        entries=entries(~[entries.isdir] & endsWith({entries.name},'.nd2','IgnoreCase',true));
        if isempty(entries)
            tell('This folder contains no ND2 files. The current list is unchanged.',true);
            return
        end
        if ~isempty(work.files)
            choice=questdlg('Replace the current recordings and results with the selected folder?', ...
                'Choose folder','Replace list','Cancel','Cancel');
            if ~strcmp(choice,'Replace list'),return;end
        end
        paths=arrayfun(@(e)fullfile(e.folder,e.name),entries,'UniformOutput',false);
        work.files=reshape(sort(paths(:)),1,[]);
        work.initialSnapshot={};
        work.sourceProjects={};work.sourceArchives=strings(0,1);
        work.results=cell(size(work.files));work.errors=cell(size(work.files));work.rootDirectory=folder;
        groupingDraft=nd2_reconcile_workspace_groups( ...
            work.files,work.rootDirectory,groupingDraft);
        applyGroupRules(unchangedPaths);
        renderGroups();
        removalRows=[];
        set(fileTable,'Data',cell(0,tableColumnCount));set(filterEdits,'String','Auto');refresh();
    end

    function cancel(~,~)
        if busy,stopRequested=true;cancelAfterStop=true;return;end
        finishClosing();
    end

    function closeWorkspace(~,~)
        if busy,stopRequested=true;cancelAfterStop=true;return;end
        finishClosing();
    end

    function finishClosing()
        if hasSaved
            output=savedOutput;
            action='save';
        end
        uiresume(window);
    end

    function stop(~,~)
        stopRequested=true;
    end

    function tell(message,isError)
        color=theme.muted;if isError,color=theme.danger;end
        set(status,'String',message,'TooltipString',message,'ForegroundColor',color);
    end

    function selectWorkspacePage(index)
        if busy,return;end
        active=get(pages,'SelectedTab');
        if isequal(active,groupsPage) && index>1
            if index~=2
                tell('Continue to Setup & processing before choosing cycle selection methods.',true);
                return
            end
            if isempty(work.files)
                tell('Add recordings or import a project before continuing.',true);return
            end
            [~,valid,message]=readGroups(true);
            if ~valid,tell(message,true);return;end
        elseif isequal(active,setupPage) && index==3
            [~,ready]=readScreenSetup();
            if ~ready,return;end
        end
        set(pages,'SelectedTab',pageTabs(index));
    end

    function advanceWorkflow(~,~)
        active=get(pages,'SelectedTab');
        if isequal(active,groupsPage)
            selectWorkspacePage(2);
        elseif isequal(active,setupPage)
            selectWorkspacePage(3);
        elseif ~busy
            startScreen();
        end
    end

    function updateWorkflowButton()
        active=get(pages,'SelectedTab');
        if isequal(active,groupsPage)
            caption='Next: Setup & processing';
        elseif isequal(active,setupPage)
            caption='Next: Cycle selection methods';
        elseif any(arrayfun(@(control)get(control,'Value'),methodChecks))
            caption='Start manual cycle selection';
        else
            caption='Continue without cycle filters';
        end
        set(screenButton,'String',caption);
    end

    function updatePageNavigation(varargin)
        if ~isgraphics(window) || strcmp(get(window,'BeingDeleted'),'on') || ...
                ~isgraphics(pages) || ~all(isgraphics(pageContents)) || ...
                ~all(isgraphics(pageButtons))
            return
        end
        active=get(pages,'SelectedTab');
        updateWorkflowButton();
        if isequal(active,groupsPage) || busy
            set(pageButtons(3),'Enable','off');
        else
            set(pageButtons(3),'Enable','on');
        end
        for index=1:numel(pageTabs)
            selected=isequal(active,pageTabs(index));
            if selected
                set(pageContents(index),'Visible','on');
                set(pageButtons(index),'BackgroundColor',theme.primary, ...
                    'ForegroundColor','w');
            else
                set(pageContents(index),'Visible','off');
                set(pageButtons(index),'BackgroundColor',theme.surface, ...
                    'ForegroundColor',theme.text);
            end
        end
    end

    function resize(varargin)
        captureGroupEdits();
        % Keep geometry changes outside this callback. A forced minimum can
        % repeatedly conflict with the window manager on smaller displays.
        tablePosition=getpixelposition(fileTable);
        if isCalcium
            widths={78,max(150,tablePosition(3)-718),220,70,110,115,115};
        else
            widths={78,max(150,tablePosition(3)-858), ...
                220,70,115,115,115,115};
        end
        set(fileTable,'ColumnWidth',widths);
        layoutGroupTables();
    end
end

function locked=isImportedLocked(result)
locked=~isempty(result) && isfield(result,'importedSelectionLocked') && result.importedSelectionLocked;
end

function matches = matchesExtraction(result,options)
matches=isfield(result,'options');
if ~matches,return;end
fields={'ROIMode','Polarity','MedianWindowFrames','Series','Channel','ZPlane'};
for k=1:numel(fields)
    name=fields{k};
    if ~isfield(result.options,name)||~isequal(string(result.options.(name)),string(options.(name)))
        matches=false;return
    end
end
resultNormalized=false;
if isfield(result.options,'NormalizeFullTrace')
    resultNormalized=logical(result.options.NormalizeFullTrace);
end
matches=matches && resultNormalized==logical(options.NormalizeFullTrace);
if isfield(options,'AnalysisMode') && strcmpi(options.AnalysisMode,'ap')
    matches=matches && apnd2_measurement_recipe(result)=="lab_v1_1_0";
end
if isfield(options,'CalciumAlignment')
    % Older saved results without this field used amp5.
    resultAlignment='amp5';
    if isfield(result.options,'CalciumAlignment')
        resultAlignment=result.options.CalciumAlignment;
    elseif isfield(result,'alignmentMethod') && strcmp(result.alignmentMethod,'dvdt_zero')
        resultAlignment='dvdt_zero';
    end
    matches=matches && strcmpi(resultAlignment,options.CalciumAlignment);
end
end

function h = label(parent,position,value,size,bold)
theme=nd2_ui_theme();
if isprop(parent,'BackgroundColor'),color=get(parent,'BackgroundColor');else,color=get(parent,'Color');end
h=uicontrol(parent,'Style','text','Units','normalized','Position',position,'String',value, ...
    'FontSize',size,'HorizontalAlignment','left','BackgroundColor',color,'ForegroundColor',theme.muted);
if bold,set(h,'FontWeight','bold','ForegroundColor',theme.text);end
end

function h = button(parent,position,value,callback,primary,tag)
theme=nd2_ui_theme();
h=uicontrol(parent,'Style','pushbutton','Units','normalized','Position',position,'String',value, ...
    'Callback',callback,'Tag',tag,'BackgroundColor',theme.surface);
if primary,set(h,'BackgroundColor',theme.primary,'ForegroundColor','w','FontWeight','bold');end
end
