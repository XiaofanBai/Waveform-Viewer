function page=wv_help(topic)
%WV_HELP Open a local reference page without a browser or network connection.
info=wv_version();
theme=nd2_ui_theme();
root=fileparts(fileparts(mfilename('fullpath')));
if isdeployed,root=ctfroot;end
switch topic
    case 'About'
        body={info.title;'';['Developed by ' info.developer];info.lab; ...
            info.department;info.institution;info.year;'';info.intendedUse};
    case 'How to Cite'
        c=wv_citation(info);
        body={c.request;c.scope;'';c.authors;c.title;c.publisher;''; ...
            'Report the MATLAB and Bio-Formats versions, measurement method, alignment,'; ...
            'screening settings, aggregation unit and any manual exclusions.'; ...
            'See CITATION.cff for machine-readable metadata.';c.voluntary};
    case {'User Guide','License','Data dictionary'}
        filename='USER_GUIDE.md';
        if strcmp(topic,'Data dictionary'),filename='DATA_DICTIONARY.md';end
        if strcmp(topic,'License'),filename='LICENSE.md';end
        file=fullfile(root,filename);
        if isfile(file)
            body=splitlines(fileread(file,'Encoding','UTF-8'));
            if ~strcmp(topic,'License')
                % A list box cannot render Markdown tables. Stack their cells for reading.
                rendered={};
                for lineIndex=1:numel(body)
                    line=erase(body{lineIndex},{'**','`'});
                    if startsWith(line,'![')
                        line=['Illustration: ' extractBefore(line(3:end),']')];
                    end
                    if startsWith(line,'|')
                        if startsWith(line,'| ---'),continue;end
                        cells=strtrim(split(line,'|'));
                        cells=cells(2:end-1);
                        cells(2:end)=strcat({'    '},cells(2:end));
                        rendered=[rendered; cells(:)]; %#ok<AGROW>
                    else
                        rendered{end+1,1}=line; %#ok<AGROW>
                    end
                end
                body=rendered;
            end
            if strcmp(topic,'License')
                fullText=fullfile(root,'COPYING.txt');
                if isfile(fullText)
                    body=[body(:);{''};splitlines(fileread(fullText,'Encoding','UTF-8'))];
                else
                    body{end+1}='Missing document: COPYING.txt';
                end
            end
        else
            body={['Missing document: ' filename];'Restore the complete Waveform Viewer distribution.'};
        end
    otherwise
        error('WV:UnknownTopic','Unknown help topic.');
end
p=get(groot,'ScreenSize');
height=min(610,p(4)-100);
if iscell(body) && numel(body)<12,height=min(height,375);end
page=figure('Name',[info.name ' | ' topic],'NumberTitle','off', ...
    'Tag','wvHelpPage','Color',theme.background,'MenuBar','none','ToolBar','none', ...
    'Position',[30 30 min(810,p(3)-80) height]);
movegui(page,'center');
uicontrol(page,'Style','text','String',topic,'Units','normalized', ...
    'Position',[.035 .87 .93 .105],'FontSize',17,'FontWeight','bold', ...
    'HorizontalAlignment','left','BackgroundColor',theme.background,'ForegroundColor',theme.text);
uicontrol(page,'Style','listbox','Value',1, ...
    'String',body,'Units','normalized','Position',[.035 .15 .93 .71], ...
    'FontSize',11,'HorizontalAlignment','left','BackgroundColor',theme.surface, ...
    'ForegroundColor',theme.text,'Tag','wvHelpText');
uicontrol(page,'Style','pushbutton','String','Close','Units','normalized', ...
    'Position',[.76 .035 .205 .085],'Callback',@(~,~)delete(page), ...
    'BackgroundColor',theme.primary,'Tag','wvHelpClose');
if strcmp(topic,'User Guide')
    labels={'Groups','Screening','Export'};
    keys={'groups','screening','export'};
    for k=1:3
        file=fullfile(root,'docs',['guide-' keys{k} '.png']);
        if ~isfile(file),continue;end
        uicontrol(page,'Style','pushbutton','String',labels{k},'Units','normalized', ...
            'Position',[.035+.162*(k-1) .035 .15 .085],'Tag',['wvGuide_' keys{k}], ...
            'TooltipString','Open the annotated example', ...
            'Callback',@(~,~)showExample(file,labels{k}));
    end
    uicontrol(page,'Style','pushbutton','String','Data dictionary','Units','normalized', ...
        'Position',[.521 .035 .215 .085],'Tag','wvDictionary', ...
        'Callback',@(~,~)wv_help('Data dictionary'));
end
nd2_style_window(page);
end

function showExample(file,label)
pic=imread(file);
screen=get(groot,'ScreenSize');
dims=[size(pic,2) size(pic,1)];
scale=min([1 (screen(3)-90)/dims(1) (screen(4)-130)/dims(2)]);
f=figure('Name',['Waveform Viewer | ' label ' | Synthetic example'], ...
    'Tag','wvGuideExample','NumberTitle','off','MenuBar','none','ToolBar','none', ...
    'Color','w','Position',[30 30 round(dims*scale)]);
ax=axes('Parent',f,'Position',[0 0 1 1]);
image(ax,pic);
axis(ax,'image');axis(ax,'off');
movegui(f,'center');
end
