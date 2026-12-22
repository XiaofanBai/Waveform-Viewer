function [mode,viewer] = nd2_request_analysis_mode()
%ND2_REQUEST_ANALYSIS_MODE Local welcome screen for new and saved analyses.
app=wv_version();
mode='';
viewer=gobjects(0);
screen=get(groot,'ScreenSize');
w=min(960,screen(3)-60);
h=min(670,screen(4)-100);
window=uifigure('Name',app.title,'Tag','apnd2AnalysisMode','Visible','off', ...
    'Color',[.96 .97 .99],'Position',[10 10 w h],'CloseRequestFcn',@dismiss);
finish=onCleanup(@()closeWelcome(window));
movegui(window,'center');
grid=uigridlayout(window,[1 1],'Padding',[0 0 0 0]);
grid.RowHeight={'1x'};
grid.ColumnWidth={'1x'};
root=fileparts(mfilename('fullpath'));
if isdeployed,root=fullfile(ctfroot,'ND2_Viewer');end
html=fileread(fullfile(root,'wv_welcome.html'),'Encoding','UTF-8');
% uihtml receives an in-memory document with no relative asset directory.
fid=fopen(fullfile(root,'silva_lab.png'),'rb');
if fid<0,error('WV:MissingLogo','Restore silva_lab.png in the ND2_Viewer folder.');end
closeLogo=onCleanup(@()fclose(fid));
logo=matlab.net.base64encode(fread(fid,Inf,'*uint8'));
clear closeLogo
html=strrep(html,'{{logo}}',logo);
for field={'version','developer','year'}
    html=strrep(html,['{{' field{1} '}}'],app.(field{1}));
end
view=uihtml(grid,'Tag','wvWelcome','DataChangedFcn',@handleAction);
view.HTMLSource=html;
window.Visible='on';
uiwait(window);
% Callback handles may keep the shared workspace alive after return.
closeWelcome(window);

    function handleAction(src,~)
        message=src.Data;
        if ~isstruct(message) || ~isfield(message,'action'),return;end
        action=char(message.action);
        switch action
            case 'ready'
                window.UserData='ready';
            case {'ap','calcium'}
                mode=action;
                uiresume(window);
            case 'open'
                [name,folder]=uigetfile({'*.mat','Waveform Viewer projects and sessions (*.mat)'}, ...
                    'Open a trusted Waveform Viewer project');
                if isequal(name,0) || ~isvalid(window),return;end
                window.Pointer='watch';
                try
                    viewer=ND2_Viewer(folder,'AnalysisMode','auto','SessionFile',fullfile(folder,name));
                    uiresume(window);
                catch err
                    if isvalid(window)
                        window.Pointer='arrow';
                        uialert(window,err.message,'Could not open project','Interpreter','none');
                    end
                end
            case {'User Guide','How to Cite','About','License'}
                wv_help(action);
            case 'cancel'
                dismiss();
        end
    end

    function dismiss(varargin)
        uiresume(window);
    end
end

function closeWelcome(window)
if isvalid(window),delete(window);end
end
