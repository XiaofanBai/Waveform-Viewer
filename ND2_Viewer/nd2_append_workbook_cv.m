function [headers, keptRows, removedRows] = nd2_append_workbook_cv(headers, keptRows, removedRows)
% Use the mean and standard deviation already written for each recording.
stdColumns = find(endsWith(headers, '_std'));
metricNames = erase(headers(stdColumns), '_std');
[hasMean, meanColumns] = ismember(metricNames, headers);
stdColumns = stdColumns(hasMean);
meanColumns = meanColumns(hasMean);
% Keep the two review fields last, including on the removed-traces table.
insertAt = find(strcmp(headers,'Noise-to-Signal Ratio'),1);
if isempty(insertAt), insertAt = numel(headers)+1; end
headers = [headers(1:insertAt-1) strcat(metricNames(hasMean), '_CV') headers(insertAt:end)];
keptRows = appendRatios(keptRows, meanColumns, stdColumns, insertAt);
removedRows = appendRatios(removedRows, meanColumns, stdColumns, insertAt);
end

function rows = appendRatios(rows, meanColumns, stdColumns, insertAt)
if isempty(rows)
    rows = cell(0, size(rows,2) + numel(meanColumns));
    return
end
means = cell2mat(rows(:,meanColumns));
deviations = cell2mat(rows(:,stdColumns));
valid = isfinite(means) & means ~= 0 & isfinite(deviations);
ratios = nan(size(means));
ratios(valid) = deviations(valid) ./ means(valid);
ratios(~isfinite(ratios)) = NaN;
rows = [rows(:,1:insertAt-1) num2cell(ratios) rows(:,insertAt:end)];
end
