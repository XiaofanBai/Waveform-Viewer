function matrix = cand2_cycle_output_matrix(result)
%CAND2_CYCLE_OUTPUT_MATRIX Preserve normalized screening; restore RFU for output.
matrix = result.beatMatrix;
if cand2_output_info(result) ~= "rfu",return;end
required = {'beatMatrixUnnormalized','corrected','minimumIndices'};
if ~all(isfield(result,required)) || ...
        ~isequal(size(result.beatMatrixUnnormalized),size(matrix))
    error('CAND2:MissingRFUCycles', ...
        'This result lacks corrected Ca-cycle data. Reprocess it before choosing RFU output.');
end
n = size(matrix,2);
source = (1:n)';
if isfield(result,'alignmentBeatIndices'),source=result.alignmentBeatIndices(:);end
if numel(source)~=n || any(~isfinite(source) | source<1 | ...
        source~=round(source) | source+1>numel(result.minimumIndices))
    error('CAND2:MissingRFUCycles','The Ca cycle-to-recording map is incomplete.');
end
matrix = result.beatMatrixUnnormalized;
for k=1:n
    % The legacy unnormalized matrix also subtracts each cycle's minimum.
    % Add it back: output must be the backcor-corrected signal itself.
    segment=result.corrected(result.minimumIndices(source(k)): ...
        result.minimumIndices(source(k)+1));
    matrix(:,k)=matrix(:,k)+min(segment);
end
if isfield(result,'traceNormalizationEnabled') && result.traceNormalizationEnabled
    if ~isfield(result,'traceNormalizationScaleRFU') || ...
            ~isscalar(result.traceNormalizationScaleRFU) || ...
            ~isfinite(result.traceNormalizationScaleRFU) || result.traceNormalizationScaleRFU<=0
        error('CAND2:MissingRFUScale','The original RFU normalization scale is missing.');
    end
    matrix=matrix*result.traceNormalizationScaleRFU;
end
end
