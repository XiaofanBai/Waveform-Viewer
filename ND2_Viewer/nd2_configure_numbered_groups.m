function [grouping, accepted] = nd2_configure_numbered_groups( ...
        results, rootDirectory)
%ND2_CONFIGURE_NUMBERED_GROUPS Assign recordings by group number.

arguments
    results (1, :) cell
    rootDirectory (1, 1) string = ""
end

results = results(~cellfun(@isempty, results));
if isempty(results)
    error('APND2:NoResults', 'There are no AP results to group.');
end

recordingCount = numel(results);
recordings = strings(recordingCount, 1);
defaultLabels = strings(recordingCount, 1);
for index = 1:recordingCount
    recordings(index) = string(results{index}.baseName);
    defaultLabels(index) = defaultGroupLabel(results{index}, rootDirectory);
end
[defaultNames, ~, defaultGroupNumbers] = unique(defaultLabels, 'stable');
initialGroupCount = numel(defaultNames);
palette = lines(max(7, recordingCount));

grouping = struct();
accepted = false;
selectedDefinitionRow = 1;
groupNames = strings(recordingCount, 1);
groupColors = palette(1:recordingCount, :);
groupNames(1:initialGroupCount) = defaultNames;
for groupNumber = initialGroupCount+1:recordingCount
    groupNames(groupNumber) = "Group " + groupNumber;
end

screen = get(groot, 'ScreenSize');
theme = nd2_ui_theme();
width = min(1180, screen(3) - 100);
height = min(820, screen(4) - 110);
dialogFig = figure('Name', 'Configure AP experimental groups', ...
    'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none', ...
    'Color', theme.background, 'WindowStyle', 'modal', ...
    'Resize', 'on', ...
    'Position', [max(30, (screen(3)-width)/2) ...
    max(50, (screen(4)-height)/2) width height], ...
    'CloseRequestFcn', @onCancel);
set(dialogFig, 'DefaultUicontrolFontName', theme.font, 'DefaultUicontrolFontSize', 10);
uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.035 0.933 0.60 0.045], 'String', 'Experimental groups', ...
    'FontSize', 19, 'FontWeight', 'bold', 'HorizontalAlignment', 'left', ...
    'BackgroundColor', theme.background, 'ForegroundColor', theme.text);

uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.035 0.882 0.93 0.035], ...
    'String', '01  Assign recordings to a group number.    02  Set each group name and color below.', ...
    'HorizontalAlignment', 'left', 'FontSize', 10.5, ...
    'BackgroundColor', get(dialogFig, 'Color'));
uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.69 0.942 0.16 0.035], ...
    'String', 'Number of groups:', 'HorizontalAlignment', 'right', ...
    'FontWeight', 'bold', 'BackgroundColor', get(dialogFig, 'Color'));
groupCountPopup = uicontrol(dialogFig, 'Style', 'popupmenu', ...
    'Units', 'normalized', 'Position', [0.86 0.94 0.105 0.042], ...
    'String', cellstr(string(1:recordingCount)), ...
    'Value', initialGroupCount, 'BackgroundColor', 'w', ...
    'Callback', @onGroupCountChanged);

assignmentData = [cellstr(recordings) ...
    cellstr(string(defaultGroupNumbers))];
assignmentTable = uitable(dialogFig, 'Units', 'normalized', ...
    'Position', [0.035 0.51 0.93 0.365], ...
    'Data', assignmentData, ...
    'ColumnName', {'ND2 recording', 'Group number'}, ...
    'ColumnEditable', [false true], ...
    'ColumnFormat', {'char', cellstr(string(1:initialGroupCount))}, ...
    'ColumnWidth', {520 140}, 'RowName', []);

uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.035 0.462 0.56 0.032], ...
    'String', 'Group names & colors', 'HorizontalAlignment', 'left', ...
    'FontSize', 10.5, 'FontWeight', 'bold', ...
    'BackgroundColor', get(dialogFig, 'Color'));
definitionTable = uitable(dialogFig, 'Units', 'normalized', ...
    'Position', [0.035 0.19 0.56 0.27], ...
    'Data', definitionData(initialGroupCount), ...
    'ColumnName', {'Group', 'Group name', 'Color'}, ...
    'ColumnEditable', [false true false], ...
    'ColumnWidth', {100 260 110}, 'RowName', [], ...
    'CellSelectionCallback', @onSelectDefinition);
uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.625 0.466 0.18 0.028], ...
    'String', 'Selected group color', 'HorizontalAlignment', 'left', ...
    'BackgroundColor', get(dialogFig, 'Color'));
colorPreview = uipanel(dialogFig, 'Units', 'normalized', ...
    'Position', [0.815 0.466 0.15 0.028], 'BorderType', 'line', ...
    'BackgroundColor', groupColors(1, :));

uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.625 0.397 0.34 0.052], ...
    'String', 'Choose selected group color', 'Callback', @onChooseColor);
uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.625 0.333 0.34 0.052], ...
    'String', 'Assign automatic colors', 'Callback', @onAutomaticColors);

uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.625 0.282 0.34 0.032], ...
    'String', 'Final summary:', 'HorizontalAlignment', 'left', ...
    'FontWeight', 'bold', 'BackgroundColor', get(dialogFig, 'Color'));
modePopup = uicontrol(dialogFig, 'Style', 'popupmenu', ...
    'Units', 'normalized', 'Position', [0.625 0.232 0.34 0.046], ...
    'String', {'One colored mean per group', ...
    'One pooled mean for all groups'}, 'BackgroundColor', 'w');

legendCountCheck = uicontrol(dialogFig, 'Style', 'checkbox', ...
    'Units', 'normalized', 'Position', [0.625 0.184 0.34 0.040], ...
    'String', 'Add trace count to legend: (n=12)', ...
    'Value', 1, 'BackgroundColor', get(dialogFig, 'Color'));
uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.635 0.140 0.325 0.034], ...
    'String', 'n = retained traces/curves used to calculate the mean.', ...
    'HorizontalAlignment', 'left', ...
    'ForegroundColor', [0.32 0.36 0.43], ...
    'BackgroundColor', get(dialogFig, 'Color'));

uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.59 0.065 0.18 0.072], 'String', 'Cancel', ...
    'Callback', @onCancel);
uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.785 0.065 0.18 0.072], 'String', 'Use these groups', ...
    'FontWeight', 'bold', 'ForegroundColor', 'w', ...
    'BackgroundColor', [0.10 0.45 0.75], 'Callback', @onAccept);

nd2_style_window(dialogFig);
set(dialogFig, 'SizeChangedFcn', @resizeTables);
resizeTables();
uiwait(dialogFig);
if isgraphics(dialogFig)
    delete(dialogFig);
end

    function resizeTables(varargin)
        assignmentPosition = getpixelposition(assignmentTable);
        definitionPosition = getpixelposition(definitionTable);
        set(assignmentTable, 'ColumnWidth', {max(220, assignmentPosition(3)-155), 130});
        set(definitionTable, 'ColumnWidth', {85, max(130, definitionPosition(3)-215), 105});
    end

    function data = definitionData(groupCount)
        numbers = string((1:groupCount)');
        names = groupNames(1:groupCount);
        colors = strings(groupCount, 1);
        for number = 1:groupCount
            colors(number) = rgbToHex(groupColors(number, :));
        end
        data = [cellstr(numbers) cellstr(names) cellstr(colors)];
    end

    function saveDefinitionEdits()
        data = get(definitionTable, 'Data');
        if isempty(data)
            return
        end
        count = size(data, 1);
        editedNames = strip(string(data(:, 2)));
        for number = 1:count
            if strlength(editedNames(number)) == 0 || ...
                    ismissing(editedNames(number))
                editedNames(number) = "Group " + number;
            end
        end
        groupNames(1:count) = editedNames;
        for number = 1:count
            groupColors(number, :) = hexToRGB(string(data{number, 3}));
        end
    end

    function onGroupCountChanged(~, ~)
        saveDefinitionEdits();
        groupCount = get(groupCountPopup, 'Value');
        data = get(assignmentTable, 'Data');
        assigned = round(str2double(string(data(:, 2))));
        assigned(~isfinite(assigned) | assigned < 1) = 1;
        assigned(assigned > groupCount) = groupCount;
        data(:, 2) = cellstr(string(assigned));
        set(assignmentTable, 'Data', data, ...
            'ColumnFormat', {'char', cellstr(string(1:groupCount))});
        set(definitionTable, 'Data', definitionData(groupCount));
        selectedDefinitionRow = min(selectedDefinitionRow, groupCount);
        set(colorPreview, 'BackgroundColor', ...
            groupColors(selectedDefinitionRow, :));
    end

    function onSelectDefinition(~, event)
        if ~isempty(event.Indices)
            selectedDefinitionRow = event.Indices(1, 1);
            saveDefinitionEdits();
            set(colorPreview, 'BackgroundColor', ...
                groupColors(selectedDefinitionRow, :));
        end
    end

    function onChooseColor(~, ~)
        saveDefinitionEdits();
        groupCount = get(groupCountPopup, 'Value');
        selectedDefinitionRow = min(max(1, selectedDefinitionRow), groupCount);
        currentColor = groupColors(selectedDefinitionRow, :);
        chosenColor = uisetcolor(currentColor, ...
            ['Choose color for group ' num2str(selectedDefinitionRow)]);
        if isequal(chosenColor, 0) || ...
                max(abs(double(chosenColor(:)) - double(currentColor(:)))) <= eps
            return
        end
        groupColors(selectedDefinitionRow, :) = chosenColor;
        set(definitionTable, 'Data', definitionData(groupCount));
        set(colorPreview, 'BackgroundColor', chosenColor);
    end

    function onAutomaticColors(~, ~)
        saveDefinitionEdits();
        groupCount = get(groupCountPopup, 'Value');
        automaticPalette = lines(max(7, groupCount));
        groupColors(1:groupCount, :) = automaticPalette(1:groupCount, :);
        set(definitionTable, 'Data', definitionData(groupCount));
        set(colorPreview, 'BackgroundColor', ...
            groupColors(selectedDefinitionRow, :));
    end

    function onAccept(~, ~)
        saveDefinitionEdits();
        groupCount = get(groupCountPopup, 'Value');
        assignment = get(assignmentTable, 'Data');
        groupNumbers = round(str2double(string(assignment(:, 2))));
        if any(~isfinite(groupNumbers) | groupNumbers < 1 | ...
                groupNumbers > groupCount)
            waitfor(errordlg('Choose a valid group number for every ND2.', ...
                'Invalid group assignment', 'modal'));
            return
        end
        missingGroups = setdiff((1:groupCount)', unique(groupNumbers));
        if ~isempty(missingGroups)
            message = sprintf(['Group(s) %s have no ND2 recording. Assign at ' ...
                'least one recording to each group or reduce Number of groups.'], ...
                strjoin(string(missingGroups), ', '));
            waitfor(errordlg(message, 'Empty experimental group', 'modal'));
            return
        end
        names = strip(groupNames(1:groupCount));
        if numel(unique(lower(names))) ~= groupCount
            waitfor(errordlg('Each group must have a unique name.', ...
                'Duplicate group names', 'modal'));
            return
        end
        labels = names(groupNumbers);
        if get(modePopup, 'Value') == 1
            meanMode = "per_group";
        else
            meanMode = "pooled";
        end
        grouping = struct( ...
            'labels', labels(:), ...
            'groupNumbers', groupNumbers(:), ...
            'groupNames', names(:), ...
            'groupColors', groupColors(1:groupCount, :), ...
            'meanMode', meanMode, ...
            'showTraceCountInLegend', ...
            logical(get(legendCountCheck, 'Value')));
        accepted = true;
        uiresume(dialogFig);
    end

    function onCancel(~, ~)
        accepted = false;
        if isgraphics(dialogFig)
            uiresume(dialogFig);
        end
    end
end

function label = defaultGroupLabel(result, rootDirectory)
parentDirectory = fileparts(char(string(result.filePath)));
[~, parentName] = fileparts(parentDirectory);
label = strip(string(parentName));
if strlength(label) == 0 && strlength(rootDirectory) > 0
    rootPath = regexprep(char(rootDirectory), '[\\/]+$', '');
    [~, rootName] = fileparts(rootPath);
    label = strip(string(rootName));
end
if strlength(label) == 0
    label = "Group 1";
end
end

function hex = rgbToHex(rgb)
rgb255 = round(255 * min(1, max(0, double(rgb(:)'))));
hex = string(sprintf('#%02X%02X%02X', ...
    rgb255(1), rgb255(2), rgb255(3)));
end

function rgb = hexToRGB(hex)
tokens = regexp(char(string(hex)), ...
    '^#?([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$', ...
    'tokens', 'once');
if isempty(tokens)
    rgb = [0.0000 0.4470 0.7410];
else
    rgb = [hex2dec(tokens{1}) hex2dec(tokens{2}) ...
        hex2dec(tokens{3})] / 255;
end
end
