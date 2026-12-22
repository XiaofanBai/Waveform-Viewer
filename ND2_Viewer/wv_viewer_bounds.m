function bounds=wv_viewer_bounds(monitors,pointer,insets)
%WV_VIEWER_BOUNDS Center the entire viewer on the launch monitor.
% Coordinates and [left bottom right top] insets use MATLAB logical pixels.
if nargin==0
    original=get(groot,'Units');
    restore=onCleanup(@()set(groot,'Units',original));
    set(groot,'Units','pixels');
    monitors=get(groot,'MonitorPositions');
    pointer=get(groot,'PointerLocation');
    clear restore
end
hit=find(all(pointer>=monitors(:,1:2) & pointer<monitors(:,1:2)+monitors(:,3:4),2),1);
if isempty(hit),hit=1;end
screen=monitors(hit,:);
if nargin==0,insets=desktopInsets(screen(3:4));end
origin=screen(1:2)+insets(1:2);
area=screen(3:4)-insets(1:2)-insets(3:4);
% Leave a visible margin, reduced on small displays to fit the controls.
margin=min(round(.03*area),max([6 6],floor((area-[880 670])/2)));
extent=min([1556 990],area-2*margin);
bounds=[origin+floor((area-extent)/2) extent];
end

function insets=desktopInsets(extent)
% Java may report physical pixels on high-DPI displays. Convert each axis.
insets=[0 0 0 0];
if ~usejava('awt'),return;end
try
    device=java.awt.MouseInfo.getPointerInfo().getDevice();
    config=device.getDefaultConfiguration();
    rect=config.getBounds();
    bar=java.awt.Toolkit.getDefaultToolkit().getScreenInsets(config);
    scale=extent./[double(rect.width) double(rect.height)];
    insets=round(double([bar.left bar.bottom bar.right bar.top]).*[scale scale]);
catch
    % Some window managers do not expose their taskbar or dock dimensions.
    % The outer margins still apply when only monitor bounds are available.
end
end
