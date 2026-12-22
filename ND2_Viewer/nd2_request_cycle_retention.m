function [settings, accepted] = nd2_request_cycle_retention(current)
%ND2_REQUEST_CYCLE_RETENTION Edit cycle limits and weighting together.
settings = current;
accepted = false;
theme = nd2_ui_theme();
window = dialog('Name', 'Cycle retention & averaging', ...
    'Tag', 'apnd2CycleSettings', 'Color', theme.background, ...
    'Position', [100 100 700 580], 'Resize', 'off', ...
    'CloseRequestFcn', @cancel, 'WindowKeyPressFcn', @onKey);
set(window, 'DefaultUicontrolFontName', theme.font, 'DefaultUicontrolFontSize', 10);
movegui(window, 'center');
label(window, [28 525 644 30], 'Cycle retention & averaging', 18, true);
label(window, [28 493 644 26], ...
    'Choose how many screened cycles to keep and how they contribute to the mean.', 10, false);

limitGroup = uibuttongroup(window, 'Units', 'pixels', ...
    'Position', [28 354 644 132], 'BackgroundColor', theme.surface, ...
    'HighlightColor', theme.border, 'SelectionChangedFcn', @refresh);
label(limitGroup, [18 95 606 24], '01  Cycles retained per ND2 file', 11, true);
maxButton = uicontrol(limitGroup, 'Style', 'radiobutton', ...
    'Position', [18 56 165 28], 'String', 'Keep up to', 'Tag', 'maximum', ...
    'BackgroundColor', theme.surface);
maximum = current.maximumPerRecording;
if ~isfinite(maximum), maximum = 5; end
limitEdit = uicontrol(limitGroup, 'Style', 'edit', ...
    'Position', [175 56 68 29], 'String', sprintf('%d', maximum), ...
    'Tag', 'cycleMaximum', 'BackgroundColor', 'w', 'Callback', @refresh);
label(limitGroup, [253 55 110 27], 'cycles per file', 10, false);
allButton = uicontrol(limitGroup, 'Style', 'radiobutton', ...
    'Position', [380 56 236 28], 'String', 'Keep all screened cycles', ...
    'Tag', 'all', 'BackgroundColor', theme.surface);
label(limitGroup, [18 12 606 32], ...
    'Applied after cycle screening. A limit keeps cycles evenly across the recording.', 10, false);

modeGroup = uibuttongroup(window, 'Units', 'pixels', ...
    'Position', [28 140 644 198], 'BackgroundColor', theme.surface, ...
    'HighlightColor', theme.border, 'SelectionChangedFcn', @refresh);
label(modeGroup, [18 162 606 24], '02  Contribution to the final mean', 11, true);
individualButton = uicontrol(modeGroup, 'Style', 'radiobutton', ...
    'Position', [18 123 606 29], 'String', 'Individual cycles  |  Equal weight per cycle', ...
    'Tag', 'individual', 'FontWeight', 'bold', 'BackgroundColor', theme.surface);
label(modeGroup, [40 87 570 34], ...
    {'Pool the retained cycles. A file with 5 cycles contributes more than one with 2.', ...
    'The final comparison contains one curve per retained cycle.'}, 10, false);
meanButton = uicontrol(modeGroup, 'Style', 'radiobutton', ...
    'Position', [18 49 606 29], 'String', 'Per-file mean  |  Equal weight per ND2 file', ...
    'Tag', 'per_file_mean', 'FontWeight', 'bold', 'BackgroundColor', theme.surface);
label(modeGroup, [40 10 570 36], ...
    {'Average each file first. Files with 5 and 2 cycles each contribute one curve.', ...
    'The final comparison contains one mean curve per retained ND2 file.'}, 10, false);

summaryLabel = label(window, [28 83 644 42], '', 10, false);
set(summaryLabel, 'Tag', 'cycleSettingsSummary');
uicontrol(window, 'Style', 'pushbutton', 'Position', [420 24 112 38], ...
    'String', 'Cancel', 'Callback', @cancel, 'Tag', 'cycleSettingsCancel');
uicontrol(window, 'Style', 'pushbutton', 'Position', [544 24 128 38], ...
    'String', 'Apply settings', 'Callback', @accept, ...
    'Tag', 'cycleSettingsApply', 'BackgroundColor', theme.primary, ...
    'ForegroundColor', 'w', 'FontWeight', 'bold');
if strcmp(current.limitMode, 'all')
    set(limitGroup, 'SelectedObject', allButton);
else
    set(limitGroup, 'SelectedObject', maxButton);
end
if strcmp(current.outputMode, 'per_file_mean')
    set(modeGroup, 'SelectedObject', meanButton);
else
    set(modeGroup, 'SelectedObject', individualButton);
end
nd2_style_window(window);
refresh();
uiwait(window);
if isgraphics(window), delete(window); end

    function refresh(varargin)
        useAll = get(limitGroup, 'SelectedObject') == allButton;
        if useAll
            set(limitEdit, 'Enable', 'off');
            limitText = 'All screened cycles per file';
        else
            set(limitEdit, 'Enable', 'on');
            limitText = sprintf('Up to %s cycles per file', strtrim(get(limitEdit, 'String')));
        end
        if get(modeGroup, 'SelectedObject') == meanButton
            modeText = 'Per-file mean: equal file weight';
        else
            modeText = 'Individual cycles: equal cycle weight';
        end
        set(summaryLabel, 'ForegroundColor', theme.primary, ...
            'String', {sprintf('%s  |  %s', limitText, modeText), ...
            'For previously screened data, run Screen + Select Cycles again to apply changes.'});
    end

    function accept(~, ~)
        candidate = current;
        candidate.limitMode = get(get(limitGroup, 'SelectedObject'), 'Tag');
        candidate.outputMode = get(get(modeGroup, 'SelectedObject'), 'Tag');
        if strcmp(candidate.limitMode, 'all')
            candidate.maximumPerRecording = Inf;
        else
            value = str2double(get(limitEdit, 'String'));
            if ~isfinite(value) || value < 1 || value ~= round(value)
                set(summaryLabel, 'String', 'Enter a whole number of at least 1, or choose Keep all screened cycles.', ...
                    'ForegroundColor', theme.danger);
                uicontrol(limitEdit);
                return
            end
            candidate.maximumPerRecording = value;
        end
        settings = candidate;
        accepted = true;
        uiresume(window);
    end

    function cancel(~, ~)
        accepted = false;
        uiresume(window);
    end

    function onKey(~, event)
        if strcmp(event.Key, 'escape'), cancel([], []); end
    end
end

function control = label(parent, position, value, fontSize, bold)
theme = nd2_ui_theme();
if isprop(parent, 'BackgroundColor'), background = get(parent, 'BackgroundColor');
else, background = get(parent, 'Color'); end
control = uicontrol(parent, 'Style', 'text', 'Position', position, ...
    'String', value, 'HorizontalAlignment', 'left', 'FontSize', fontSize, ...
    'BackgroundColor', background, 'ForegroundColor', theme.muted);
if bold, set(control, 'FontWeight', 'bold', 'ForegroundColor', theme.text); end
end
