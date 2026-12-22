function [values, accepted] = nd2_request_screen_limits(heading, description, labels, defaults, positive)
%ND2_REQUEST_SCREEN_LIMITS Read numeric limits with inline validation.
values = defaults(:)';
accepted = false;
theme = nd2_ui_theme();
count = numel(labels);
height = 236 + 52 * count;
window = dialog('Name', heading, 'Tag', 'apnd2ScreenLimits', ...
    'Color', theme.background, 'Position', [100 100 610 height], ...
    'Resize', 'off', 'CloseRequestFcn', @cancel);
set(window, 'DefaultUicontrolFontName', theme.font, 'DefaultUicontrolFontSize', 10);
movegui(window, 'center');
uicontrol(window, 'Style', 'text', 'Position', [28 height-58 554 32], ...
    'String', heading, 'FontSize', 17, 'FontWeight', 'bold', ...
    'BackgroundColor', theme.background, 'ForegroundColor', theme.text, ...
    'HorizontalAlignment', 'left');
uicontrol(window, 'Style', 'text', 'Position', [28 height-112 554 48], ...
    'String', description, 'BackgroundColor', theme.background, ...
    'ForegroundColor', theme.muted, 'HorizontalAlignment', 'left');
edits = gobjects(1, count);
for k = 1:count
    y = height - 155 - (k-1)*52;
    uicontrol(window, 'Style', 'text', 'Position', [28 y 390 28], ...
        'String', labels{k}, 'HorizontalAlignment', 'left', ...
        'BackgroundColor', theme.background, 'ForegroundColor', theme.text);
    edits(k) = uicontrol(window, 'Style', 'edit', 'Position', [432 y 150 32], ...
        'String', sprintf('%.3f', defaults(k)), 'BackgroundColor', 'w', ...
        'Tag', sprintf('screenLimit%d', k));
end
errorLabel = uicontrol(window, 'Style', 'text', 'Position', [28 73 554 42], ...
    'String', 'Values are suggested from the loaded recordings. Adjust them for your experiment.', ...
    'HorizontalAlignment', 'left', 'BackgroundColor', theme.background, ...
    'ForegroundColor', theme.muted);
uicontrol(window, 'Style', 'pushbutton', 'Position', [320 24 122 38], ...
    'String', 'Cancel', 'Callback', @cancel);
uicontrol(window, 'Style', 'pushbutton', 'Position', [454 24 128 38], ...
    'String', 'Continue', 'Callback', @accept, 'Tag', 'screenLimitsAccept', ...
    'BackgroundColor', theme.primary, 'ForegroundColor', 'w', 'FontWeight', 'bold');
nd2_style_window(window);
uiwait(window);
if isgraphics(window), delete(window); end

    function accept(~, ~)
        candidate = arrayfun(@(h) str2double(get(h, 'String')), edits);
        invalid = ~isfinite(candidate) | candidate < 0 | (positive & candidate <= 0);
        if any(invalid)
            invalidIndex = find(invalid, 1);
            if positive(invalidIndex), rule = 'greater than zero'; else, rule = 'zero or greater'; end
            set(errorLabel, 'String', sprintf('%s Enter a finite number %s.', labels{invalidIndex}, rule), ...
                'ForegroundColor', theme.danger);
            uicontrol(edits(invalidIndex));
            return
        end
        values = candidate;
        accepted = true;
        uiresume(window);
    end

    function cancel(~, ~)
        uiresume(window);
    end
end
