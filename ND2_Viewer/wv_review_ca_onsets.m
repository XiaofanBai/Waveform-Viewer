function [r,saved]=wv_review_ca_onsets(r)
%WV_REVIEW_CA_ONSETS Inspect every original transient without editing the trace.
saved=false;
status=wv_ca_onset_status(r);
crossings=wv_ca_crossings(r);
n=numel(status);
b=r.perBeat;
if n==0 || ~any(status~="Unavailable")
    warndlg('No usable Ca onset markers in this recording.','Ca onset review');
    return
end
i=find(status=="Pending",1);
if isempty(i),i=1;end
screen=get(groot,'ScreenSize');
f=figure('Name','Review Ca onsets','Tag','wvCaReview','NumberTitle','off', ...
    'WindowStyle','modal','MenuBar','none','ToolBar','none','Color','white', ...
    'Position',[20 20 min(860,screen(3)-40) min(530,screen(4)-95)],'Visible','off');
guard=onCleanup(@()closeIfOpen(f));
movegui(f,'center');
head=uicontrol(f,'Style','text','Units','normalized','Position',[.04 .91 .92 .065], ...
    'FontSize',11,'FontWeight','bold','BackgroundColor','white','HorizontalAlignment','left');
ax=axes('Parent',f,'Position',[.105 .34 .85 .51]);
uicontrol(f,'Style','text','Units','normalized','Position',[.04 .115 .92 .11], ...
    'BackgroundColor','white','FontSize',10,'HorizontalAlignment','left', ...
    'String',{'Confirm only if the diamond marks the start of the sustained rise to the peak.'; ...
    'Flag baseline noise, a separate earlier deflection or an ambiguous rise. These decisions do not filter beats.'});
labels={'Previous','Next','Confirm','Flag','Reset','Cancel','Save review'};
for j=1:numel(labels)
    button=uicontrol(f,'Style','pushbutton','Units','normalized','String',labels{j}, ...
        'Position',[.025+(j-1)*.137 .035 .127 .072],'Callback',@(~,~)act(j));
    if j==7,set(button,'BackgroundColor',[.12 .35 .62],'ForegroundColor','white');end
end
render();
f.Visible='on';
uiwait(f);
if saved
    r.caOnsetReview=struct('onset',b.OnsetIndex,'peak',b.PeakIndex,'upd',b.Upstroke_ms, ...
        'status',status,'savedUTC',char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm:ss')));
end

    function act(whichButton)
        switch whichButton
            case 1,i=max(1,i-1);
            case 2,i=min(n,i+1);
            case {3,4,5}
                if status(i)=="Unavailable",return;end
                choices=["Confirmed","Flagged","Pending"];
                status(i)=choices(whichButton-2);
                if whichButton~=5,i=min(n,i+1);end
            case 6,uiresume(f);return
            case 7,saved=true;uiresume(f);return
        end
        render();
    end

    function render()
        head.String=sprintf('%s  |  Beat %d of %d  |  %s  |  %d pending', ...
            r.baseName,i,n,status(i),nnz(status=="Pending"));
        cla(ax);
        if status(i)=="Unavailable"
            title(ax,'Marker unavailable for this beat');return
        end
        p=b.PeakIndex(i);o=b.OnsetIndex(i);
        left=o;
        if isfield(r,'minimumIndices') && numel(r.minimumIndices)>=i
            left=min(o,r.minimumIndices(i));
        end
        pad=max(3,round(.08*r.frameRate_Hz));
        k=max(1,left-pad):min(numel(r.time),p+pad);
        t=1000*(r.time-r.time(p));
        hold(ax,'on');
        plot(ax,t(k),r.corrected(k),'.-','Color',[.09 .35 .7],'LineWidth',1.2);
        plot(ax,t(o),r.corrected(o),'d','MarkerSize',9,'MarkerFaceColor',[0 .72 .55],'Color','k');
        plot(ax,0,r.corrected(p),'o','MarkerFaceColor',[.9 .3 .15],'Color','k');
        hold(ax,'off');axis(ax,'tight');grid(ax,'on');
        label=sprintf('Onset to peak (UPD)  %.2f ms',b.Upstroke_ms(i));
        if i<=numel(crossings) && crossings(i)==0
            label=[label '  |  No bracketed onset crossing'];
        elseif i<=numel(crossings) && crossings(i)>1
            label=[label '  |  Multiple onset crossings'];
        end
        title(ax,label);
        xlabel(ax,'Time relative to peak (ms)');ylabel(ax,'Corrected fluorescence');
    end
end

function closeIfOpen(f)
if isgraphics(f),delete(f);end
end
