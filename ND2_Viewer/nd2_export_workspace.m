function [options, grouping, accepted, imports] = nd2_export_workspace( ...
        results, rootDirectory, policy, preparedGroups, preloadedProjectPaths, savedGrouping)
%ND2_EXPORT_WORKSPACE Select image/data outputs and colors for prepared groups.
results=results(~cellfun(@isempty,results));
if isempty(results),error('APND2:NoResults','No retained results are available to export.');end
isCalcium=isfield(results{1},'analysisType') && ...
    strcmpi(string(results{1}.analysisType),'calcium');
if isCalcium,analysisLabel='Ca-transient';else,analysisLabel='AP';end
[~,folderName]=fileparts(regexprep(char(rootDirectory),'[\\/]+$',''));
defaultName=nd2_sanitize_image_name(string(folderName),string(analysisLabel)+"_output");
[medianModes,meanModes]=nd2_export_figure_modes();
options=struct('imageName',defaultName,'showCycleTraces',true, ...
    'figureMode',medianModes(1),'figureModes',medianModes);
[defaultFiles,batchCatalog]=nd2_batch_export_options();
options.files=defaultFiles;
options.exportIndividualResults=logical(policy.exportIndividualResults);
grouping=struct();accepted=false;
imports=struct('finalResults',{{}},'screenedResults',{{}}, ...
    'initialResults',{{}},'finalIndices',[], ...
    'archivePaths',strings(0,1),'groupScreeningReport',table(),'files',{{}},'errors',{{}},'sourceProjects',{{}});
n=numel(results);paths=strings(n,1);recordings=strings(n,1);
currentOutputMode=string(results{1}.cycleOutputMode);
if any(cellfun(@(r)string(r.cycleOutputMode)~=currentOutputMode,results))
    error('APND2:IncompatibleAveraging','Choose the same cycle weighting for all projects before combining them.');
end
currentNormalized=cellfun(@(r)isfield(r,'traceNormalizationEnabled') && ...
    logical(r.traceNormalizationEnabled),results);
if any(currentNormalized~=currentNormalized(1))
    error('APND2:IncompatibleNormalization', ...
        'Current results mix normalized and unnormalized full traces. Reprocess them with the same setting.');
end
if isCalcium
    currentScales=string(cellfun(@cand2_output_info,results,'UniformOutput',false));
    if numel(unique(currentScales))>1
        error('CAND2:IncompatibleOutputScale', ...
            'Current Ca results mix RFU and normalized curves. Choose the same representative curve units first.');
    end
    currentAlignments=string(cellfun(@cand2_alignment_info,results,'UniformOutput',false));
    if numel(unique(currentAlignments))>1
        error('CAND2:IncompatibleAlignment', ...
            'Current Ca results mix alignment methods. Reprocess them with the same cycle alignment.');
    end
end
if ~isCalcium
    recipes=string(cellfun(@apnd2_measurement_recipe,results,'UniformOutput',false));
    if numel(unique(recipes))>1
        error('APND2:IncompatibleMeasurementRecipe','Do not combine old amp20 and lab v1 AP measurements.');
    end
end
for k=1:n
    recordings(k)=string(results{k}.baseName);
    paths(k)=string(results{k}.filePath);
end
if nargin < 4,preparedGroups=struct();end
if nargin < 5,preloadedProjectPaths=strings(0,1);end
if isfield(preparedGroups,'filePaths') && ~isempty(preparedGroups.filePaths)
    assignedPaths=string(preparedGroups.filePaths(:));
    for fileIndex=1:n
        if ~any(strcmpi(paths(fileIndex),assignedPaths))
            error('APND2:MissingExportGroup', ...
                'Group assignment is missing for %s. Return to the analysis workspace.', ...
                recordings(fileIndex));
        end
    end
end
preparedGroups=nd2_reconcile_workspace_groups( ...
    cellstr(paths),rootDirectory,preparedGroups);
[activeNumbers,~,assigned]=unique(preparedGroups.groupNumbers,'sorted');
groupTree=nd2_group_hierarchy(preparedGroups);
if any(~groupTree.isLeaf(activeNumbers))
    error('ND2:IncompleteSubgroups','Assign recordings to final subgroups in the analysis workspace before exporting.');
end
groupNames=groupTree.paths(activeNumbers);
groupCount=numel(groupNames);
groupSizes=accumarray(assigned,1,[groupCount 1]);
colors=exportColorPalette(max(7,groupCount));selectedGroup=1;
if nargin<6,savedGrouping=struct();end
if all(isfield(savedGrouping,{'groupNames','groupColors'}))
    for colorIndex=1:groupCount
        previous=find(strcmpi(groupNames(colorIndex),string(savedGrouping.groupNames)),1);
        if ~isempty(previous),colors(colorIndex,:)=savedGrouping.groupColors(previous,:);end
    end
end
allGroupLabels=groupNames(assigned);
theme=nd2_ui_theme();screen=get(groot,'ScreenSize');
window=figure('Name',['Waveform Viewer | ' analysisLabel ' export workspace'],'Tag','apnd2ExportWorkspace', ...
    'NumberTitle','off','MenuBar','none','ToolBar','none','Color',theme.background, ...
    'WindowStyle','modal','Resize','on', ...
    'Position',[50 60 min(1380,screen(3)-100) min(850,screen(4)-110)], ...
    'CloseRequestFcn',@cancel);
set(window,'DefaultUicontrolFontName',theme.font,'DefaultUicontrolFontSize',10);
movegui(window,'center');
label(window,[0.025 0.925 0.95 0.050],['Build your ' analysisLabel ' export'],20,true);
label(window,[0.025 0.882 0.95 0.032], ...
    ['Group assignments were set before cycle selection. ' ...
    'Select images and data independently, then choose group colors.'],10,false);
label(window,[0.025 0.835 0.17 0.032],'Export title / file name',10,true);
nameEdit=uicontrol(window,'Style','edit','Units','normalized','Position',[0.20 0.825 0.37 0.045], ...
    'String',char(defaultName),'HorizontalAlignment','left','BackgroundColor','w','Tag','exportName');
label(window,[0.59 0.830 0.385 0.035], ...
    'Used for summary images and mean-trajectory CSV.',9,false);
settings=uipanel(window,'Units','normalized','Position',[0.025 0.17 0.30 0.63], ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border);
label(settings,[0.05 0.93 0.90 0.045],'01  IMAGES',11,true);
label(settings,[0.05 0.87 0.90 0.045],'Choose figure sets and styles',10,true);
medianCheck=outputCheck(settings,[0.05 0.80 0.65 0.055], ...
    'Bold closest to median','exportSetMedian',true);
meanCheck=outputCheck(settings,[0.73 0.80 0.22 0.055], ...
    'Mean','exportSetMean',false);
set(medianCheck,'TooltipString','Use the retained trace closest to the pointwise median.');
set(meanCheck,'TooltipString','Use the arithmetic mean of the retained traces.');
styleLabels={'With traces','Summary curve only','Population envelope', ...
    'Population envelope (simple)','STD (upper bound)'};
styleChecks=gobjects(numel(styleLabels),1);
for styleIndex=1:numel(styleLabels)
    styleChecks(styleIndex)=outputCheck(settings, ...
        [0.075 0.747-0.046*(styleIndex-1) 0.875 0.043],styleLabels{styleIndex}, ...
        char("exportStyle_"+meanModes(styleIndex)),true);
    set(styleChecks(styleIndex),'TooltipString','Applies to each selected figure set.');
end
label(settings,[0.05 0.505 0.90 0.045],'File formats',10,true);
pngCheck=outputCheck(settings,[0.05 0.45 0.24 0.055],'PNG','exportFormat_png',true);
figCheck=outputCheck(settings,[0.33 0.45 0.35 0.055],'Editable FIG','exportFormat_fig',true);
pdfCheck=outputCheck(settings,[0.72 0.45 0.25 0.055],'PDF','exportFormat_pdf',false);
set(pdfCheck,'TooltipString','Export summary figures as vector PDF files.');
label(settings,[0.05 0.375 0.90 0.045],'Figure versions',10,true);
subtitleCheck=outputCheck(settings,[0.05 0.31 0.90 0.055], ...
    'With analysis subtitle','exportVersion_withSubtitle',true);
cleanCheck=outputCheck(settings,[0.05 0.245 0.90 0.055], ...
    'Without analysis subtitle','exportVersion_noSubtitle',true);
button(settings,[0.05 0.155 0.43 0.06],'Select all images',@allImages,false,'exportImagesAll');
button(settings,[0.52 0.155 0.43 0.06],'Clear images',@clearImages,false,'exportImagesNone');
contentHelp=label(settings,[0.05 0.025 0.90 0.105],'',9,false);
dataCard=uipanel(window,'Units','normalized','Position',[0.34 0.17 0.30 0.63], ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border);
label(dataCard,[0.05 0.93 0.90 0.045],'02  DATA FILES',11,true);
dataChecks=gobjects(1,numel(batchCatalog));
for dataIndex=1:numel(batchCatalog)
    item=batchCatalog(dataIndex);
    dataChecks(dataIndex)=outputCheck(dataCard, ...
        [0.05 0.872-0.056*(dataIndex-1) 0.93 0.047], ...
        item.label,['exportData_' item.key],defaultFiles.(item.key));
    set(dataChecks(dataIndex),'TooltipString',item.description);
    if strcmp(item.key,'allProcessedMat') && policy.nd2ExportScope~="all_processed"
        set(dataChecks(dataIndex),'Value',0,'Enable','off');
    end
end
button(dataCard,[0.05 0.173 0.43 0.06],'Select all data',@allData,false,'exportDataAll');
button(dataCard,[0.52 0.173 0.43 0.06],'Clear data',@clearData,false,'exportDataNone');
dataHelp=label(dataCard,[0.05 0.025 0.90 0.125],'',9,false);
set(dataHelp,'Tag','exportDataHelp');
selectedOutputs=struct();
if isfield(policy,'individualOutputs'),selectedOutputs=policy.individualOutputs;end
[selectedOutputs,outputCatalog]=nd2_individual_export_options(selectedOutputs);
if policy.nd2ExportScope=="all_processed"
    scopeText='all successfully processed ND2 files';
else
    scopeText='only retained ND2 files / cycles';
end
selection=arrayfun(@(item)selectedOutputs.(item.key),outputCatalog);
policyText=sprintf('%d file types per ND2 | %s. Configure types in the analysis workspace.', ...
    sum(selection),scopeText);
individualCheck=outputCheck(window,[0.025 0.075 0.30 0.028], ...
    'Export individual ND2 folders','exportIndividualFolders',policy.exportIndividualResults);
set(individualCheck,'BackgroundColor',theme.background);
label(window,[0.34 0.075 0.635 0.027],policyText,9,false);
groupCard=uipanel(window,'Units','normalized','Position',[0.655 0.17 0.32 0.63], ...
    'BackgroundColor',theme.surface,'HighlightColor',theme.border);
label(groupCard,[0.05 0.93 0.90 0.045],'03  GROUPS & COLORS',11,true);
label(groupCard,[0.05 0.84 0.90 0.075], ...
    {'Prepared groups are retained.', 'Same-named groups merge when importing projects.'},9,false);
definition=uitable(groupCard,'Units','normalized','Position',[0.05 0.405 0.90 0.42], ...
    'Data',groupData(),'ColumnName',{'#','Group name','Files','Color (hex)'}, ...
    'ColumnEditable',[false false false true], ...
    'ColumnFormat',{'char','char','numeric','char'},'RowName',[], ...
    'CellSelectionCallback',@selectGroup,'Tag','exportDefinitions');
[palette,paletteNames]=exportColorPalette();
colorMenu=uicontrol(groupCard,'Style','popupmenu','Units','normalized','Position',[0.05 0.325 0.40 0.06], ...
    'String',paletteNames,'BackgroundColor','w','Callback',@chooseColor,'Tag','exportColor', ...
    'TooltipString','Choose a preset for the selected group, or enter any #RRGGBB color in the table.');
button(groupCard,[0.48 0.325 0.47 0.06],'Automatic colors',@autoColors,false,'exportAutoColors');
colorPreview=uipanel(groupCard,'Units','normalized','Position',[0.80 0.265 0.15 0.032], ...
    'BackgroundColor',colors(1,:),'BorderType','none');
button(groupCard,[0.05 0.17 0.90 0.065], ...
    ['Import prior ' analysisLabel ' project...'], ...
    @importProject,false,'exportImportProject');
importHelp=label(groupCard,[0.05 0.105 0.90 0.045], ...
    'Previously selected cycles are reused.',9,false);
if isCalcium
    set(importHelp,'String','Previously selected Ca cycles are reused.');
end
summaryMode=uicontrol(groupCard,'Style','popupmenu','Units','normalized','Position',[0.05 0.025 0.90 0.065], ...
    'String',{'One summary curve per group','One pooled summary curve'}, ...
    'BackgroundColor','w','Tag','exportSummaryMode', ...
    'TooltipString','Choose the population used for the bold trace or the mean.');
legendCount=uicontrol(groupCard,'Style','checkbox','Units','normalized','Position',[0.05 0.25 0.72 0.055], ...
    'String','Legend trace count: (n=...)','Value',1,'BackgroundColor',theme.surface,'Tag','exportLegendCount');
if isfield(savedGrouping,'meanMode'),set(summaryMode,'Value',1+strcmp(savedGrouping.meanMode,'pooled'));end
if isfield(savedGrouping,'showTraceCountInLegend'),set(legendCount,'Value',savedGrouping.showTraceCountInLegend);end
statusText=sprintf('%d screened group(s) included. Import old projects or choose colors.',groupCount);
status=label(window,[0.025 0.112 0.95 0.04],statusText,10,false);
set(status,'Tag','exportWorkspaceStatus');
button(window,[0.66 0.027 0.14 0.051],'Cancel',@cancel,false,'exportWorkspaceCancel');
button(window,[0.815 0.027 0.16 0.051],'Export results',@accept,true,'exportWorkspaceAccept');
nd2_style_window(window);set(window,'SizeChangedFcn',@resize);resize();
updateContentHelp();
if ~isempty(preloadedProjectPaths)
    loadProjectPaths(string(preloadedProjectPaths),true);
end
uiwait(window);if isgraphics(window),delete(window);end

    function data=groupData()
        data=cell(groupCount,4);
        for j=1:groupCount
            data(j,:)={num2str(activeNumbers(j)),char(groupNames(j)),groupSizes(j), ...
                sprintf('#%02X%02X%02X',round(colors(j,:)*255))};
        end
    end

    function valid=readDefinitions()
        data=get(definition,'Data');valid=false;
        for j=1:size(data,1)
            hex=char(string(data{j,4})); tokens=regexp(hex,'^#?([0-9A-Fa-f]{6})$','tokens','once');
            if isempty(tokens),fail(sprintf('Group %d: enter a color as #RRGGBB.',j));return;end
            colors(j,:)=[hex2dec(tokens{1}(1:2)),hex2dec(tokens{1}(3:4)),hex2dec(tokens{1}(5:6))]/255;
        end
        valid=true;
    end

    function selectGroup(~,event)
        if isempty(event.Indices),return;end
        selectedGroup=event.Indices(1,1);
        if readDefinitions(),set(colorPreview,'BackgroundColor',colors(selectedGroup,:));end
    end

    function chooseColor(~,~)
        if ~readDefinitions(),return;end
        colors(selectedGroup,:)=palette(get(colorMenu,'Value'),:);
        set(definition,'Data',groupData());set(colorPreview,'BackgroundColor',colors(selectedGroup,:));
    end

    function autoColors(~,~)
        if ~readDefinitions(),return;end
        colors=exportColorPalette(max(7,groupCount));set(definition,'Data',groupData());
        set(colorPreview,'BackgroundColor',colors(selectedGroup,:));
    end

    function importProject(~,~)
        if ~readDefinitions(),return;end
        [names,folder]=uigetfile({'*.mat',[analysisLabel ' complete project or older analysis project (*.mat)']}, ...
            ['Import completed ' analysisLabel ' project'], ...
            char(rootDirectory),'MultiSelect','on');
        if isequal(names,0),return;end
        if ischar(names),names={names};end
        archivePaths=strings(numel(names),1);
        for archiveIndex=1:numel(names)
            archivePaths(archiveIndex)=string(fullfile(folder,names{archiveIndex}));
        end
        loadProjectPaths(archivePaths,false);
    end

    function loadProjectPaths(archivePaths,throwOnError)
        set(window,'Pointer','watch');
        set(status,'String',sprintf('Loading %d prior %s project(s)...', ...
            numel(archivePaths),analysisLabel),'ForegroundColor',theme.muted);
        drawnow;
        staged=imports;
        stagedPaths=paths;
        stagedLabels=allGroupLabels;
        stagedNames=groupNames;
        try
            for archiveIndex=1:numel(archivePaths)
                archivePath=archivePaths(archiveIndex);
                if any(strcmpi(archivePath,staged.archivePaths))
                    error('APND2:DuplicateProject', ...
                        'This project has already been imported: %s',archivePath);
                end
                if isCalcium
                    bundle=nd2_load_analysis_project(archivePath,"calcium");
                else
                    bundle=nd2_load_analysis_project(archivePath,"ap");
                end
                if ~isfield(bundle,'files')
                    % Older archives omitted paths for failed/unprocessed rows.
                    present=find(~cellfun(@isempty,bundle.results));
                    [~,bundle.finalIndices]=ismember(bundle.finalIndices,present);
                    bundle.results=bundle.results(present);
                    bundle.initialResults=bundle.initialResults(present);
                    bundle.files=cellfun(@(r)char(r.filePath),bundle.results,'UniformOutput',false);
                    bundle.errors=cell(size(bundle.files));
                end
                incomingNormalized=cellfun(@(r)isfield(r,'traceNormalizationEnabled') && ...
                    logical(r.traceNormalizationEnabled),bundle.finalResults);
                if ~isCalcium
                    incomingRecipes=string(cellfun(@apnd2_measurement_recipe, ...
                        bundle.finalResults,'UniformOutput',false));
                    if any(incomingRecipes~=apnd2_measurement_recipe(results{1}))
                        error('APND2:IncompatibleMeasurementRecipe', ...
                            'This project uses a different AP measurement recipe. Reprocess old AP data before combining.');
                    end
                end
                if isCalcium
                    incomingScales=string(cellfun(@cand2_output_info, ...
                        bundle.finalResults,'UniformOutput',false));
                    if any(incomingScales~=cand2_output_info(results{1}))
                        error('CAND2:IncompatibleOutputScale', ...
                            ['The prior project uses different representative curve units (RFU vs normalized). ' ...
                            'Choose matching units before combining projects.']);
                    end
                    currentAlignment=cand2_alignment_info(results{1});
                    incomingAlignments=string(cellfun(@cand2_alignment_info, ...
                        bundle.finalResults,'UniformOutput',false));
                    if any(incomingAlignments~=string(currentAlignment))
                        error('CAND2:IncompatibleAlignment', ...
                            ['The prior project uses a different Ca cycle alignment. ' ...
                            'Use the same amp5 or pre-peak trough alignment before combining projects.']);
                    end
                end
                if any(incomingNormalized~=currentNormalized(1))
                    error('APND2:IncompatibleNormalization', ...
                        ['The prior project uses a different full-trace normalization setting. ' ...
                        'Use matching settings before combining projects.']);
                end
                incomingModes=string(cellfun(@(r)r.cycleOutputMode, ...
                    bundle.finalResults,'UniformOutput',false));
                if any(incomingModes~=currentOutputMode)
                    error('APND2:IncompatibleAveraging', ...
                        ['The prior project uses a different cycle-weighting mode. ' ...
                        'Choose the same Individual cycles or Per-file mean mode ' ...
                        'for the new batch before combining them.']);
                end
                incomingPaths=string(cellfun(@(r)r.filePath, ...
                    bundle.finalResults,'UniformOutput',false));
                for resultIndex=1:numel(incomingPaths)
                    if any(strcmpi(incomingPaths(resultIndex),stagedPaths))
                        error('APND2:DuplicateRecording', ...
                            'ND2 recording is already present: %s',incomingPaths(resultIndex));
                    end
                end
                offset=numel(staged.screenedResults);
                staged.finalResults=[staged.finalResults bundle.finalResults];
                staged.screenedResults=[staged.screenedResults bundle.results];
                staged.files=[staged.files bundle.files];
                staged.errors=[staged.errors bundle.errors];
                staged.sourceProjects{end+1}=struct('path',archivePath, ...
                    'software',bundle.software,'setup',bundle.setup,'grouping',bundle.exportGrouping, ...
                    'sourceArchives',bundle.sourceArchives);
                if isfield(bundle,'viewerSnapshot') && isfield(bundle.viewerSnapshot,'sourceProjects')
                    staged.sourceProjects=[staged.sourceProjects bundle.viewerSnapshot.sourceProjects];
                end
                staged.initialResults=[staged.initialResults bundle.initialResults];
                staged.finalIndices=[staged.finalIndices offset+bundle.finalIndices];
                staged.archivePaths(end+1,1)=archivePath;
                if ~isempty(bundle.groupScreeningReport)
                    if isempty(staged.groupScreeningReport)
                        staged.groupScreeningReport=bundle.groupScreeningReport;
                    else
                        staged.groupScreeningReport=[staged.groupScreeningReport; ...
                            bundle.groupScreeningReport];
                    end
                end
                stagedPaths=[stagedPaths;incomingPaths(:)]; %#ok<AGROW>
                for resultIndex=1:numel(bundle.groupLabels)
                    nextLabel=strip(bundle.groupLabels(resultIndex));
                    if strlength(nextLabel)==0
                        error('APND2:MissingGroup','Imported group name is empty.');
                    end
                    match=find(strcmpi(stagedNames,nextLabel),1,'first');
                    if isempty(match)
                        stagedNames(end+1,1)=nextLabel; %#ok<AGROW>
                        match=numel(stagedNames);
                    end
                    stagedLabels(end+1,1)=stagedNames(match); %#ok<AGROW>
                end
            end
        catch exception
            if isgraphics(window),set(window,'Pointer','arrow');end
            if throwOnError
                if isgraphics(window),delete(window);end
                rethrow(exception);
            end
            fail(sprintf('Import failed: %s',exception.message));
            return
        end
        imports=staged;
        set(window,'Pointer','arrow');
        paths=stagedPaths;
        allGroupLabels=stagedLabels;
        groupNames=stagedNames;
        n=numel(paths);
        groupCount=numel(groupNames);
        [~,assigned]=ismember(allGroupLabels,groupNames);
        groupSizes=accumarray(assigned,1,[groupCount 1]);
        automaticPalette=exportColorPalette(max(7,groupCount));
        if size(colors,1)<groupCount
            colors=[colors;automaticPalette(size(colors,1)+1:groupCount,:)];
        end
        activeNumbers=(1:groupCount)';
        set(definition,'Data',groupData());
        set(status,'String',sprintf(['%d current + %d imported ND2 results from %d ' ...
            'project(s). Same-named groups are combined.'], ...
            n-numel(imports.finalResults),numel(imports.finalResults), ...
            numel(imports.archivePaths)),'ForegroundColor',theme.muted);
    end

    function accept(~,~)
        if ~readDefinitions(),return;end
        rawName=string(strtrim(get(nameEdit,'String')));
        options.imageName=nd2_sanitize_image_name(rawName,defaultName);
        [options.files,options.figureModes]=readExportChoices();
        options.exportIndividualResults=logical(get(individualCheck,'Value'));
        chosenData=arrayfun(@(entry)options.files.(entry.key),batchCatalog);
        if options.exportIndividualResults && ~any(selection)
            fail('Choose per-ND2 file types in the analysis workspace, or disable individual folders.');return
        end
        if options.files.calibration && ~isCalcium && any(recipes~="lab_v1_1_0")
            fail('Calibration export requires AP lab v1.1.0 measurements.');return
        end
        if ~options.files.images && ~any(chosenData) && ~options.exportIndividualResults
            fail('Choose at least one image or data file to export.');return
        end
        options.figureMode="mean_only";
        if ~isempty(options.figureModes),options.figureMode=options.figureModes(1);end
        options.showCycleTraces=isempty(options.figureModes)|| ...
            any(ismember(options.figureModes,["median_traces","traces"]));
        modes=["per_group","pooled"];
        grouping=struct('labels',groupNames(assigned),'groupNumbers',assigned, ...
            'groupNames',groupNames,'groupColors',colors(1:groupCount,:), ...
            'meanMode',modes(get(summaryMode,'Value')), ...
            'showTraceCountInLegend',logical(get(legendCount,'Value')), ...
            'figureMode',options.figureMode, ...
            'figureModes',options.figureModes);
        accepted=true;uiresume(window);
    end

    function modes=selectedFigureModes()
        selected=logical(cell2mat(get(styleChecks,'Value')));
        modes=strings(1,0);
        if get(medianCheck,'Value'),modes=medianModes(selected);end
        if get(meanCheck,'Value'),modes=[modes meanModes(selected)];end
    end

    function updateContentHelp(~,~)
        [chosen,modes]=readExportChoices();
        selectedCount=numel(modes);
        if ~chosen.images
            message={'No summary images will be exported.', ...
                'Data-only export is allowed.'};
        else
            imageCount=selectedCount*(chosen.png+chosen.fig+chosen.pdf)* ...
                (chosen.withSubtitle+chosen.noSubtitle);
            message={sprintf('%d styles | %d image files selected.',selectedCount,imageCount), ...
                'Image choices do not change the calculated data.'};
        end
        set(contentHelp,'String',message,'ForegroundColor',theme.muted);
        count=sum(arrayfun(@(entry)chosen.(entry.key),batchCatalog));
        if chosen.projectMat
            message={sprintf('%d data file types selected.',count), ...
                'Project MAT allows future import / merging.', ...
                'Conditional reports are written when available.'};
            color=theme.muted;
        else
            message={sprintf('%d data file types selected.',count), ...
                'Project MAT is not selected.', ...
                'This export cannot be re-imported as a project.'};
            color=theme.danger;
        end
        if groupCount>1 && (chosen.metricsCsv || chosen.assignmentsCsv || chosen.meanCsv || ...
                chosen.screeningCsv || chosen.errorsCsv)
            if ~chosen.projectMat,message{2}='No project MAT. Import will be unavailable.';end
            message{3}='Grouped CSVs also include an Excel file by group.';
        end
        set(dataHelp,'String',message,'ForegroundColor',color);
        if chosen.images || count>0 || logical(get(individualCheck,'Value'))
            set(status,'String','Full reports and logs are private. Review the Redacted folder before sharing.', ...
                'ForegroundColor',theme.muted);
        end
    end

    function [chosen,modes]=readExportChoices()
        chosen=nd2_batch_export_options();
        chosen.png=logical(get(pngCheck,'Value'));
        chosen.fig=logical(get(figCheck,'Value'));
        chosen.pdf=logical(get(pdfCheck,'Value'));
        chosen.withSubtitle=logical(get(subtitleCheck,'Value'));
        chosen.noSubtitle=logical(get(cleanCheck,'Value'));
        modes=selectedFigureModes();
        chosen.images=~isempty(modes) && ...
            (chosen.png||chosen.fig||chosen.pdf) && (chosen.withSubtitle||chosen.noSubtitle);
        for choiceIndex=1:numel(batchCatalog)
            chosen.(batchCatalog(choiceIndex).key)=logical(get(dataChecks(choiceIndex),'Value'));
        end
    end

    function control=outputCheck(parent,position,value,tag,selected)
        control=uicontrol(parent,'Style','checkbox','Units','normalized', ...
            'Position',position,'String',value,'Value',selected, ...
            'BackgroundColor',theme.surface,'Tag',tag,'Callback',@updateContentHelp);
    end

    function allImages(~,~)
        set([medianCheck;meanCheck;styleChecks;pngCheck;figCheck;pdfCheck;subtitleCheck;cleanCheck],'Value',1);
        updateContentHelp();
    end

    function clearImages(~,~)
        set([medianCheck;meanCheck;styleChecks;pngCheck;figCheck;pdfCheck;subtitleCheck;cleanCheck],'Value',0);
        updateContentHelp();
    end

    function allData(~,~)
        enabled=strcmp(get(dataChecks,'Enable'),'on');
        set(dataChecks(enabled),'Value',1);updateContentHelp();
    end

    function clearData(~,~)
        set(dataChecks,'Value',0);updateContentHelp();
    end

    function cancel(~,~)
        uiresume(window);
    end

    function fail(message)
        set(status,'String',message,'ForegroundColor',theme.danger);
    end

    function resize(varargin)
        % Resize the contents without repositioning the native window.
        p=getpixelposition(definition);
        set(definition,'ColumnWidth',{35,max(95,p(3)-222),50,120});
    end
end

function [colors,names]=exportColorPalette(count)
if nargin<1,count=32;end
names={'Blue';'Orange';'Gold';'Purple';'Green';'Cyan';'Red'; ...
    'Navy';'Sky blue';'Teal';'Mint';'Forest green';'Olive';'Lime'; ...
    'Yellow';'Amber';'Coral';'Salmon';'Pink';'Rose';'Magenta'; ...
    'Burgundy';'Lavender';'Indigo';'Brown';'Tan';'Beige';'Slate'; ...
    'Charcoal';'Gray';'Black';'Copper'};
hex=["1F3A93";"56B4E9";"00897B";"66C2A5";"1B7837";"808000";"9ACD32"; ...
    "E6C200";"FFB000";"FF7F50";"FA8072";"E377C2";"CC6677";"CC00CC"; ...
    "882255";"B39DDB";"4B0082";"8C564B";"C49C94";"B79F71";"607D8B"; ...
    "444444";"808080";"000000";"B87333"];
digits=char(hex);
colors=[lines(7); ...
    [hex2dec(digits(:,1:2)) hex2dec(digits(:,3:4)) hex2dec(digits(:,5:6))]/255];
if count>size(colors,1)
    colors=unique([colors;hsv(count)],'rows','stable');
    names=[names;cellstr("Color "+string((numel(names)+1:count)'))];
end
colors=colors(1:count,:);
names=names(1:count);
end

function h=label(parent,position,value,fontSize,bold)
theme=nd2_ui_theme();
if isprop(parent,'BackgroundColor'),color=get(parent,'BackgroundColor');else,color=get(parent,'Color');end
h=uicontrol(parent,'Style','text','Units','normalized','Position',position,'String',value, ...
    'HorizontalAlignment','left','FontSize',fontSize,'BackgroundColor',color,'ForegroundColor',theme.muted);
if bold,set(h,'FontWeight','bold','ForegroundColor',theme.text);end
end

function h=button(parent,position,value,callback,primary,tag)
theme=nd2_ui_theme();
h=uicontrol(parent,'Style','pushbutton','Units','normalized','Position',position,'String',value, ...
    'Callback',callback,'Tag',tag,'BackgroundColor',theme.surface);
if primary,set(h,'BackgroundColor',theme.primary,'ForegroundColor','w','FontWeight','bold');end
end
