function nd2_style_window(window)
%ND2_STYLE_WINDOW Consistent native controls without changing callbacks.
theme = nd2_ui_theme();
set(window, 'DefaultUicontrolFontName', theme.font, ...
    'DefaultUicontrolFontSize', 10, 'DefaultAxesFontName', theme.font);
controls = findall(window, 'Type', 'uicontrol');
for k = 1:numel(controls)
    control = controls(k);
    set(control, 'FontName', theme.font);
    style = get(control, 'Style');
    if ismember(style, {'pushbutton', 'edit', 'popupmenu', 'checkbox', 'radiobutton'})
        set(control, 'FontSize', max(10, get(control, 'FontSize')));
    end
    if strcmp(style, 'pushbutton')
        background = get(control, 'BackgroundColor');
        if max(background) - min(background) < 0.15
            set(control, 'BackgroundColor', theme.surface, 'ForegroundColor', theme.text);
        else
            set(control, 'BackgroundColor', theme.primary, 'ForegroundColor', 'w');
        end
    end
end
tables = findall(window, 'Type', 'uitable');
for k = 1:numel(tables)
    set(tables(k), 'FontName', theme.font, 'FontSize', 10, ...
        'ForegroundColor', theme.text, ...
        'BackgroundColor', [theme.surface; 0.965 0.977 0.99]);
end
end
