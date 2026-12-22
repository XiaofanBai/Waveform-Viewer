function [status,reviewed] = wv_ca_onset_status(r)
%WV_CA_ONSET_STATUS Only explicit confirmation releases a reviewed UPD value.
% A review belongs to the original detected beats, independent of retention.
n=height(r.perBeat);
status=repmat("Pending",n,1);
reviewed=nan(n,1);
if ~all(ismember({'OnsetIndex','PeakIndex','Upstroke_ms'},r.perBeat.Properties.VariableNames))
    status(:)="Unavailable";
    return
end
b=r.perBeat;
if isfield(r,'caOnsetReview')
    a=r.caOnsetReview;
    if isstruct(a) && isscalar(a) && all(isfield(a,{'onset','peak','upd','status'})) && ...
            isequaln(a.onset,b.OnsetIndex) && isequaln(a.peak,b.PeakIndex) && ...
            isequaln(a.upd,b.Upstroke_ms) && numel(a.status)==n
        recorded=string(a.status(:));
        use=ismember(recorded,["Confirmed","Flagged"]);
        status(use)=recorded(use);
    end
end
valid=isfinite(b.Upstroke_ms) & b.Upstroke_ms>0 & isfinite(b.OnsetIndex) & ...
    isfinite(b.PeakIndex) & b.OnsetIndex>=1 & b.OnsetIndex<b.PeakIndex & ...
    b.PeakIndex<=numel(r.time) & b.OnsetIndex==fix(b.OnsetIndex) & b.PeakIndex==fix(b.PeakIndex);
status(~valid)="Unavailable";
ok=status=="Confirmed";
reviewed(ok)=b.Upstroke_ms(ok);
end
