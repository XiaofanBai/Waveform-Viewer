function handle = nd2_draw_roi_outline(ax, roiMask, lineWidth)
%ND2_DRAW_ROI_OUTLINE Draw full-field and partial ROI boundaries safely.

arguments
    ax (1, 1) matlab.graphics.axis.Axes
    roiMask
    lineWidth (1, 1) double {mustBePositive} = 2.0
end

roiMask = logical(roiMask);
handle = gobjects(0);
if isempty(roiMask) || ~any(roiMask(:))
    return
end
color = [0.10 0.90 0.38];
if all(roiMask(:))
    handle = rectangle(ax, 'Position', ...
        [0.5 0.5 size(roiMask, 2) size(roiMask, 1)], ...
        'EdgeColor', color, 'LineWidth', lineWidth, ...
        'Tag', 'roiOutline');
else
    [~, handle] = contour(ax, roiMask, [0.5 0.5], ...
        'Color', color, 'LineWidth', lineWidth, ...
        'Tag', 'roiOutline');
end
end
