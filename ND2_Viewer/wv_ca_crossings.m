function counts=wv_ca_crossings(r)
%WV_CA_CROSSINGS Count bracketed rising onset crossings for manual review.
% Preserve the measured nearest sample, even when no crossing exists.
counts=nan(numel(r.peakIndices),1);
fraction=.05;
if isfield(r,'preFraction'),fraction=r.preFraction;end
if ~isfield(r,'minimumIndices'),return;end
for k=1:min(numel(counts),numel(r.minimumIndices)-1)
    left=r.minimumIndices(k);right=r.minimumIndices(k+1);pk=r.peakIndices(k);
    if ~all(isfinite([left pk right]))||left<1||pk<=left||pk>=right||right>numel(r.corrected),continue;end
    seg=r.corrected(left:right);
    level=min(seg)+fraction*(max(seg)-min(seg));
    rise=r.corrected(left:pk);
    counts(k)=nnz(rise(1:end-1)<=level & rise(2:end)>level);
end
end
