function f=wv_ca_inspect(r)
% Read-only review of the original detected cycles, including excluded beats.
b=r.perBeat;
n=height(b);
if n==0 || ~ismember('TauStatus',b.Properties.VariableNames)
    f=warndlg('No Ca kinetics available. Process a Ca recording first.','Ca kinetics');
    return
end
i=1;
navy=[.11 .20 .33];blue=[.10 .35 .69];teal=[.00 .53 .48];orange=[.82 .33 .05];
screen=get(groot,'ScreenSize');
f=figure('Name','Waveform Viewer  |  Experimental Ca kinetics','NumberTitle','off', ...
    'MenuBar','none','ToolBar','none','Color','white','Tag','wvCaKinetics', ...
    'Units','pixels','Position',[20 20 min(940,screen(3)-50) min(620,screen(4)-105)],'Visible','off');
movegui(f,'center');
head=label([.045 .911 .91 .066],13,'bold');
numbers=label([.045 .85 .92 .054],10,'normal');
ax=axes('Parent',f,'Position',[.10 .32 .85 .46],'FontSize',10);
info=label([.045 .125 .92 .083],10,'normal');
prev=uicontrol(f,'Style','pushbutton','Units','normalized','Position',[.045 .035 .16 .065], ...
    'String','Previous','Tag','ckPrevious','Callback',@(~,~)step(-1));
next=uicontrol(f,'Style','pushbutton','Units','normalized','Position',[.22 .035 .16 .065], ...
    'String','Next','Tag','ckNext','BackgroundColor',blue,'ForegroundColor','white','Callback',@(~,~)step(1));
note=label([.41 .025 .56 .074],9,'normal');
note.String='All detected beats. Review flags before interpretation. This view does not change selection or UPD decisions.';
step(0);
f.Visible='on';

    function h=label(pos,sz,weight)
        h=uicontrol(f,'Style','text','Units','normalized','Position',pos,'BackgroundColor','white', ...
            'HorizontalAlignment','left','FontSize',sz,'FontWeight',weight,'ForegroundColor',navy);
    end

    function step(delta)
        i=max(1,min(n,i+delta));
        prev.Enable='on';next.Enable='on';
        if i==1,prev.Enable='off';end
        if i==n,next.Enable='off';end
        head.String=sprintf('Beat %d of %d    |    %s',i,n,r.baseName);
        a=b(i,:);
        numbers.String=strrep(sprintf(['CaTD30 / 50 / 75    %.1f / %.1f / %.1f ms      ' ...
            'Rise 10-90%%    %.1f ms      Tau    %.1f ms'],a{1,wv_ca_metrics()}),'NaN','--');
        info.String={char("Crossings   |   "+a.KineticsQC);strrep(sprintf( ...
            'Decay fit   |   %s     R² %.4f     Normalized RMSE %.4f     Samples %.0f', ...
            a.TauStatus,a.TauR2,a.TauNRMSE,a.TauSamples),'NaN','--')};
        info.ForegroundColor=navy;
        if a.KineticsQC~="OK" || a.TauStatus~="OK",info.ForegroundColor=orange;end
        legend(ax,'off');cla(ax);hold(ax,'on')
        if i>=numel(r.minimumIndices),title(ax,'Missing troughs');return;end
        idx=r.minimumIndices(i):r.minimumIndices(i+1);
        y=r.corrected(idx);
        [hi,p]=max(y);
        if hi<=min(y) || numel(y)<3,title(ax,'Invalid segment');return;end
        title(ax,'');y=(y-min(y))/(hi-min(y));
        t=r.time(idx);
        ms=@(x)1000*(x-t(p));
        plot(ax,ms(t),y,'-','LineWidth',1.7,'Color',blue,'DisplayName','Corrected Ca');
        plot(ax,ms([a.CaOnset5_s a.Rise10_s a.Rise90_s]),[.05 .10 .90],'o', ...
            'MarkerFaceColor',teal,'Color',teal,'DisplayName','Rise 5 / 10 / 90%');
        plot(ax,ms(a.CaOnset5_s)+[a.CaTD30_ms a.CaTD50_ms a.CaTD75_ms],[.7 .5 .25], ...
            's','MarkerFaceColor',navy,'Color',navy,'DisplayName','CaTD 30 / 50 / 75');
        if isfinite(a.Tau_ms)
            fit=linspace(a.TauStart_s,a.TauEnd_s,200);
            values=a.TauOffsetFraction+a.TauScaleFraction*exp(-1000*(fit-a.TauStart_s)/a.Tau_ms);
            plot(ax,ms(fit),values,'--','LineWidth',2.3,'Color',orange,'DisplayName','Tau fit');
        end
        grid(ax,'on');box(ax,'off');ylim(ax,[-.045 1.08]);xlim(ax,ms(t([1 end])));
        xlabel(ax,'Time relative to local peak (ms)');ylabel(ax,'Fraction of local range');
        legend(ax,'Location','northoutside','Orientation','horizontal','FontSize',9,'Box','off');
        hold(ax,'off')
    end
end
