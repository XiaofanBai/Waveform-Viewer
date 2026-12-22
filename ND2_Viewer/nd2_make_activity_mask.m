function [mask,diagnostics] = nd2_make_activity_mask(frameMean, frameStd, fraction)
%ND2_MAKE_ACTIVITY_MASK Build a finite-pixel automatic activity ROI.

arguments
    frameMean double
    frameStd double
    fraction (1, 1) double {mustBeGreaterThan(fraction, 0), ...
        mustBeLessThanOrEqual(fraction, 1)}
end

if ~isequal(size(frameMean), size(frameStd)) || isempty(frameMean)
    error('APND2:BadROIMaps', ...
        'Automatic ROI mean and variability maps must have the same nonempty size.');
end
denominator = sqrt(max(frameMean, 1));
score = frameStd ./ denominator;
score = conv2(score, ones(3) / 9, 'same');

lowIntensity = localPercentile(frameMean(:), 12);
highIntensity = localPercentile(frameMean(:), 99.8);
valid = isfinite(score) & frameMean > lowIntensity & frameMean < highIntensity;
diagnostics.intensityFallback=nnz(valid)<20;
if diagnostics.intensityFallback
    valid = isfinite(score);
end
if ~any(valid(:))
    error('APND2:NoValidROIPixels', ...
        ['Automatic ROI could not find any finite image pixels. ' ...
        'Check the ND2 series/channel/Z selection or use Entire field.']);
end
diagnostics.validPixels=nnz(valid);
diagnostics.targetFraction=fraction;
diagnostics.rankFallback=false;
threshold = localPercentile(score(valid), 100 * (1 - fraction));
mask = valid & score >= threshold;

% Remove isolated one-pixel selections without Image Processing Toolbox.
neighbours = conv2(double(mask), ones(3), 'same');
mask = mask & neighbours >= 3;
if nnz(mask) < max(20, round(0.005 * numel(mask)))
    diagnostics.rankFallback=true;
    validIndices = find(valid & isfinite(score));
    [~, ranked] = sort(score(validIndices), 'descend');
    keepCount = min(numel(validIndices), ...
        max(1, max(20, round(fraction * numel(score)))));
    keep = validIndices(ranked(1:keepCount));
    mask = false(size(score));
    mask(keep) = true;
end
if nargout>1
    diagnostics.validFraction=nnz(mask)/diagnostics.validPixels;
    diagnostics.componentCount=NaN;
    diagnostics.largestShare=NaN;
    if exist('bwconncomp','file')==2 && license('test','image_toolbox')
        cc=bwconncomp(mask,8);
        diagnostics.componentCount=cc.NumObjects;
        diagnostics.largestShare=max(cellfun(@numel,cc.PixelIdxList))/nnz(mask);
    end
end
end

function value = localPercentile(values, percentage)
values = sort(double(values(isfinite(values))));
if isempty(values)
    value = NaN;
    return
end
position = 1 + (numel(values) - 1) * percentage / 100;
lo = floor(position);
hi = ceil(position);
if lo == hi
    value = values(lo);
else
    value = values(lo) + (position - lo) * (values(hi) - values(lo));
end
end
