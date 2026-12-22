function [grouping, accepted] = nd2_configure_groups( ...
        results, rootDirectory, analysisLabel)
%ND2_CONFIGURE_GROUPS Assign recordings to colored experimental groups.

arguments
    results (1, :) cell
    rootDirectory (1, 1) string = ""
    analysisLabel (1, 1) string = "AP"
end

results = results(~cellfun(@isempty, results));
if isempty(results)
    error('APND2:NoResults', 'There are no %s results to group.', ...
        char(analysisLabel));
end

if strcmpi(analysisLabel, "AP")
    [grouping, accepted] = nd2_configure_numbered_groups( ...
        results, rootDirectory);
    return
end

n = numel(results);
recordings = strings(n, 1);
groupLabels = strings(n, 1);
for index = 1:n
    result = results{index};
    recordings(index) = string(result.baseName);
    groupLabels(index) = defaultGroupLabel(result, rootDirectory);
end
groupLabels = fillEmptyGroups(groupLabels);
colorHex = automaticColorHex(groupLabels);

grouping = struct();
accepted = false;
selectedRow = 1;

screen = get(groot, 'ScreenSize');
width = min(1050, max(780, screen(3) - 180));
height = min(720, max(560, screen(4) - 180));
dialogFig = figure('Name', sprintf('Configure %s experimental groups', ...
    char(analysisLabel)), ...
    'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none', ...
    'Color', [0.97 0.98 0.99], 'WindowStyle', 'modal', ...
    'Resize', 'on', ...
    'Position', [max(30, (screen(3)-width)/2) ...
    max(60, (screen(4)-height)/2) width height], ...
    'CloseRequestFcn', @onCancel);

uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.035 0.925 0.93 0.055], ...
    'String', ['Edit the Group column. Select any row and use Choose group ' ...
    'color; all rows with the same group name receive that color.'], ...
    'HorizontalAlignment', 'left', 'FontSize', 10.5, ...
    'BackgroundColor', get(dialogFig, 'Color'));

tableData = [cellstr(recordings) cellstr(groupLabels) cellstr(colorHex)];
groupTable = uitable(dialogFig, 'Units', 'normalized', ...
    'Position', [0.035 0.245 0.93 0.67], ...
    'Data', tableData, ...
    'ColumnName', {'ND2 recording', 'Experimental group', 'Color'}, ...
    'ColumnEditable', [false true false], ...
    'ColumnWidth', {330 250 110}, ...
    'RowName', [], 'CellSelectionCallback', @onSelectCell);
colorPreview = uipanel(dialogFig, 'Units', 'normalized', ...
    'Position', [0.485 0.176 0.025 0.034], 'BorderType', 'line', ...
    'BackgroundColor', hexToRGB(colorHex(1)));

uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.035 0.165 0.23 0.052], ...
    'String', 'Choose selected group color', ...
    'Callback', @onChooseColor);
uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.285 0.165 0.19 0.052], ...
    'String', 'Assign automatic colors', ...
    'Callback', @onAutomaticColors);
uicontrol(dialogFig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.515 0.174 0.16 0.032], ...
    'String', 'Final summary:', 'HorizontalAlignment', 'right', ...
    'BackgroundColor', get(dialogFig, 'Color'));
modePopup = uicontrol(dialogFig, 'Style', 'popupmenu', ...
    'Units', 'normalized', 'Position', [0.69 0.165 0.275 0.052], ...
    'String', {'One colored mean per group', 'One pooled mean for all groups'}, ...
    'BackgroundColor', 'w');

uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.59 0.055 0.18 0.065], 'String', 'Cancel', ...
    'Callback', @onCancel);
uicontrol(dialogFig, 'Style', 'pushbutton', 'Units', 'normalized', ...
    'Position', [0.785 0.055 0.18 0.065], 'String', 'Use these groups', ...
    'FontWeight', 'bold', 'ForegroundColor', 'w', ...
    'BackgroundColor', [0.10 0.45 0.75], 'Callback', @onAccept);

uiwait(dialogFig);
if isgraphics(dialogFig)
    delete(dialogFig);
end

    function onSelectCell(~, event)
        if ~isempty(event.Indices)
            selectedRow = event.Indices(1, 1);
            data = get(groupTable, 'Data');
            set(colorPreview, 'BackgroundColor', ...
                hexToRGB(string(data{selectedRow, 3})));
        end
    end

    function onChooseColor(~, ~)
        data = get(groupTable, 'Data');
        selectedRow = min(max(1, selectedRow), size(data, 1));
        labels = fillEmptyGroups(string(data(:, 2)));
        selectedGroup = labels(selectedRow);
        currentColor = hexToRGB(string(data{selectedRow, 3}));
        chosenColor = uisetcolor(currentColor, ...
            ['Choose color for ' char(selectedGroup)]);
        if isequal(chosenColor, 0) || ...
                max(abs(double(chosenColor(:)) - double(currentColor(:)))) <= eps
            return
        end
        chosenHex = rgbToHex(chosenColor);
        groupRows = labels == selectedGroup;
        data(groupRows, 2) = cellstr(labels(groupRows));
        data(groupRows, 3) = {char(chosenHex)};
        set(groupTable, 'Data', data);
        set(colorPreview, 'BackgroundColor', chosenColor);
    end

    function onAutomaticColors(~, ~)
        data = get(groupTable, 'Data');
        labels = fillEmptyGroups(string(data(:, 2)));
        data(:, 2) = cellstr(labels);
        data(:, 3) = cellstr(automaticColorHex(labels));
        set(groupTable, 'Data', data);
        set(colorPreview, 'BackgroundColor', ...
            hexToRGB(string(data{selectedRow, 3})));
    end

    function onAccept(~, ~)
        data = get(groupTable, 'Data');
        labels = fillEmptyGroups(string(data(:, 2)));
        [groupNames, ~, groupIndex] = unique(labels, 'stable');
        groupColors = zeros(numel(groupNames), 3);
        for groupNumber = 1:numel(groupNames)
            firstRow = find(groupIndex == groupNumber, 1, 'first');
            groupColors(groupNumber, :) = hexToRGB(string(data{firstRow, 3}));
        end
        if get(modePopup, 'Value') == 1
            meanMode = "per_group";
        else
            meanMode = "pooled";
        end
        grouping = struct( ...
            'labels', labels(:), ...
            'groupNames', groupNames(:), ...
            'groupColors', groupColors, ...
            'meanMode', meanMode);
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
label = string(parentName);
if strlength(strip(label)) == 0 && strlength(rootDirectory) > 0
    rootPath = regexprep(char(rootDirectory), '[\\/]+$', '');
    [~, rootName] = fileparts(rootPath);
    label = string(rootName);
end
if strlength(strip(label)) == 0
    label = "Group 1";
end
end

function labels = fillEmptyGroups(labels)
labels = strip(string(labels(:)));
labels(ismissing(labels) | strlength(labels) == 0) = "Group 1";
end

function colorHex = automaticColorHex(labels)
[groupNames, ~, groupIndex] = unique(labels, 'stable');
palette = lines(max(7, numel(groupNames)));
colorHex = strings(numel(labels), 1);
for index = 1:numel(labels)
    colorHex(index) = rgbToHex(palette(groupIndex(index), :));
end
end

function hex = rgbToHex(rgb)
rgb = min(1, max(0, double(rgb(:)')));
rgb255 = round(255 * rgb);
hex = string(sprintf('#%02X%02X%02X', rgb255(1), rgb255(2), rgb255(3)));
end

function rgb = hexToRGB(hex)
tokens = regexp(char(string(hex)), '^#?([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$', ...
    'tokens', 'once');
if isempty(tokens)
    rgb = [0.0000 0.4470 0.7410];
    return
end
rgb = [hex2dec(tokens{1}) hex2dec(tokens{2}) hex2dec(tokens{3})] / 255;
end
