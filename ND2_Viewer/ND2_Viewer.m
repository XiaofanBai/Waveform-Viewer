function fig = ND2_Viewer(startDirectory, varargin)
%ND2_VIEWER Single-Figure app for ND2 AP or Ca-transient analysis.
%
%   ND2_Viewer
%   ND2_Viewer(startDirectory)
%   ND2_Viewer(startDirectory, 'Visible', 'off')
%   ND2_Viewer(startDirectory, 'AnalysisMode', 'calcium')


if nargin < 1 || isempty(startDirectory)
    startDirectory = pwd;
end
parser = inputParser;
addParameter(parser, 'Visible', 'on', @(x) ischar(x) || isstring(x));
addParameter(parser, 'AnalysisMode', 'ap', @(x) ischar(x) || isstring(x));
addParameter(parser, 'Files', {}, @iscell);
addParameter(parser, 'SessionFile', '', @(x) ischar(x) || isstring(x));
addParameter(parser, 'Processor', @nd2_process, @(x) isa(x, 'function_handle'));
addParameter(parser, 'OpenFolderFcn', @openOutputDirectory, ...
    @(x) isa(x, 'function_handle'));
parse(parser, varargin{:});
visibility = char(parser.Results.Visible);
analysisMode = lower(string(parser.Results.AnalysisMode));
% The welcome page reads the saved mode and validates the archive once.
detectMode=analysisMode=="auto" && strlength(string(parser.Results.SessionFile))>0;
if detectMode
    [initialState,initialNote]=nd2_load_viewer_session(parser.Results.SessionFile,"auto");
    analysisMode=string(initialState.analysisMode);
end
if ~ismember(analysisMode, ["ap", "calcium"])
    error('APND2:BadAnalysisMode', 'AnalysisMode must be ap or calcium.');
end
isCalcium = analysisMode == "calcium";
app=wv_version();
if isCalcium
    windowName = [app.title ' | Calcium transients'];
    initialHeader = 'Choose the Ca alignment in the analysis workspace.';
    resultsRootName = "Ca_Transient_Results";
else
    windowName = [app.title ' | Optical action potentials'];
    initialHeader = 'AP measurement and alignment using maximum dV/dt (lab v1.1.0).';
    resultsRootName = "AP_Visualization_Results";
end
viewerDirectory = fileparts(mfilename('fullpath'));
bioFormatsDirectory = fullfile(prefdir,'WaveformViewer','BioFormats-8.5.0','bfmatlab');
if ~isdeployed && isfolder(bioFormatsDirectory)
    addpath(bioFormatsDirectory);
end

state = struct();
recoveryFolder='';
recoveryRoot=wv_recovery('root',analysisMode);
state.rootDirectory = char(startDirectory);
state.files = {};
state.relativeNames = {};
state.results = {};
state.errors = {};
state.groupScreeningReport = table();
state.processing = false;
state.stopRequested = false;
state.closeAfterStop = false;
state.currentIndex = 0;
state.batchIndex = 0;
state.batchCount = 0;
state.analysisMode = char(analysisMode);
if isCalcium
    state.analysisSetup = cand2_workspace_defaults();
else
    state.analysisSetup = apnd2_workspace_defaults();
end
state.cycleRetention = state.analysisSetup.retention;
state.initialSnapshot = {};
state.needsScreening = true;
state.lastOutputDirectory = '';
state.exportProgress = struct();
state.exportGrouping=struct();
state.exportOptions=struct();
state.sourceArchives=strings(0,1);
state.sourceProjects={};

theme = nd2_ui_theme();
viewerBounds = wv_viewer_bounds();
fig = figure('Name', windowName, ...
    'NumberTitle', 'off', 'WindowStyle', 'normal', 'Units', 'pixels', ...
    'Color', theme.background, 'MenuBar', 'none', 'ToolBar', 'figure', ...
    'OuterPosition', viewerBounds, ...
    'Resize', 'on', 'Visible', 'off', 'CloseRequestFcn', @onClose);
set(fig, 'DefaultUicontrolFontName', theme.font, ...
    'DefaultUicontrolFontSize', 10, 'DefaultAxesFontName', theme.font);
setFigureToolbarEnglish(fig);

reviewMenu=uimenu(fig,'Text','Review','Tag','wvReview');
uimenu(reviewMenu,'Text','Compare compiled measurements...','Tag','wvCompareCompiled', ...
    'MenuSelectedFcn',@compareCompiled);
peakGuide=[];
if isCalcium
    peakGuide=uimenu(reviewMenu,'Text','Show Ca peak threshold','Tag','wvCaThreshold', ...
        'Checked','off','MenuSelectedFcn',@toggleThreshold);
    uimenu(reviewMenu,'Text','Review Ca onsets...','Tag','wvReviewCaOnsets', ...
        'MenuSelectedFcn',@reviewOnsets);
    uimenu(reviewMenu,'Text','Inspect Ca kinetics...','Tag','wvInspectCaKinetics', ...
        'MenuSelectedFcn',@inspectKinetics);
end
recoveryMenu=uimenu(fig,'Text','Recovery','Tag','wvRecovery');
uimenu(recoveryMenu,'Text','Recover previous analysis...','MenuSelectedFcn',@recoverBatch);
uimenu(recoveryMenu,'Text','Open recovery folder','MenuSelectedFcn',@openRecovery);
uimenu(recoveryMenu,'Text','Discard saved progress...','MenuSelectedFcn',@discardRecovery);
helpMenu=uimenu(fig,'Text','Help','Tag','wvHelp');
for topic={'User Guide','How to Cite','License','About'}
    uimenu(helpMenu,'Text',topic{1},'MenuSelectedFcn',@(item,~)wv_help(item.Text));
end
brand = uiText(fig, app.name, 19, true);
if isCalcium, modeLabel = 'CALCIUM TRANSIENTS'; else, modeLabel = 'OPTICAL ACTION POTENTIALS'; end
brandDetail = uiText(fig, modeLabel, 9, false);
leftPanel = uipanel(fig, 'Units', 'pixels', 'BackgroundColor', theme.surface, ...
    'BorderType', 'line', 'HighlightColor', theme.border);
state.controls.oneClick = uiButton(leftPanel, 'Analysis workspace', @onOneClickFolder, true);
set(state.controls.oneClick, 'TooltipString', ...
    'Group recordings, process signals and review cycles.');
state.controls.openSession = uiButton(leftPanel,'Open session',@onOpenSession,false);
set(state.controls.openSession,'Tag','viewerOpenSession','TooltipString', ...
    'Reopen a saved viewer session or an AP/Ca analysis project without reading the original ND2 files.');
state.controls.reexport=uiButton(leftPanel,'Export results...',@onReexport,false);
set(state.controls.reexport,'Tag','viewerReexport','Enable','off','TooltipString', ...
    'Choose images, data files and group colors using the saved cycle selections.');
recordBrowserPanel = uipanel(leftPanel, 'Units', 'pixels', ...
    'BackgroundColor', theme.surface, 'BorderType', 'line', ...
    'HighlightColor', theme.border);
recordBrowserHeading = uiText(recordBrowserPanel, ...
    'Processed recordings', 11, true);
recordBrowserHint = uiText(recordBrowserPanel, ...
    'Select a recording to inspect its result.', 8, false);
state.controls.fileCount = uiText(recordBrowserPanel, ...
    'No recordings loaded', 9, false);
state.controls.fileList = uicontrol(recordBrowserPanel, ...
    'Style', 'listbox', 'Units', 'pixels', ...
    'String', {'Open Analysis workspace to add ND2 recordings'}, ...
    'BackgroundColor', theme.surface, 'ForegroundColor', theme.text, ...
    'Max', 1, 'Min', 0, 'Callback', @onSelectFile, 'FontSize', 9, ...
    'TooltipString', 'Select a processed ND2 recording to update the four result panels.');

[imageCard, imageHeading] = uiCard(fig, '01  FIELD & ROI');
[traceCard, traceHeading] = uiCard(fig, '02  COMPLETE TRACE');
[beatsCard, beatsHeading] = uiCard(fig, '03  ALIGNED CYCLES');
[metricsCard, metricsHeading] = uiCard(fig, '04  RECORDING METRICS');
state.controls.exportTrace = uiButton(traceCard, 'Export', ...
    @(~,event)exportRecordingPlot('trace','complete_trace',event), false);
set(state.controls.exportTrace,'Tag','viewerExportTrace','Enable','off', ...
    'TooltipString','Save the selected recording complete trace as a PNG with a matching time-series CSV.');
state.controls.exportCycles = uiButton(beatsCard, 'Export', ...
    @(~,event)exportRecordingPlot('beats','aligned_cycles',event), false);
set(state.controls.exportCycles,'Tag','viewerExportCycles','Enable','off', ...
    'TooltipString','Save the selected recording aligned cycles as a PNG with a matching time-series CSV.');
state.axes.image = axes(imageCard, 'Units', 'normalized', 'Position', [0.08 0.09 0.84 0.67]);
state.axes.trace = axes(traceCard, 'Units', 'normalized', 'Position', [0.13 0.21 0.74 0.55]);
state.axes.beats = axes(beatsCard, 'Units', 'normalized', 'Position', [0.12 0.18 0.83 0.62]);
state.controls.metrics = uitable(metricsCard, 'Units', 'pixels', ...
    'ColumnName', {'Metric', 'Value'}, 'ColumnWidth', {170, 'auto'}, ...
    'RowName', [], 'Data', emptyMetrics(isCalcium));
state.controls.header = uiText(fig, 'No recording selected', 16, true);
set(state.controls.header, 'TooltipString', initialHeader);
state.controls.headerDetail = uiText(fig, 'Import ND2 files to start your analysis.', 10, false);
state.controls.hint = uiText(fig, 'GROUP   >   PROCESS   >   SCREEN   >   REVIEW AND EXPORT', 9, false);
state.controls.status = uiText(fig, 'Ready. Open Analysis workspace to add or process ND2 recordings.', 10, false);
state.controls.openResults = uiButton(fig, 'Open results folder', @onOpenResults, false);
set(state.controls.openResults, 'Tag', 'openResultsFolder', 'Visible', 'off', ...
    'ForegroundColor', theme.primary, 'FontWeight', 'bold');
state.controls.stop = uiButton(fig, 'Stop processing', @onStop, false);
set(state.controls.stop, 'ForegroundColor', theme.danger, 'Enable', 'off');
progressTrack = uipanel(fig, 'Units', 'pixels', 'BorderType', 'none', 'BackgroundColor', theme.border);
state.controls.progressFill = uipanel(progressTrack, 'Units', 'normalized', ...
    'Position', [0 0 0.001 1], 'BorderType', 'none', 'BackgroundColor', theme.primary);
nd2_style_window(fig);
set(state.controls.stop, 'ForegroundColor', theme.danger);
set(state.controls.openResults, 'ForegroundColor', theme.primary, 'FontWeight', 'bold');
set(fig, 'SizeChangedFcn', @layoutViewer);
layoutViewer();
drawEmptyAxes();
% Native title, menu and toolbar dimensions settle when the window opens.
% Keep positioning out of SizeChangedFcn so a manual move always sticks.
set(fig,'Visible',visibility);
if strcmpi(visibility,'on'),drawnow nocallbacks;end
set(fig,'OuterPosition',viewerBounds);
layoutViewer();
if strlength(string(parser.Results.SessionFile))>0
    try
        if detectMode
            applySession(initialState,initialNote);
        else
            restoreSession(string(parser.Results.SessionFile));
        end
    catch exception
        delete(fig);
        rethrow(exception);
    end
elseif ~isempty(parser.Results.Files)
    loadPaths(parser.Results.Files, startDirectory);
elseif strcmpi(visibility,'on') && ~isempty(wv_recovery('list',recoveryRoot))
    choice=questdlg('Previous analysis detected. Review saved progress or start a new analysis?', ...
        'Waveform Viewer | Recovery','Recover analysis','Start new analysis','Recover analysis');
    if strcmp(choice,'Recover analysis'),recoverBatch([],[]);end
end

    function openRecovery(~,~)
        if ~isfolder(recoveryRoot),mkdir(recoveryRoot);end
        openOutputDirectory(recoveryRoot);
    end

    function discardRecovery(~,~)
        if state.processing,return;end
        runs=wv_recovery('list',recoveryRoot);
        runs(strcmp(runs,recoveryFolder))=[];
        if isempty(runs),updateStatus('No inactive recovery batches available.',false);return;end
        [pick,ok]=listdlg('PromptString','Select an inactive batch. Do not select a batch in another window.', ...
            'SelectionMode','single','ListString',runs,'ListSize',[650 190]);
        if ~ok,return;end
        if strcmp(questdlg(['Permanently discard these recovery checkpoints? ' ...
                'Original ND2 files, exported results and the log will be kept.'], ...
                'Discard saved progress','Discard','Cancel','Cancel'),'Discard')
            try
                wv_recovery('finish',runs{pick});
                updateStatus('Recovery checkpoints discarded.',false);
            catch problem
                errordlg(problem.message,'Recovery');
            end
        end
    end

    function recoverBatch(~,~)
        if state.processing,return;end
        runs=wv_recovery('list',recoveryRoot);
        if isempty(runs),updateStatus('No pending analyses for this mode.',false);return;end
        descriptions=cell(size(runs));
        for k=1:numel(runs)
            [~,id]=fileparts(runs{k});
            phase='Processing';
            if isfile(fullfile(runs{k},'screened.mat')),phase='Screening complete';end
            descriptions{k}=sprintf('%s  |  %s',id,phase);
        end
        pick=1;
        if numel(runs)>1
            [pick,ok]=listdlg('PromptString','Choose a local analysis to recover.', ...
                'SelectionMode','single','ListString',descriptions,'ListSize',[490 200]);
            if ~ok,return;end
        end
        if ~isempty(state.files) && ~strcmp(questdlg('Replace the current view with this analysis?', ...
                'Recovery','Recover','Cancel','Cancel'),'Recover'),return;end
        folder=runs{pick};
        try
            path=fullfile(folder,'screened.mat');
            if isfile(path)
                try
                    restoreSession(path);
                    recoveryFolder=folder;
                    updateStatus('Screening recovered. Choose Export results to continue.',false);
                    return
                catch problem
                    choice=questdlg(['Cannot restore screening. ' problem.message ...
                        ' Recover processing checkpoints instead?'],'Recovery','Recover','Cancel','Recover');
                    if ~strcmp(choice,'Recover'),return;end
                end
            end
            restored=wv_recovery('restore',folder);
            if ~strcmpi(restored.setup.extraction.AnalysisMode,analysisMode)
                error('WV:RecoveryMode','Open this batch in the matching analysis mode.');
            end
            runAnalysisWorkspace(true,restored);
        catch problem
            errordlg(problem.message,'Recovery failed');
        end
    end

    function layoutViewer(varargin)
        position = get(fig, 'Position');
        w = max(860,position(3)); h = max(570,position(4));
        sidebarWidth = min(340, max(300, 0.235*w));
        rightX = sidebarWidth + 36;
        rightWidth = max(480, w-rightX-18);
        panelHeight = max(390, h-180);
        set(brand, 'Position', [20 h-47 sidebarWidth 30]);
        set(brandDetail, 'Position', [21 h-70 sidebarWidth 19]);
        set(state.controls.header, 'Position', [rightX h-46 rightWidth 28]);
        set(state.controls.headerDetail, 'Position', [rightX h-70 rightWidth 21]);
        set(leftPanel, 'Position', [18 82 sidebarWidth panelHeight]);
        set(state.controls.oneClick, 'Position', [16 panelHeight-58 sidebarWidth-32 40]);
        set(state.controls.openSession,'Position',[16 panelHeight-100 sidebarWidth-32 30]);
        set(state.controls.reexport,'Position',[16 panelHeight-140 sidebarWidth-32 30]);
        browserHeight = max(210, panelHeight-180);
        set(recordBrowserPanel, 'Position', ...
            [16 22 sidebarWidth-32 browserHeight]);
        set(recordBrowserHeading, 'Position', ...
            [14 browserHeight-36 sidebarWidth-60 23]);
        set(recordBrowserHint, 'Position', ...
            [14 browserHeight-61 sidebarWidth-60 20]);
        set(state.controls.fileCount, 'Position', ...
            [14 browserHeight-88 sidebarWidth-60 20]);
        set(state.controls.fileList, 'Position', ...
            [12 12 sidebarWidth-56 max(90,browserHeight-108)]);
        topHeight = round(panelHeight*0.45);
        lowerHeight = panelHeight-topHeight-16;
        previewWidth = round(rightWidth*0.32);
        metricsWidth = min(340, max(290, rightWidth*0.30));
        set(imageCard, 'Position', [rightX 98+lowerHeight previewWidth topHeight]);
        set(traceCard, 'Position', [rightX+previewWidth+16 98+lowerHeight rightWidth-previewWidth-16 topHeight]);
        set(beatsCard, 'Position', [rightX 82 rightWidth-metricsWidth-16 lowerHeight]);
        set(metricsCard, 'Position', [rightX+rightWidth-metricsWidth 82 metricsWidth lowerHeight]);
        cards = [imageCard traceCard beatsCard metricsCard];
        headings = [imageHeading traceHeading beatsHeading metricsHeading];
        for cardIndex = 1:numel(cards)
            cardPosition = get(cards(cardIndex), 'Position');
            set(headings(cardIndex), 'Position', [16 cardPosition(4)-34 cardPosition(3)-32 22]);
        end
        traceBounds=get(traceCard,'Position');
        beatsBounds=get(beatsCard,'Position');
        set(state.controls.exportTrace,'Position',[traceBounds(3)-92 traceBounds(4)-37 76 26]);
        set(state.controls.exportCycles,'Position',[beatsBounds(3)-92 beatsBounds(4)-37 76 26]);
        set(state.controls.metrics, 'Position', [12 14 metricsWidth-26 lowerHeight-60], ...
            'ColumnWidth', {round(metricsWidth-136), 90});
        set(state.controls.hint, 'Position', [20 57 w-210 18]);
        set(state.controls.status, 'Position', [20 12 w-380 42]);
        set(state.controls.openResults, 'Position', [w-354 18 170 34]);
        set(state.controls.stop, 'Position', [w-169 18 149 34]);
        set(progressTrack, 'Position', [20 7 w-40 3]);
    end

    function onOneClickFolder(~, ~)
        if state.processing
            return
        end
        runAnalysisWorkspace(true);
    end

    function onReexport(~,~)
        if state.processing,return;end
        if state.needsScreening || isempty(retainedResultIndices())
            updateStatus('Open a completed analysis or finish cycle selection before exporting.',true);
            return
        end
        if ~isfolder(state.rootDirectory)
            state.rootDirectory=sessionDialogFolder();
        end
        if isCalcium
            exportCaSummary("Batch");
        else
            exportAPSummary("Batch");
        end
    end

    function updateReexportButton()
        enabled='off';
        if ~state.processing && ~state.needsScreening && ~isempty(retainedResultIndices())
            enabled='on';
        end
        set(state.controls.reexport,'Enable',enabled);
    end

    function snapshot = viewerSnapshot()
        fields = {'analysisMode','rootDirectory','files','results','errors', ...
            'analysisSetup','initialSnapshot','groupScreeningReport','currentIndex', ...
            'needsScreening','lastOutputDirectory','exportGrouping','exportOptions', ...
            'sourceArchives','sourceProjects'};
        snapshot = struct();
        for fieldIndex=1:numel(fields)
            snapshot.(fields{fieldIndex})=state.(fields{fieldIndex});
        end
    end

    function folder = sessionDialogFolder()
        folder=state.lastOutputDirectory;
        if isempty(folder) || ~isfolder(folder),folder=state.rootDirectory;end
        if ~isfolder(folder),folder=pwd;end
    end

    function saveCompleteProject(folder,options,grouping,imports,results,initial,finalIndices,report,groups,failures)
        filename='AP_complete_project_for_Open_session_and_Import_prior_project.mat';
        if isCalcium,filename='Ca_complete_project_for_Open_session_and_Import_prior_project.mat';end
        snapshot=viewerSnapshot();
        snapshot.lastOutputDirectory=char(folder);
        snapshot.files=[state.files imports.files];
        snapshot.errors=[state.errors imports.errors];
        snapshot.results=results;snapshot.initialSnapshot=initial;
        snapshot.groupScreeningReport=report;
        snapshot.analysisSetup.grouping=nd2_project_groups(snapshot.files,state.rootDirectory, ...
            state.analysisSetup.grouping,finalIndices,grouping.labels);
        snapshot.exportGrouping=grouping;snapshot.exportOptions=options;
        snapshot.sourceArchives=unique([state.sourceArchives(:);imports.archivePaths(:)],'stable');
        snapshot.sourceProjects=[state.sourceProjects imports.sourceProjects];
        if options.files.projectMat
            updateExportProgress(0.97,'Saving complete project for opening and importing...',false);
            nd2_save_analysis_project(string(fullfile(folder,filename)),results,finalIndices, ...
                grouping,snapshot.analysisSetup,report,snapshot.sourceArchives,snapshot);
        end
        updateExportProgress(0.98,'Writing the PDF and JSON analysis reports...',false);
        wv_analysis_report(folder,snapshot,finalIndices,groups.labels,failures);
        state.exportGrouping=grouping;state.exportOptions=options;
        if ~isempty(recoveryFolder)
            try
                wv_recovery('log',recoveryFolder,sprintf('Export to %s | %d individual export failures',folder,failures));
                copyfile(fullfile(recoveryFolder,'Processing_Log.txt'),fullfile(folder,'Processing_Log.txt'));
                if failures==0
                    wv_recovery('finish',recoveryFolder);
                    recoveryFolder='';
                end
            catch problem
                warndlg(['Export saved. Could not finalize recovery data. ' problem.message],'Recovery');
            end
        end
    end

    function onOpenSession(~, event)
        if state.processing,return;end
        if ischar(event) || isstring(event)
            path=string(event);
        else
            [name,folder]=uigetfile({'*.mat','Viewer session or analysis project (*.mat)'}, ...
                'Open saved analysis',sessionDialogFolder());
            if isequal(name,0),return;end
            path=string(fullfile(folder,name));
        end
        previous=state;
        set(fig,'Pointer','watch');drawnow nocallbacks;
        try
            restoreSession(path);
        catch exception
            state=previous;
            refreshRestoredView();
            updateStatus(['Could not open saved analysis: ' exception.message],true);
        end
        if isgraphics(fig),set(fig,'Pointer','arrow');end
    end

    function restoreSession(path)
        [snapshot,note]=nd2_load_viewer_session(path,analysisMode);
        applySession(snapshot,note);
    end

    function applySession(snapshot,note)
        recoveryFolder='';
        state.exportGrouping=struct();state.exportOptions=struct();
        state.sourceArchives=strings(0,1);state.sourceProjects={};
        fields=fieldnames(snapshot);
        for fieldIndex=1:numel(fields)
            state.(fields{fieldIndex})=snapshot.(fields{fieldIndex});
        end
        state.cycleRetention=state.analysisSetup.retention;
        state.relativeNames=cellfun(@(p)makeRelative(p,state.rootDirectory), ...
            state.files,'UniformOutput',false);
        refreshRestoredView();
        folderAvailable=~isempty(state.lastOutputDirectory) && isfolder(state.lastOutputDirectory);
        visible='off';if folderAvailable,visible='on';end
        set(state.controls.openResults,'Visible',visible,'Enable',visible, ...
            'TooltipString',state.lastOutputDirectory);
        updateStatus(sprintf('Saved analysis reopened. No ND2 files were read. %s',note),false);
    end

    function refreshRestoredView()
        updateReexportButton();
        if isempty(state.files)
            set(state.controls.fileList,'String',{'Open Analysis workspace to add ND2 recordings'},'Value',1);
            set(state.controls.fileCount,'String','No recordings loaded');
            set(state.controls.header,'String','No recording selected');
            set(state.controls.headerDetail,'String','Import ND2 files to start your analysis.');
            drawEmptyAxes();
        else
            refreshFileList();
            if isempty(state.results{state.currentIndex})
                drawEmptyAxes();
                set(state.controls.header,'String',state.relativeNames{state.currentIndex});
                set(state.controls.headerDetail,'String','No processed result is stored for this recording.');
            end
            onSelectFile([],[]);
        end
    end

    function loadPaths(paths, rootDirectory)
        state.rootDirectory = char(rootDirectory);
        state.files = paths(:)';
        state.relativeNames = cellfun(@(path) makeRelative(path, state.rootDirectory), ...
            state.files, 'UniformOutput', false);
        state.results = cell(size(state.files));
        state.errors = cell(size(state.files));
        state.groupScreeningReport = table();
        state.initialSnapshot = {};
        state.needsScreening = true;
        if isempty(state.files)
            state.currentIndex = 0;
            set(state.controls.fileList, 'String', {'No ND2 files found here'}, 'Value', 1);
            set(state.controls.fileCount, 'String', 'No recordings found');
            set(state.controls.header, 'String', 'No recording selected');
            set(state.controls.headerDetail, 'String', 'Choose another folder or add ND2 files.');
            updateStatus('No ND2 files were found.', true);
            drawEmptyAxes();
            return
        end
        state.currentIndex = 1;
        refreshFileList();
        updateStatus(sprintf('%d ND2 files loaded. Select a processing option.', ...
            numel(state.files)), false);
        if isCalcium
            headerLabel = 'Calcium transients';
        else
            headerLabel = 'Optical action potentials';
        end
        set(state.controls.header, 'String', ...
            sprintf('%s  |  %d files', headerLabel, numel(state.files)));
        set(state.controls.headerDetail, 'String', state.rootDirectory, ...
            'TooltipString', state.rootDirectory);
        drawEmptyAxes();
    end

    function onSelectFile(~, ~)
        if isempty(state.files)
            return
        end
        state.currentIndex = min(numel(state.files), max(1, get(state.controls.fileList, 'Value')));
        if isempty(state.results{state.currentIndex})
            drawEmptyAxes();
            set(state.controls.header,'String',state.relativeNames{state.currentIndex});
            set(state.controls.headerDetail,'String','No processed result is available.');
        end
        if ~isempty(state.results{state.currentIndex})
            displayResult(state.results{state.currentIndex});
            result = state.results{state.currentIndex};
            if isfield(result, 'groupScreened') && result.groupScreened && ...
                    ~result.groupIncluded
                updateStatus(sprintf('Viewing excluded recording: %s | %s', ...
                    state.relativeNames{state.currentIndex}, result.groupExclusionReason), true);
            else
                updateStatus(sprintf('Viewing: %s', state.relativeNames{state.currentIndex}), false);
            end
        elseif ~isempty(state.errors{state.currentIndex})
            updateStatus(sprintf('Previous processing failed: %s', ...
                state.errors{state.currentIndex}), true);
        else
            updateStatus(sprintf('Not processed: %s', state.relativeNames{state.currentIndex}), false);
        end
        updateRecordingPlotButtons();
    end

    function compareCompiled(~,~)
        if state.processing || ~any(~cellfun(@isempty,state.results))
            updateStatus('Open a processed session before comparing recordings.',true);
            return
        end
        [name,folder]=uigetfile({'*.xlsx','Compiled APD or CAL reference (*.xlsx)'}, ...
            'Select recording-level measurements',sessionDialogFolder());
        if isequal(name,0),return;end
        output=uigetdir(folder,'Save the private comparison in a new subfolder');
        if isequal(output,0),return;end
        try
            dest=fullfile(string(output),"Comparison_"+string(datetime('now','Format','yyyyMMdd_HHmmss_SSS')));
            [~,~,key]=wv_compare_compiled(viewerSnapshot(),fullfile(folder,name),dest);
            updateStatus(sprintf('%d of %d entries compared before screening. Results saved in %s', ...
                nnz(key.State=="Compared"),height(key),dest),false);
        catch ME
            updateStatus(ME.message,true);
            errordlg(ME.message,'Measurement comparison');
        end
    end

    function toggleThreshold(~,~)
        if strcmp(peakGuide.Checked,'on'),peakGuide.Checked='off';else,peakGuide.Checked='on';end
        if canExportRecordingPlot('trace'),displayResult(state.results{state.currentIndex});end
    end

    function inspectKinetics(~,~)
        if ~canExportRecordingPlot('trace')
            updateStatus('Select a processed calcium recording first.',true);
            return
        end
        wv_ca_inspect(state.results{state.currentIndex});
    end

    function reviewOnsets(~,~)
        if ~canExportRecordingPlot('trace')
            updateStatus('Select a processed calcium recording first.',true);
            return
        end
        index=state.currentIndex;
        [updated,saved]=wv_review_ca_onsets(state.results{index});
        if ~isgraphics(fig) || ~saved,return;end
        state.results{index}=updated;
        displayResult(updated);
        updateStatus('Ca review saved in memory. Export a complete project to retain these decisions.',false);
    end

    function available=canExportRecordingPlot(plotName)
        index=state.currentIndex;
        available=~state.processing && index>=1 && index<=numel(state.results) && ...
            ~isempty(state.results{index}) && ...
            ~isempty(findobj(state.axes.(plotName),'Type','line'));
    end

    function updateRecordingPlotButtons()
        values={'off','on'};
        set(state.controls.exportTrace,'Enable',values{1+canExportRecordingPlot('trace')});
        set(state.controls.exportCycles,'Enable',values{1+canExportRecordingPlot('beats')});
    end

    function exportRecordingPlot(plotName,suffix,event)
        if ~canExportRecordingPlot(plotName),return;end
        if ischar(event) || isstring(event)
            path=string(event);
        else
            result=state.results{state.currentIndex};
            stem=nd2_sanitize_image_name(string(result.baseName),"recording");
            suggested=fullfile(sessionDialogFolder(),stem+"_"+suffix+".png");
            [name,folder]=uiputfile({'*.png','PNG image (*.png)'}, ...
                'Save plot and time-series CSV',char(suggested));
            if isequal(name,0),return;end
            path=string(fullfile(folder,name));
        end
        [~,~,extension]=fileparts(path);
        if ~strcmpi(extension,'.png')
            updateStatus('Choose a .png file name to export this plot.',true);
            return
        end
        [folder,name]=fileparts(path);
        csv=fullfile(folder,name+".csv");
        if isfile(csv)
            if ischar(event) || isstring(event)
                updateStatus('A time-series CSV already exists. Choose a new file name.',true);
                return
            end
            answer=questdlg(sprintf('Replace the existing time-series CSV?\n%s',csv), ...
                'Confirm CSV replacement','Replace','Cancel','Cancel');
            if ~strcmp(answer,'Replace'),return;end
        end
        try
            ax=state.axes.(plotName);
            series=getappdata(ax,'wvTimeSeries');
            wv_save_plot_pair(ax,series,path,csv);
            updateStatus(sprintf('Saved PNG and time-series CSV: %s',path),false);
        catch exception
            updateStatus(['Plot export failed: ' exception.message],true);
        end
    end

    function ready = runAnalysisWorkspace(autoExport,recovered)
        ready = false;
        input = struct('files', {state.files}, 'results', {state.results}, ...
            'errors', {state.errors}, 'rootDirectory', state.rootDirectory, ...
            'setup', state.analysisSetup, 'processedDuringSession', false, ...
            'initialSnapshot',{state.initialSnapshot},'sourceProjects',{state.sourceProjects}, ...
            'sourceArchives',state.sourceArchives);
        input.recoveryFolder=recoveryFolder;
        if nargin>1,input=recovered;end
        [prepared, action] = nd2_analysis_workspace(input, ...
            parser.Results.Processor, @applyAnalysisWorkspace);
        if strcmp(action, 'cancel')
            updateStatus('Analysis workspace closed. Saved results and settings are retained.', false);
            return
        end
        if strcmp(action, 'save')
            updateStatus('Preparation saved. Open the Analysis workspace to continue your analysis.', false);
            return
        end
        applyAnalysisWorkspace(prepared);
        [state.results,state.initialSnapshot,state.groupScreeningReport]= ...
            nd2_workspace_screening(state.results,state.initialSnapshot,state.analysisSetup);
        state.needsScreening = true;
        refreshFileList();
        if ~screenLoadedCycles(true), return; end
        state.needsScreening = false;
        updateReexportButton();
        ready = true;
        try
            if isempty(recoveryFolder)
                prepared.setup=state.analysisSetup;
                recoveryFolder=wv_recovery('begin',recoveryRoot,prepared,[]);
            end
            nd2_save_viewer_session(fullfile(recoveryFolder,'screened.mat'),viewerSnapshot());
            wv_recovery('log',recoveryFolder,'Screening completed. Ready to export.');
        catch problem
            errordlg(['Screening is available in memory. Automatic save failed. ' problem.message], ...
                'Automatic recovery');
        end
        if autoExport
            if isCalcium
                exportCaSummary("Batch");
            else
                exportAPSummary("Batch");
            end
        end
    end

    function applyAnalysisWorkspace(prepared)
        recoveryFolder=prepared.recoveryFolder;
        previousSetup=rmfield(state.analysisSetup,'policy');
        nextSetup=rmfield(prepared.setup,'policy');
        outputScaleChanged=false;
        if isCalcium
            outputScaleChanged=cand2_output_info(previousSetup)~=cand2_output_info(nextSetup);
            if isfield(previousSetup,'calciumOutputScale')
                previousSetup=rmfield(previousSetup,'calciumOutputScale');
            end
            if isfield(nextSetup,'calciumOutputScale')
                nextSetup=rmfield(nextSetup,'calciumOutputScale');
            end
        end
        changed = ~isequaln(previousSetup,nextSetup) || ...
            ~isequal(state.files, prepared.files) || prepared.processedDuringSession;
        state.files = prepared.files;
        state.results = prepared.results;
        state.errors = prepared.errors;
        state.rootDirectory = prepared.rootDirectory;
        state.analysisSetup = prepared.setup;
        state.sourceArchives=prepared.sourceArchives;state.sourceProjects=prepared.sourceProjects;
        state.cycleRetention = prepared.setup.retention;
        state.relativeNames = cellfun(@(path) makeRelative(path, state.rootDirectory), ...
            state.files, 'UniformOutput', false);
        if changed
            state.needsScreening = true;
            state.initialSnapshot = prepared.initialSnapshot;
            state.groupScreeningReport = table();
        elseif outputScaleChanged
            for snapshotIndex=find(~cellfun(@isempty,state.initialSnapshot))
                state.initialSnapshot{snapshotIndex}=cand2_set_output_scale( ...
                    state.initialSnapshot{snapshotIndex},prepared.setup.calciumOutputScale);
            end
        end
        if isempty(state.files)
            state.currentIndex = 0;
            set(state.controls.fileList, 'String', ...
                {'Open Analysis workspace to add ND2 recordings'}, 'Value', 1);
            set(state.controls.fileCount, 'String', 'No recordings loaded');
            drawEmptyAxes();
        else
            state.currentIndex = min(max(1, state.currentIndex), numel(state.files));
            refreshFileList();
            if ~isempty(state.results{state.currentIndex})
                displayResult(state.results{state.currentIndex});
            else
                drawEmptyAxes();
            end
        end
    end

    function exportAPSummary(runLabel)
        hideOutputFolderLink();
        indices = retainedResultIndices();
        if isempty(indices)
            updateStatus('No recording has retained cycles. Review selection in the Analysis workspace.', true);
            return
        end
        policy = state.analysisSetup.policy;
        try
            [exportOptions, grouping, accepted, imports] = nd2_export_workspace( ...
            state.results(indices), string(state.rootDirectory), policy, ...
            state.analysisSetup.grouping,strings(0,1),state.exportGrouping);
        catch exception
            updateStatus(['Cannot prepare export. ' exception.message],true);
            return
        end
        if ~accepted
            updateStatus('Export canceled. The retained cycle selection is unchanged.', false);
            return
        end
        if isempty(state.initialSnapshot)
            state.initialSnapshot = apnd2_prepare_all_processed_results(state.results);
        end
        allProcessedSnapshot = state.initialSnapshot;
        combinedFinal = [state.results(indices) imports.finalResults];
        combinedScreened = [state.results imports.screenedResults];
        combinedInitial = [allProcessedSnapshot imports.initialResults];
        combinedFinalIndices = [indices numel(state.results)+imports.finalIndices];
        combinedPaths=string([state.files imports.files]);
        if numel(unique(lower(combinedPaths))) ~= numel(combinedPaths)
            updateStatus(['The combined projects contain a duplicate ND2 path. ' ...
                'Remove one copy before exporting.'],true);
            return
        end
        combinedScreeningReport = state.groupScreeningReport;
        if isempty(combinedScreeningReport)
            combinedScreeningReport = imports.groupScreeningReport;
        elseif ~isempty(imports.groupScreeningReport)
            combinedScreeningReport = [combinedScreeningReport; ...
                imports.groupScreeningReport];
        end
        setProcessing(true);
        set(state.controls.stop, 'Enable', 'off');
        beginExportProgress('Exporting AP results');
        cleanup = onCleanup(@finishExport);
        try
            outputDirectory = nd2_create_run_folder(string(state.rootDirectory), runLabel, resultsRootName);
            if policy.nd2ExportScope == "all_processed"
                nd2Results = combinedInitial;
            else
                nd2Results = cell(size(combinedScreened));
                nd2Results(combinedFinalIndices) = combinedFinal;
            end
            individualTraces = exportOptions.showCycleTraces || policy.nd2ExportScope == "all_processed";
            files = apnd2_export_batch(combinedFinal, string(outputDirectory), ...
                nd2Results, exportOptions.imageName, exportOptions.showCycleTraces, ...
                grouping, @individualExportProgress, exportOptions.exportIndividualResults, ...
                individualTraces, combinedScreened, combinedInitial, ...
                @batchExportProgress, policy.individualOutputs, exportOptions.files);
            reportGroups=recordingGroups(combinedPaths,imports,combinedFinalIndices,grouping.labels);
            writeGroupScreeningReport(outputDirectory,policy.nd2ExportScope, ...
                combinedInitial,combinedScreeningReport,exportOptions.files,reportGroups);
            if exportOptions.files.errorsCsv,writeErrorReport(outputDirectory,imports,reportGroups);end
            saveCompleteProject(outputDirectory,exportOptions,grouping,imports, ...
                combinedScreened,combinedInitial,combinedFinalIndices,combinedScreeningReport, ...
                reportGroups,files.individualExportFailureCount);
            showOutputFolderLink(outputDirectory);
            if files.individualExportFailureCount > 0
                updateStatus(sprintf('Summary exported; %d individual exports failed. See AP_individual_export_errors.csv in %s', ...
                    files.individualExportFailureCount, char(files.individualResultsDirectory)), true);
            else
                updateStatus(sprintf('Export complete: %s', char(outputDirectory)), false);
            end
        catch exception
            updateExportProgress(1, ['Export failed: ' exception.message], true);
            updateStatus(sprintf('Export failed: %s', exception.message), true);
        end
        clear cleanup;
    end

    function exportCaSummary(runLabel)
        hideOutputFolderLink();
        indices = retainedResultIndices();
        if isempty(indices)
            updateStatus('No Ca recording has retained cycles. Review selection in the Analysis workspace.',true);
            return
        end
        policy = state.analysisSetup.policy;
        try
            [exportOptions,grouping,accepted,imports] = nd2_export_workspace( ...
            state.results(indices),string(state.rootDirectory),policy, ...
            state.analysisSetup.grouping,strings(0,1),state.exportGrouping);
        catch exception
            updateStatus(['Cannot prepare export. ' exception.message],true);
            return
        end
        if ~accepted
            updateStatus('Ca export canceled; cycle selections were preserved.',false);
            return
        end
        if isempty(state.initialSnapshot)
            state.initialSnapshot = cand2_prepare_all_processed_results(state.results);
        end
        combinedFinal = [state.results(indices) imports.finalResults];
        combinedScreened = [state.results imports.screenedResults];
        combinedInitial = [state.initialSnapshot imports.initialResults];
        combinedFinalIndices = [indices numel(state.results)+imports.finalIndices];
        paths=string([state.files imports.files]);
        if numel(unique(lower(paths))) ~= numel(paths)
            updateStatus('The combined Ca projects contain a duplicate ND2 path.',true);
            return
        end
        combinedReport = state.groupScreeningReport;
        if isempty(combinedReport)
            combinedReport = imports.groupScreeningReport;
        elseif ~isempty(imports.groupScreeningReport)
            combinedReport = [combinedReport;imports.groupScreeningReport];
        end
        if policy.nd2ExportScope == "all_processed"
            individualResults = combinedInitial;
        else
            individualResults = cell(size(combinedScreened));
            individualResults(combinedFinalIndices) = combinedFinal;
        end
        setProcessing(true);
        set(state.controls.stop,'Enable','off');
        beginExportProgress('Exporting Ca-transient results');
        cleanup = onCleanup(@finishExport);
        try
            outputDirectory = nd2_create_run_folder( ...
                string(state.rootDirectory),runLabel,resultsRootName);
            individualTraces = exportOptions.showCycleTraces || ...
                policy.nd2ExportScope == "all_processed";
            files = cand2_export_batch(combinedFinal, ...
                string(outputDirectory),individualResults, ...
                exportOptions.imageName,exportOptions.showCycleTraces, ...
                grouping,@individualExportProgress,@batchExportProgress, ...
                exportOptions.exportIndividualResults,individualTraces, ...
                combinedScreened,combinedInitial,policy.individualOutputs,exportOptions.files);
            reportGroups=recordingGroups(paths,imports,combinedFinalIndices,grouping.labels);
            writeGroupScreeningReport(outputDirectory,policy.nd2ExportScope, ...
                combinedInitial,combinedReport,exportOptions.files,reportGroups);
            if exportOptions.files.errorsCsv,writeErrorReport(outputDirectory,imports,reportGroups);end
            saveCompleteProject(outputDirectory,exportOptions,grouping,imports, ...
                combinedScreened,combinedInitial,combinedFinalIndices,combinedReport, ...
                reportGroups,files.individualExportFailureCount);
            showOutputFolderLink(outputDirectory);
            if files.individualExportFailureCount > 0
                updateStatus(sprintf(['Ca summary exported; %d individual ' ...
                    'exports failed. See Ca_individual_export_errors.csv in %s'], ...
                    files.individualExportFailureCount,char(files.individualResultsDirectory)),true);
            else
                updateStatus(sprintf('Ca export complete: %s',char(outputDirectory)),false);
            end
        catch exception
            updateExportProgress(1,['Ca export failed: ' exception.message],true);
            updateStatus(sprintf('Ca export failed: %s',exception.message),true);
        end
        clear cleanup
    end

    function finishExport()
        closeExportProgress();
        setProcessing(false);
        if state.closeAfterStop && isgraphics(fig), delete(fig); end %#ok<MOCUP> Cleanup is explicitly cleared by both export paths.
    end

    function didScreen = screenLoadedCycles(showFinalStatus)
        didScreen = false;
        processedIndices = includedResultIndices();
        if isempty(processedIndices)
            updateStatus('No recording passed whole-recording screening.', true);
            return
        end
        archived=cellfun(@(r)isfield(r,'importedSelectionLocked') && r.importedSelectionLocked, ...
            state.results(processedIndices));
        processedIndices=processedIndices(~archived);
        if isempty(processedIndices)
            didScreen=true;
            updateStatus('Imported cycle selections retained. Ready to export the updated groups.',false);
            return
        end
        if isCalcium
            selector = @(cycles,timeMs,groupName)cand2_select_cycles( ...
                cycles,timeMs,groupName,struct('EnabledMethods', ...
                state.analysisSetup.cycleSelectionMethods));
        else
            selector = @(cycles,timeMs,groupName,data)nd2_select_cycles( ...
                cycles,timeMs,groupName,struct('EnabledMethods', ...
                state.analysisSetup.cycleSelectionMethods,'MeasuredAPD',data));
        end
        [screenedResults,groupSummary,didScreen] = ...
            nd2_screen_grouped_cycles(state.results,processedIndices, ...
            state.analysisSetup.grouping,state.cycleRetention,selector);
        if ~didScreen
            updateStatus(groupSummary.message,true);
            return
        end
        state.results = screenedResults;
        refreshFileList();
        if state.currentIndex >= 1 && ~isempty(state.results{state.currentIndex})
            displayResult(state.results{state.currentIndex});
        end
        if showFinalStatus
            updateStatus(groupSummary.message,false);
        end
    end
    function displayResult(result)
        set(state.controls.header, 'String', result.baseName, ...
            'TooltipString', result.filePath);
        set(state.controls.headerDetail, 'String', sprintf('%d frames  |  %.3f ms/frame  |  %s', ...
            result.info.frames, 1000 * result.frameIntervalSeconds, modeLabel), ...
            'TooltipString', result.filePath);

        cla(state.axes.image, 'reset');
        imagesc(state.axes.image, result.preview);
        axis(state.axes.image, 'image', 'off');
        colormap(state.axes.image, gray(256));
        hold(state.axes.image, 'on');
        nd2_draw_roi_outline(state.axes.image, result.roiMask, 1.6);
        if strcmpi(result.info.roiMode, 'full')
            roiTitle = sprintf('Entire field | %.1f%% of pixels', ...
                result.info.roiPercent);
        else
            roiTitle = sprintf('Automatic ROI | %.1f%% of pixels', ...
                result.info.roiPercent);
        end
        title(state.axes.image, {roiTitle; 'Filtered time-average preview'}, ...
            'FontWeight', 'normal', 'FontSize', 9);

        cla(state.axes.trace, 'reset');
        yyaxis(state.axes.trace, 'left');
        rfuOutput=isCalcium && cand2_output_info(result)=="rfu";
        displayScale=1;
        if rfuOutput && isfield(result,'traceNormalizationEnabled') && ...
                result.traceNormalizationEnabled
            displayScale=result.traceNormalizationScaleRFU;
        end
        if isCalcium
            traceForDisplay = result.smoothed*displayScale;
            if isfield(result,'traceNormalizationEnabled') && ...
                    result.traceNormalizationEnabled && ~rfuOutput
                traceLabel = 'Filtered normalized GCaMP fluorescence';
            else
                traceLabel = 'Filtered GCaMP RFU';
            end
        else
            traceForDisplay = result.raw;
            if isfield(result,'traceNormalizationEnabled') && ...
                    result.traceNormalizationEnabled
                traceLabel = 'Normalized raw fluorescence';
            else
                traceLabel = 'Raw RFU';
            end
        end
        rawLine = plot(state.axes.trace, result.time, traceForDisplay, ...
            'Color', [0.42 0.47 0.55], 'LineWidth', 0.8, ...
            'DisplayName', traceLabel);
        hold(state.axes.trace, 'on');
        baselineLine = plot(state.axes.trace, result.time, result.baseline*displayScale, ...
            'Color', [0.90 0.28 0.18], 'LineWidth', 1.2, 'DisplayName', 'Bleach baseline');
        if isfield(result,'traceNormalizationEnabled') && ...
                result.traceNormalizationEnabled && ~rfuOutput
            ylabel(state.axes.trace, 'Normalized fluorescence');
        else
            ylabel(state.axes.trace, 'RFU');
        end
        yyaxis(state.axes.trace, 'right');
        if isCalcium
            correctedColor = [0.08 0.58 0.24];
        else
            correctedColor = [0.04 0.40 0.88];
        end
        correctedValues=100*result.dff;correctedLabel='\DeltaF/F_0';
        rightAxisLabel='\DeltaF/F_0 (%)';
        if rfuOutput
            correctedValues=result.corrected*displayScale;
            correctedLabel='Filtered, baseline-corrected Ca';
            rightAxisLabel='Baseline-corrected RFU';
        end
        correctedLine = plot(state.axes.trace, result.time, correctedValues, ...
            'Color', correctedColor, 'LineWidth', 1.25, ...
            'DisplayName', correctedLabel);
        hold(state.axes.trace, 'on');
        if ~isempty(result.peakIndices)
            if isCalcium
                peakLabel = 'Ca peaks';
            else
                peakLabel = 'AP peaks';
            end
            peakLine = plot(state.axes.trace, result.peakTimes, ...
                correctedValues(result.peakIndices), 'o', ...
                'Color', [0.90 0.12 0.12], 'MarkerFaceColor', [0.90 0.12 0.12], ...
                'MarkerSize', 4.5, 'DisplayName', peakLabel);
            legendHandles = [rawLine baselineLine correctedLine peakLine];
        else
            legendHandles = [rawLine baselineLine correctedLine];
        end
        onset=[];
        if isCalcium && ismember('OnsetIndex',result.perBeat.Properties.VariableNames)
            onset=result.perBeat.OnsetIndex;
            onset=onset(isfinite(onset) & onset>=1 & onset<=numel(result.time));
            if ~isempty(onset)
                legendHandles(end+1)=plot(state.axes.trace,result.time(onset),correctedValues(onset), ...
                    'd','MarkerSize',5,'Color',theme.primary,'MarkerFaceColor','w', ...
                    'Tag','wvCaOnset','DisplayName','Ca onset (UPD)');
            end
        end
        threshold=[];
        if isCalcium && strcmp(peakGuide.Checked,'on') && max(result.corrected)>0
            [~,top]=max(result.corrected);
            threshold=.6*correctedValues(top);
            if isfinite(threshold)
                legendHandles(end+1)=plot(state.axes.trace,result.time([1 end]),[threshold threshold], ...
                    '--','Color',[.72 .37 .06],'Tag','wvPeakGuide','DisplayName','Ca peak threshold (60%)');
            else
                threshold=[];
            end
        end
        % Reuse the actual plotted values, including scale and marker locations.
        units="RFU";
        if isfield(result,'traceNormalizationEnabled') && result.traceNormalizationEnabled && ~rfuOutput
            units="Normalized";
        end
        rawHeader="Raw_"+units;
        if isCalcium,rawHeader="Filtered_"+units;end
        correctedHeader="DeltaF_F0_percent";
        if rfuOutput,correctedHeader="BaselineCorrected_RFU";end
        headers=["Time_s",rawHeader,"BleachBaseline_"+units,correctedHeader,"IsPeak"];
        peaks=zeros(numel(result.time),1);
        peaks(result.peakIndices)=1;
        values=[result.time(:),traceForDisplay(:),baselineLine.YData(:),correctedValues(:),peaks];
        if isCalcium
            headers(end+1)="IsCaOnset";
            values(:,end+1)=0;
            values(onset,end)=1;
            if ~isempty(threshold)
                headers(end+1)="PeakThreshold_"+correctedHeader;
                values(:,end+1)=threshold;
            end
        end
        setappdata(state.axes.trace,'wvTimeSeries',struct('headers',headers,'values',values));
        ylabel(state.axes.trace, rightAxisLabel);
        xlabel(state.axes.trace, 'Time (s)');
        grid(state.axes.trace, 'on');
        if isCalcium
            traceTitle = 'Complete Ca-transient trace';
        else
            traceTitle = 'Complete AP trace';
        end
        title(state.axes.trace, sprintf('%d beats  |  %s BPM', ...
            result.summary.beatsDetected, ...
            formatNumber(result.summary.beatRate_bpm, 1)));
        set(traceHeading, 'TooltipString', traceTitle);
        legend(state.axes.trace, legendHandles, 'Location', 'best', 'FontSize', 8);

        cla(state.axes.beats, 'reset');
        hold(state.axes.beats, 'on');
        if ~isempty(result.beatMatrix)
            displayMatrix = result.beatMatrix;
            if isCalcium
                displayMatrix = cand2_cycle_output_matrix(result);
            end
            retained = all(isfinite(displayMatrix),1);
            if isfield(result,'selectedBeatMask') && numel(result.selectedBeatMask)==numel(retained)
                retained = retained & logical(result.selectedBeatMask(:)');
            end
            displayCycles = displayMatrix(:,retained);
            retainedCount = size(displayCycles,2);
            if isempty(displayCycles)
                text(state.axes.beats, 0.5, 0.5, ...
                    'No cycles from this recording survived screening.', ...
                    'Units', 'normalized', 'HorizontalAlignment', 'center');
            else
                representative = nd2_closest_to_median(displayCycles');
                units="NormalizedAP";
                if isCalcium,[~,~,units]=cand2_output_info(result);end
                indices=find(retained);
                if isfield(result,'alignmentBeatIndices') && numel(result.alignmentBeatIndices)==numel(retained)
                    indices=reshape(result.alignmentBeatIndices(retained),1,[]);
                end
                headers="Beat_"+string(indices)+"_"+units;
                headers(representative)=headers(representative)+"_ClosestToMedian";
                setappdata(state.axes.beats,'wvTimeSeries',struct('headers',["Time_ms",headers], ...
                    'values',[1000*result.beatTime(:),displayCycles]));
                otherCycles = true(1,retainedCount);
                otherCycles(representative) = false;
                cycleColor = [0.122 0.467 0.706];
                if any(otherCycles)
                    plot(state.axes.beats,1000*result.beatTime,displayCycles(:,otherCycles), ...
                        'Color',[cycleColor 0.13],'LineWidth',0.7);
                end
                plot(state.axes.beats,1000*result.beatTime,displayCycles(:,representative), ...
                    'Color',cycleColor,'LineWidth',2.5,'Tag','viewerRepresentativeCycle');
            end
        else
            emptyCycleMessage='No complete legacy cycle detected. Check polarity and signal quality.';
            if ~isCalcium
                emptyCycleMessage='No eligible v1 AP window detected. Check polarity, signal and recording duration.';
            end
            text(state.axes.beats, 0.5, 0.5, ...
                    emptyCycleMessage, ...
                'Units', 'normalized', 'HorizontalAlignment', 'center');
        end
        grid(state.axes.beats, 'on');
        xlabel(state.axes.beats, 'Time (ms)');
        if isCalcium
            [~,axisLabel]=cand2_output_info(result);
            ylabel(state.axes.beats, axisLabel);
        else
            ylabel(state.axes.beats, 'Normalized AP');
        end
        if ~isempty(result.beatMatrix)
            if isCalcium
                [~, alignmentLabel] = cand2_alignment_info(result);
                cycleHeading = [alignmentLabel '-aligned Ca-transient cycles'];
            else
                cycleHeading = [apnd2_alignment_label(result) '-aligned AP cycles'];
            end
            subtitle = sprintf('%d/%d retained',retainedCount,size(result.beatMatrix,2));
            if retainedCount>0
                subtitle = [subtitle ' | Bold: closest to median'];
            end
            title(state.axes.beats,{cycleHeading; subtitle});
        else
            if isCalcium
                [~, alignmentLabel] = cand2_alignment_info(result);
                title(state.axes.beats, [alignmentLabel '-aligned Ca-transient cycles']);
            else
                title(state.axes.beats, [apnd2_alignment_label(result) '-aligned AP cycles']);
            end
        end
        set(state.controls.metrics, 'Data', metricsData(result, isCalcium));
        styleAxes();
        updateRecordingPlotButtons();
        drawnow;
    end

    function individualExportProgress(currentIndex, totalCount, recording, status)
        if status == "STARTING"
            message = sprintf('Exporting individual ND2 %d/%d: %s ...', ...
                currentIndex, totalCount, char(recording));
            isError = false;
        elseif status == "SKIPPED"
            message = sprintf('Skipped empty input %d/%d for this export scope.',currentIndex,totalCount);
            isError = false;
        elseif status == "EXPORTED"
            message = sprintf('Exported individual ND2 %d/%d: %s', ...
                currentIndex, totalCount, char(recording));
            isError = false;
        else
            message = sprintf(['Individual ND2 %d/%d failed: %s. ' ...
                'Continuing with the remaining files...'], ...
                currentIndex, totalCount, char(recording));
            isError = true;
        end
        updateStatus(message, isError);
        drawnow limitrate;
    end

    function batchExportProgress(fraction, message)
        updateExportProgress(fraction, message, false);
        updateStatus(message, false);
    end

    function mapping=recordingGroups(paths,imports,finalIndices,finalLabels)
        % Excluded recordings are absent from the list of final curves.
        % Recover their prepared leaf paths, never guessing from file stems.
        paths=string(paths(:));
        labels=repmat("Unassigned",numel(paths),1);
        setups=[{state.analysisSetup},imports.sourceProjects];
        for j=1:numel(setups)
            setup=setups{j};
            if j>1
                if ~isfield(setup,'setup'),continue;end
                setup=setup.setup;
            end
            if ~isfield(setup,'grouping'),continue;end
            groups=setup.grouping;
            if ~all(isfield(groups,{'filePaths','groupNumbers','groupNames'})),continue;end
            if isempty(groups.groupNames) || numel(groups.filePaths)~=numel(groups.groupNumbers),continue;end
            tree=nd2_group_hierarchy(groups);
            [found,index]=ismember(paths,string(groups.filePaths(:)));
            pick=find(found & labels=="Unassigned");
            ids=groups.groupNumbers(index(pick));
            valid=ids>=1 & ids<=numel(tree.paths) & ids==fix(ids);
            labels(pick(valid))=tree.paths(ids(valid));
        end
        labels(finalIndices)=string(finalLabels(:));
        mapping=table(paths,labels);
    end

    function writeReport(data,csv,paths,mapping)
        writetable(data,csv);
        if numel(unique(mapping.labels))<2,return;end
        [found,idx]=ismember(string(paths(:)),mapping.paths);
        labels=repmat("Unassigned",height(data),1);
        labels(found)=mapping.labels(idx(found));
        wv_group_sheets(csv,data,labels,"rows",true);
    end

    function writeErrorReport(outputDirectory,imports,reportGroups)
        errors=[state.errors imports.errors];
        paths=[state.files imports.files];
        failed = find(~cellfun(@isempty, errors));
        if isempty(failed)
            return
        end
        file = string(paths(failed))';
        errorMessage = string(errors(failed))';
        if isCalcium
            failureFile = 'Ca_failed_files.csv';
        else
            failureFile = 'AP_failed_files.csv';
        end
        writeReport(table(file,errorMessage),fullfile(outputDirectory,failureFile),file,reportGroups);
    end

    function writeGroupScreeningReport(outputDirectory, nd2ExportScope, ...
            allProcessedSnapshot, screeningReport, outputSelection,reportGroups)
        if outputSelection.screeningCsv && ~isempty(screeningReport)
            if isCalcium
                screeningFile = 'Ca_group_screening.csv';
                auditFile = 'Ca_all_processed_results.mat';
            else
                screeningFile = 'AP_group_screening.csv';
                auditFile = 'AP_all_processed_results.mat';
            end
            csv=fullfile(outputDirectory,screeningFile);
            if ismember('File',screeningReport.Properties.VariableNames)
                writeReport(screeningReport,csv,screeningReport.File,reportGroups);
            else
                writetable(screeningReport,csv);
            end
        elseif isCalcium
            auditFile = 'Ca_all_processed_results.mat';
        else
            auditFile = 'AP_all_processed_results.mat';
        end
        if nd2ExportScope == "all_processed" && outputSelection.allProcessedMat
            if isempty(allProcessedSnapshot)
                allProcessedResults = state.results;
            else
                allProcessedResults = allProcessedSnapshot;
            end
            software=wv_environment();
            save(fullfile(outputDirectory, auditFile), ...
                'allProcessedResults','software', '-v7.3');
        end
    end

    function onStop(~, ~)
        state.stopRequested = true;
        updateStatus('Stopping safely after the current ND2 frame is read...', true);
    end

    function onClose(~, ~)
        if state.processing
            state.stopRequested = true;
            state.closeAfterStop = true;
            updateStatus('Stopping the reader, then closing the window...', true);
        else
            delete(fig);
        end
    end

    function setProcessing(isProcessing)
        state.processing = isProcessing;
        controlsToToggle = [state.controls.oneClick state.controls.openSession state.controls.reexport];
        if isProcessing
            hideOutputFolderLink();
            state.stopRequested = false;
            set(controlsToToggle, 'Enable', 'off');
            set(state.controls.stop, 'Enable', 'on');
            set(state.controls.progressFill, 'Position', [0 0 0.001 1]);
            set(fig, 'Pointer', 'watch');
        else
            set(controlsToToggle, 'Enable', 'on');
            set(state.controls.stop, 'Enable', 'off');
            if isgraphics(fig)
                set(fig, 'Pointer', 'arrow');
            end
        end
        updateReexportButton();
        updateRecordingPlotButtons();
        drawnow;
    end

    function refreshFileList()
        updateReexportButton();
        labels = state.relativeNames;
        emptyCount = 0;
        for k = 1:numel(labels)
            if ~isempty(state.results{k})
                result = state.results{k};
                if isfield(result, 'groupScreened') && result.groupScreened && ...
                        ~result.groupIncluded
                    prefix = '[OUT] ';
                elseif isempty(result.beatMatrix) || ...
                        (isfield(result, 'cycleScreened') && result.cycleScreened && ...
                        retainedCycleCount(result) == 0)
                    prefix = '[EMPTY] ';
                    emptyCount = emptyCount + 1;
                else
                    prefix = '[OK]  ';
                end
            elseif ~isempty(state.errors{k})
                prefix = '[ERR] ';
            else
                prefix = '[--]  ';
            end
            labels{k} = [prefix labels{k}];
        end
        value = min(max(1, state.currentIndex), max(1, numel(labels)));
        set(state.controls.fileList, 'String', labels, 'Value', value);
        set(state.controls.fileCount, 'String', sprintf( ...
            '%d recordings  |  %d processed  |  %d empty', ...
            numel(state.files), sum(~cellfun(@isempty, state.results)), emptyCount));
    end

    function indices = includedResultIndices()
        processedIndices = find(~cellfun(@isempty, state.results));
        include = false(size(processedIndices));
        for row = 1:numel(processedIndices)
            result = state.results{processedIndices(row)};
            include(row) = ~isfield(result, 'groupScreened') || ...
                ~result.groupScreened || result.groupIncluded;
        end
        indices = processedIndices(include);
    end

    function indices = retainedResultIndices()
        indices = includedResultIndices();
        keep = false(size(indices));
        for row = 1:numel(indices)
            keep(row) = retainedCycleCount(state.results{indices(row)}) > 0;
        end
        indices = indices(keep);
    end

    function updateStatus(message, isError)
        if ~isgraphics(state.controls.status)
            return
        end
        set(state.controls.status, 'String', message, 'TooltipString', message);
        if isError
            set(state.controls.status, 'ForegroundColor', theme.danger);
        else
            set(state.controls.status, 'ForegroundColor', theme.muted);
        end
    end

    function beginExportProgress(titleText)
        closeExportProgress();
        dialogWidth=680;
        dialogHeight=340;
        screenSize=get(groot,'ScreenSize');
        visible=get(fig,'Visible');
        if strcmpi(visible,'on')
            windowStyle='modal';
        else
            windowStyle='normal';
        end
        progressWindow=figure('Name','Export progress', ...
            'Tag','apnd2ExportProgress','NumberTitle','off', ...
            'MenuBar','none','ToolBar','none','Resize','off', ...
            'Visible',visible,'WindowStyle',windowStyle, ...
            'Color',theme.background,'CloseRequestFcn',@ignoreExportClose, ...
            'Position',[(screenSize(3)-dialogWidth)/2 ...
            (screenSize(4)-dialogHeight)/2 dialogWidth dialogHeight]);
        set(progressWindow,'DefaultUicontrolFontName',theme.font, ...
            'DefaultUicontrolFontSize',10);
        titleHandle=uicontrol(progressWindow,'Style','text','Units','pixels', ...
            'Position',[30 278 620 34],'String',titleText, ...
            'FontSize',17,'FontWeight','bold','HorizontalAlignment','left', ...
            'BackgroundColor',theme.background,'ForegroundColor',theme.text);
        headline=uicontrol(progressWindow,'Style','text','Units','pixels', ...
            'Position',[30 235 620 30],'String','Preparing export | 0%', ...
            'FontSize',11,'FontWeight','bold','HorizontalAlignment','left', ...
            'BackgroundColor',theme.background,'ForegroundColor',theme.text);
        step=uicontrol(progressWindow,'Style','text','Units','pixels', ...
            'Position',[30 202 620 27],'String','Initializing export...', ...
            'HorizontalAlignment','left','BackgroundColor',theme.background, ...
            'ForegroundColor',theme.muted);
        track=uipanel(progressWindow,'Units','pixels','Position',[30 180 620 12], ...
            'BorderType','none','BackgroundColor',theme.border);
        fill=uipanel(track,'Units','normalized','Position',[0 0 0.001 1], ...
            'BorderType','none','BackgroundColor',theme.primary);
        logHandle=uicontrol(progressWindow,'Style','listbox','Units','pixels', ...
            'Position',[30 30 620 135],'String',{'Export initialized.'}, ...
            'Value',1,'BackgroundColor','w','ForegroundColor',theme.muted, ...
            'HorizontalAlignment','left');
        state.exportProgress=struct('figure',progressWindow, ...
            'title',titleHandle,'headline',headline,'step',step, ...
            'fill',fill,'log',logHandle,'lastMessage',"Export initialized.");
        drawnow;
    end

    function updateExportProgress(fraction,message,isError)
        if nargin<3,isError=false;end
        if ~isfield(state.exportProgress,'figure') || ...
                ~isgraphics(state.exportProgress.figure)
            return
        end
        fraction=max(0,min(1,double(fraction)));
        headline=sprintf('Exporting results  |  %3.0f%%',100*fraction);
        set(state.exportProgress.headline,'String',headline);
        set(state.exportProgress.step,'String',message,'TooltipString',message);
        set(state.exportProgress.fill,'Position',[0 0 max(0.001,fraction) 1]);
        if isgraphics(state.controls.progressFill)
            set(state.controls.progressFill,'Position', ...
                [0 0 max(0.001,fraction) 1]);
        end
        if isError
            set(state.exportProgress.step,'ForegroundColor',theme.danger);
        else
            set(state.exportProgress.step,'ForegroundColor',theme.muted);
        end
        if string(message)~=state.exportProgress.lastMessage
            entries=get(state.exportProgress.log,'String');
            if ischar(entries),entries={entries};end
            timestamp=char(datetime('now','Format','HH:mm:ss'));
            entries=[entries(:); {sprintf('%s  %s',timestamp,message)}];
            if numel(entries)>100,entries=entries(end-99:end);end
            set(state.exportProgress.log,'String',entries,'Value',numel(entries));
            state.exportProgress.lastMessage=string(message);
        end
        drawnow limitrate;
    end

    function closeExportProgress()
        if isfield(state.exportProgress,'figure') && ...
                isgraphics(state.exportProgress.figure)
            delete(state.exportProgress.figure);
        end
        state.exportProgress=struct();
    end

    function ignoreExportClose(~,~)
        % Export remains modal until the current file operation is complete.
    end

    function showOutputFolderLink(outputDirectory)
        closeExportProgress();
        state.lastOutputDirectory=char(outputDirectory);
        if isgraphics(state.controls.openResults)
            set(state.controls.openResults,'Visible','on','Enable','on', ...
                'TooltipString',state.lastOutputDirectory);
        end
        showExportCompleteNotice(state.lastOutputDirectory);
    end

    function hideOutputFolderLink()
        state.lastOutputDirectory='';
        if isgraphics(state.controls.openResults)
            set(state.controls.openResults,'Visible','off','Enable','off', ...
                'TooltipString','');
        end
    end

    function onOpenResults(~,~)
        folder=state.lastOutputDirectory;
        if isempty(folder)||~isfolder(folder)
            updateStatus('The exported result folder is no longer available.',true);
            hideOutputFolderLink();
            return
        end
        try
            parser.Results.OpenFolderFcn(folder);
            updateStatus(sprintf('Opened result folder: %s',folder),false);
        catch exception
            updateStatus(sprintf('Could not open result folder: %s',exception.message),true);
        end
    end

    function showExportCompleteNotice(folder)
        if ~isgraphics(fig)||strcmpi(get(fig,'Visible'),'off')
            return
        end
        previous=findall(groot,'Tag','apnd2ExportComplete');
        if ~isempty(previous),delete(previous);end
        dialogWidth=660;dialogHeight=230;
        screenSize=get(groot,'ScreenSize');
        notice=figure('Name','Export complete','Tag','apnd2ExportComplete', ...
            'NumberTitle','off','MenuBar','none','ToolBar','none','Resize','off', ...
            'WindowStyle','modal','Color',theme.background, ...
            'Position',[(screenSize(3)-dialogWidth)/2 (screenSize(4)-dialogHeight)/2 ...
            dialogWidth dialogHeight]);
        set(notice,'DefaultUicontrolFontName',theme.font,'DefaultUicontrolFontSize',10);
        uicontrol(notice,'Style','text','Units','pixels','Position',[28 168 604 34], ...
            'String','Your results have been exported.', ...
            'HorizontalAlignment','left','FontSize',16,'FontWeight','bold', ...
            'BackgroundColor',theme.background,'ForegroundColor',theme.text);
        if isCalcium
            projectName='Ca_complete_project_for_Open_session_and_Import_prior_project.mat';
        else
            projectName='AP_complete_project_for_Open_session_and_Import_prior_project.mat';
        end
        if isfile(fullfile(folder,projectName))
            noticeText='Complete project saved. Use it with Open session or Import prior project.';
        else
            noticeText='Selected files saved. A reusable analysis project MAT was not exported.';
        end
        uicontrol(notice,'Style','text','Units','pixels','Position',[28 136 604 24], ...
            'String',noticeText, ...
            'HorizontalAlignment','left','BackgroundColor',theme.background, ...
            'ForegroundColor',theme.muted);
        uicontrol(notice,'Style','edit','Units','pixels','Position',[28 92 604 34], ...
            'String',folder,'HorizontalAlignment','left','Enable','inactive', ...
            'BackgroundColor','w','TooltipString',folder);
        uicontrol(notice,'Style','pushbutton','Units','pixels','Position',[331 28 145 42], ...
            'String','Close','Callback',@(~,~)delete(notice), ...
            'BackgroundColor',theme.surface,'ForegroundColor',theme.text);
        uicontrol(notice,'Style','pushbutton','Units','pixels','Position',[487 28 145 42], ...
            'String','Open results folder','Callback',@openFromNotice, ...
            'BackgroundColor',theme.primary,'ForegroundColor','w','FontWeight','bold');
        movegui(notice,'center');

        function openFromNotice(~,~)
            onOpenResults([],[]);
            if isgraphics(notice),delete(notice);end
        end
    end

    function drawEmptyAxes()
        set([state.controls.exportTrace state.controls.exportCycles],'Enable','off');
        axesList = [state.axes.image state.axes.trace state.axes.beats];
        for axisHandle = axesList
            cla(axisHandle, 'reset');
            axis(axisHandle, 'off');
            set(axisHandle, 'Color', theme.surface);
        end
        text(state.axes.image, 0.5, 0.5, {'Field preview'; 'Process a recording to view its ROI'}, 'Units', 'normalized', ...
            'HorizontalAlignment', 'center', 'Color', theme.muted, 'FontSize', 9);
        if isCalcium
            emptyTraceLabel = 'Filtered and corrected Ca signal';
            emptyCycleLabel = 'Aligned Ca-transient cycles';
        else
            emptyTraceLabel = 'Raw and corrected AP signal';
            emptyCycleLabel = 'Aligned AP beats';
        end
        text(state.axes.trace, 0.5, 0.5, emptyTraceLabel, 'Units', 'normalized', ...
            'HorizontalAlignment', 'center', 'Color', [0.45 0.50 0.58]);
        text(state.axes.beats, 0.5, 0.5, emptyCycleLabel, 'Units', 'normalized', ...
            'HorizontalAlignment', 'center', 'Color', [0.45 0.50 0.58]);
        set(state.controls.metrics, 'Data', emptyMetrics(isCalcium));
        styleAxes();
    end

    function styleAxes()
        for axisHandle = [state.axes.image state.axes.trace state.axes.beats]
            set(axisHandle, 'FontName', theme.font, 'FontSize', 9, ...
                'Color', theme.surface, 'Box', 'off', 'TickDir', 'out', ...
                'GridAlpha', 0.10, 'LineWidth', 0.75);
            set(axisHandle.Title, 'FontWeight', 'normal', 'FontSize', 9, ...
                'Color', theme.muted, 'Interpreter', 'none');
        end
    end
end

function openOutputDirectory(folder)
if ispc
    winopen(folder);
else
    java.awt.Desktop.getDesktop().open(java.io.File(char(folder)));
end
end

function handle = uiText(parent, value, fontSize, bold)
theme = nd2_ui_theme();
if isprop(parent, 'BackgroundColor'), background = get(parent, 'BackgroundColor');
else, background = get(parent, 'Color'); end
handle = uicontrol(parent, 'Style', 'text', 'Units', 'pixels', 'String', value, ...
    'HorizontalAlignment', 'left', 'FontSize', fontSize, ...
    'BackgroundColor', background, 'ForegroundColor', theme.muted);
if bold, set(handle, 'FontWeight', 'bold', 'ForegroundColor', theme.text); end
end

function handle = uiButton(parent, value, callback, primary)
theme = nd2_ui_theme();
handle = uicontrol(parent, 'Style', 'pushbutton', 'Units', 'pixels', ...
    'String', value, 'Callback', callback, 'FontSize', 10, ...
    'BackgroundColor', theme.surface, 'ForegroundColor', theme.text);
if primary
    set(handle, 'BackgroundColor', theme.primary, 'ForegroundColor', 'w', 'FontWeight', 'bold');
end
end

function [panel, heading] = uiCard(parent, label)
theme = nd2_ui_theme();
panel = uipanel(parent, 'Units', 'pixels', 'BackgroundColor', theme.surface, ...
    'BorderType', 'line', 'HighlightColor', theme.border);
heading = uiText(panel, label, 10, true);
end

function relative = makeRelative(path, rootDirectory)
rootWithSeparator = [char(rootDirectory) filesep];
if startsWith(path, rootWithSeparator, 'IgnoreCase', ispc)
    relative = path(numel(rootWithSeparator)+1:end);
else
    relative = path;
end
end

function count = retainedCycleCount(result)
count = size(result.beatMatrix, 2);
if isfield(result, 'selectedBeatMask') && ...
        numel(result.selectedBeatMask) == size(result.beatMatrix, 2)
    valid = all(isfinite(result.beatMatrix), 1);
    count = sum(valid & logical(result.selectedBeatMask(:)'));
end
end

function count = cycleOutputCurveCount(result)
count = size(result.beatMatrix, 2);
if isfield(result, 'selectedBeatMatrix')
    count = size(result.selectedBeatMatrix, 2);
end
end

function mode = cycleOutputMode(result)
mode = 'individual';
if isfield(result, 'cycleOutputMode') && ~isempty(result.cycleOutputMode)
    mode = char(string(result.cycleOutputMode));
end
end

function data = metricsData(result, isCalcium)
s = result.summary;
selectedCount = retainedCycleCount(result);
outputCurveCount = cycleOutputCurveCount(result);
if strcmp(cycleOutputMode(result), 'per_file_mean')
    outputModeLabel = 'Per-file arithmetic mean';
else
    outputModeLabel = 'Individual retained cycles';
end
if isCalcium
    countLabel = 'Ca transient count';
else
    countLabel = 'AP count';
end
groupStatus = 'Not screened';
if isfield(result, 'groupScreened') && result.groupScreened
    if result.groupIncluded
        groupStatus = 'Included';
    else
        groupStatus = ['Excluded: ' result.groupExclusionReason];
    end
end
signalUnit='RFU';
normalizationStatus='Off';
if isfield(result,'traceNormalizationEnabled') && result.traceNormalizationEnabled
    signalUnit='normalized units';
    normalizationStatus=sprintf('On (scale %.6g RFU)',result.traceNormalizationScaleRFU);
end
commonData = {
    'Frames / interval', sprintf('%d / %.3f ms', result.info.frames, 1000 * result.frameIntervalSeconds)
    'Recording duration', sprintf('%.3f s', result.time(end) - result.time(1))
    'ROI pixels', sprintf('%d (%.1f%%)', result.info.roiPixels, result.info.roiPercent)
    'Analysis method', result.analysisMethod
    'Quality review', char(wv_qc(result))
    'Full-trace normalization', normalizationStatus
    'Signal polarity', result.polarityLabel
    countLabel, sprintf('%d', s.beatsDetected)
    'Retained cycles', sprintf('%d / %d', selectedCount, size(result.beatMatrix, 2))
    'Cycle output', outputModeLabel
    'Final curves', sprintf('%d', outputCurveCount)
    'Beat rate', [formatNumber(s.beatRate_bpm, 1) ' bpm']
    };
if isCalcium
    checks=wv_ca_onset_status(result);
    commonData(end+1,:)={'Ca onset review',sprintf('%d/%d confirmed',nnz(checks=="Confirmed"),numel(checks))};
    groupCycleSD = preNormalizationCycleSD(result);
    data = [commonData; {
    'Pre-normalization group SD', [formatNumber(groupCycleSD, 3) ' %']
    'Group screening', groupStatus
    'Ca amplitude', [formatNumber(s.caAmplitude_RFU, 3) ' ' signalUnit]
    'F0', [formatNumber(s.f0_RFU, 3) ' ' signalUnit]
    '\DeltaF/F0', formatNumber(s.deltaF_F0, 6)
    'Decay30', [formatNumber(s.decay30_ms, 1) ' ms']
    'Decay50', [formatNumber(s.decay50_ms, 1) ' ms']
    'Decay75', [formatNumber(s.decay75_ms, 1) ' ms']
    'UPD (automatic)', [formatNumber(s.upstroke_ms, 1) ' ms']
    'AUC (onset to Decay75)', [formatNumber(s.auc_RFU_s, 3) ' ' signalUnit '*s']
    'Width (inclusive frames)', [formatNumber(s.totalWidth_frames, 1) ' frames (' ...
        formatNumber(s.totalWidth_ms, 1) ' ms)']
    'Duration above 80%', [formatNumber(s.peakTime_ms, 1) ' ms above 80%']
    'Max dCa/dt', [formatNumber(s.max_dCadt_RFU_per_s, 3) ' ' signalUnit '/s']
    }];
    if isfield(s,'Tau_ms')
        keys=wv_ca_metrics();
        labels={'CaTD30','CaTD50','CaTD75','Rise time (10-90%)','Decay tau'};
        data(end+1,:)={'Experimental Ca kinetics',sprintf('%d selected beats to review',s.KineticsReview_N)};
        extra=cell(numel(keys),2);
        for j=1:numel(keys)
            key=keys{j};
            extra(j,:)={labels{j},sprintf('%s ms  (n=%d)',formatNumber(s.(key),2),s.([key '_N']))};
        end
        data=[data;extra];
    end
else
    [~,~,apdRelativeStdValues] = apnd2_apd_std_metrics(result, false);
    data = [commonData; {
    'APD30 STD/APD30 for file screen', formatNumber(apdRelativeStdValues(1), 4)
    'APD50 STD/APD50 for file screen', formatNumber(apdRelativeStdValues(2), 4)
    'APD80 STD/APD80 for file screen', formatNumber(apdRelativeStdValues(3), 4)
    'APD90 STD/APD90 for file screen', formatNumber(apdRelativeStdValues(4), 4)
    'Group screening', groupStatus
    'Amplitude', [formatNumber(s.amplitude_RFU, 3) ' ' signalUnit]
    'F0', [formatNumber(s.f0_RFU, 3) ' ' signalUnit]
    '\DeltaF/F0', formatNumber(s.deltaF_F0, 6)
    'APD30', [formatNumber(s.APD30_ms, 1) ' ms']
    'APD50', [formatNumber(s.APD50_ms, 1) ' ms']
    'APD80', [formatNumber(s.APD80_ms, 1) ' ms']
    'APD90', [formatNumber(s.APD90_ms, 1) ' ms']
    ['UPD (' apnd2_alignment_label(result) ' to peak)'], [formatNumber(s.upstroke10_90_ms, 1) ' ms']
    'Total width', [formatNumber(s.totalWidth_ms, 3) ' ms']
    'Duration above 80%', [formatNumber(s.peakTime_ms, 1) ' ms above 80%']
    'Max dF/dt', [formatNumber(s.max_dFdt_RFU_per_s, 3) ' ' signalUnit '/s']
    }];
end
end

function value = preNormalizationCycleSD(result)
if isfield(result, 'beatMatrixUnnormalized')
    value = nd2_group_cycle_sd(result.beatMatrixUnnormalized);
else
    value = NaN;
end
end

function data = emptyMetrics(isCalcium)
if isCalcium
    data = {
    'File', 'Not loaded'
    'Ca transient count', '--'
    'Beat rate', '--'
    'Ca amplitude', '--'
    'Decay30', '--'
    'Decay50', '--'
    'Decay75', '--'
    'AUC', '--'
    'Duration above 80%', '--'
    };
else
    data = {
    'File', 'Not loaded'
    'AP count', '--'
    'Beat rate', '--'
    'Amplitude', '--'
    'APD30', '--'
    'APD30 STD/APD30 for file screen', '--'
    'APD50', '--'
    'APD50 STD/APD50 for file screen', '--'
    'APD80', '--'
    'APD80 STD/APD80 for file screen', '--'
    'APD90', '--'
    'APD90 STD/APD90 for file screen', '--'
    'Total width', '--'
    'Duration above 80%', '--'
    };
end
end

function textValue = formatNumber(value, decimals)
if isfinite(value)
    textValue = sprintf(['%.' num2str(decimals) 'f'], value);
else
    textValue = 'N/A';
end
end

function setFigureToolbarEnglish(fig)
% MATLAB localizes the standard Figure toolbar from the desktop language.
% Set every toolbar tooltip explicitly so the AP Viewer remains English-only.
tooltips = {
    'Standard.OpenInspector', 'Open Property Inspector'
    'Standard.EditPlot', 'Edit Plot'
    'Annotation.InsertLegend', 'Insert Legend'
    'Annotation.InsertColorbar', 'Insert Colorbar'
    'DataManager.Linking', 'Link or Unlink Plots'
    'Standard.PrintFigure', 'Print Figure'
    'Standard.SaveFigure', 'Save Figure'
    'Standard.FileOpen', 'Open File'
    'Standard.NewFigure', 'New Figure'
    };
for index = 1:size(tooltips, 1)
    tools = findall(fig, 'Tag', tooltips{index, 1});
    if ~isempty(tools)
        set(tools, 'TooltipString', tooltips{index, 2});
    end
end
end
