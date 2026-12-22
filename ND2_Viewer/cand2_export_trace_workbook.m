function filePath = cand2_export_trace_workbook(results, filePath)
%CAND2_EXPORT_TRACE_WORKBOOK Export legacy-format Compiled CAL Data.

arguments
    results (1, :) cell
    filePath (1, 1) string
end
if ismissing(filePath) || ~endsWith(filePath,'.xlsx','IgnoreCase',true)
    error('WV:InvalidWorkbookPath','Choose an .xlsx file for the workbook.');
end
if isempty(fileparts(char(filePath))),filePath=fullfile(pwd,filePath);end
results = results(~cellfun(@isempty, results));
if isempty(results)
    error('CAND2:NoResults', 'There are no Ca-transient results to export.');
end

headers = {'Row', 'Ca_Amp', 'Ca_Amp_std', 'Decay30', 'Decay30_std', ...
    'Decay50', 'Decay50_std', 'Decay75', 'Decay75_std', 'UPD', ...
    'UPD_std', 'BPM', 'TotalWidth', 'TotalWidth_std', 'AUC', 'AUC_std', ...
    'delF_f0', 'f0', 'DCADT', 'DCADT_std', 'PeakTime', 'PeakTime_std', ...
    'Noise-to-Signal Ratio', 'Exclusion reason'};
keys=wv_ca_metrics();
extraHeaders=reshape([keys;strcat(keys,'_std');strcat(keys,'_N')],1,[]);
headers=[headers(1:end-2) extraHeaders {'KineticsReview_N'} headers(end-1:end)];
details=cell(numel(results),1);

keptRows = cell(0, numel(headers));
removedRows = cell(0, numel(headers));
for resultIndex = 1:numel(results)
    [row, isKept, used] = resultRow(results{resultIndex}, numel(headers), keys);
    row{end-1}=wv_noise_ratio(results{resultIndex},row{2});
    r=results{resultIndex};
    if ismember('TauStatus',r.perBeat.Properties.VariableNames) && ~isempty(r.perBeat)
        names=[{'Beat','PeakTime_s'} keys {'CaOnset5_s','Rise10_s','Rise90_s','KineticsQC', ...
            'TauStatus','TauR2','TauNRMSE','TauSamples','TauStart_s','TauEnd_s','TauOffsetFraction','TauScaleFraction'}];
        b=r.perBeat(:,names);
        details{resultIndex}=addvars(b,repmat(string(row{1}),height(b),1),repmat(isKept,height(b),1), ...
            used,'Before',1,'NewVariableNames',{'Recording','KeptRecording','UsedInRow'});
    end
    if isKept
        keptRows(end+1, :) = row; %#ok<AGROW>
    else
        removedRows(end+1, :) = row; %#ok<AGROW>
    end
end

[headers, keptRows, removedRows] = nd2_append_workbook_cv(headers, keptRows, removedRows);
reasonColumnIndex = numel(headers);
keptCount = size(keptRows, 1);
removedCount = size(removedRows, 1);
removedSectionRow = keptCount + 4;
removedHeaderRow = removedSectionRow + 1;
lastRow = removedHeaderRow + removedCount;
content = cell(lastRow, numel(headers));
content{1, 1} = sprintf('KEPT TRACES (%d ND2 files)', keptCount);
content(2, :) = headers;
if keptCount > 0
    content(3:2+keptCount, :) = keptRows;
end
content{removedSectionRow, 1} = ...
    sprintf('REMOVED TRACES (%d ND2 files)', removedCount);
content(removedHeaderRow, :) = headers;
if removedCount > 0
    content(removedHeaderRow+1:lastRow, :) = removedRows;
end

parentDirectory = fileparts(filePath);
if ~isfolder(parentDirectory)
    mkdir(parentDirectory);
end
writecell(content, filePath, 'Sheet', 'Sheet1', 'WriteMode', 'overwritesheet');
normalizationNotes=cell(numel(results)+2,3);
normalizationNotes(1,:)={'Recording','Full trace normalized','Scale (RFU)'};
normalizationNotes(2,:)={'Ca_Amp, f0, AUC and DCADT use normalized units when enabled.',[],[]};
for resultIndex=1:numel(results)
    current=results{resultIndex};
    enabled=isfield(current,'traceNormalizationEnabled') && ...
        logical(current.traceNormalizationEnabled);
    normalizationNotes(resultIndex+2,:)={referenceRowName(current),enabled,1};
    if enabled
        normalizationNotes{resultIndex+2,3}=current.traceNormalizationScaleRFU;
    end
end
normalizationNotes{end+1,1}='Noise-to-Signal Ratio';
normalizationNotes{end,2}=['Sample SD of raw minus smoothed fluorescence over the processed trace, ' ...
    'divided by the reported mean amplitude. Unitless. Blank if unavailable.'];
writecell(normalizationNotes,filePath,'Sheet','Analysis metadata','Range','A1');
fields={
    'Field','Units','Definition'
    'Experimental CK1','ms','Exploratory only. Review crossings and fit quality in Ca kinetics. No filter is applied to the original beats.'
    'CaTD30_ms / CaTD50_ms / CaTD75_ms','ms','Last 5% rise to first 70%, 50% or 25% remaining after peak. Linear interpolation.'
    'Rise10_90_ms','ms','Last 90% rise minus preceding 10% rise. Linear interpolation.'
    'Tau_ms','ms','Free-offset single exponential, sampled 90% to 10% decay. At least 8 samples and R2 >= 0.90.'
    'TauNRMSE / TauR2','ratio','RMSE divided by local amplitude and coefficient of determination on the fit interval.'
    'KineticsReview_N','beats','Number of source beats in this row with a crossing or tau warning. Inspect the Ca kinetics sheet.'
    'UsedInRow / _N','flag / beats','Source beats used in the corresponding kept or removed row. N counts finite values per endpoint.'
    'UPD / Upstroke_ms','ms','Measurement onset to peak. Review Ca onsets before interpreting UPD.'
    'TotalWidth / TotalWidth_frames','frames','Trough through next trough, including both endpoints.'
    'TotalWidth_ms','ms','Elapsed trough interval. Multiply the inclusive count minus one by the median frame interval in ms.'
    'AUC / AUC_RFU_s','RFU s or normalized units s','Corrected signal integrated by trapezoids from measurement onset through Decay75.'
    'PeakTime / PeakTime_ms','ms','Duration above 80% of the local range, using discrete samples.'
    'PeakTime_s','s','Peak coordinate on the uniform Ca analysis clock.'
    'Ca_Amp / f0','RFU or normalized units','See Analysis metadata for the full-trace normalization setting.'
    'DCADT','RFU/s or normalized units/s','Maximum rate of rise.'
    'Decay30 / Decay50 / Decay75','ms','Peak to 70%, 50% or 25% remaining.'
    'delF_f0','ratio','Amplitude divided by the fitted reference fluorescence.'
    '_std','Same units as source','Standard deviation. CV is a unitless ratio.'
    };
writecell(fields,filePath,'Sheet','Field definitions','Range','A1');
details=details(~cellfun(@isempty,details));
if ~isempty(details)
    writetable(vertcat(details{:}),filePath,'Sheet','Ca kinetics','WriteMode','overwritesheet');
end
formatWorkbook(filePath, numel(headers), reasonColumnIndex, keptCount, removedCount);
end

function [row, isKept, used] = resultRow(result, columnCount, keys)
used=false(height(result.perBeat),1);
nCycles = size(result.beatMatrix, 2);
validCycles = false(1, nCycles);
if nCycles > 0
    validCycles = all(isfinite(result.beatMatrix), 1);
end
selectedMask = validCycles;
if isfield(result, 'selectedBeatMask') && ...
        numel(result.selectedBeatMask) == nCycles
    selectedMask = validCycles & logical(result.selectedBeatMask(:)');
end
groupIncluded = logical(fieldOrDefault(result, 'groupIncluded', true));
isKept = groupIncluded && any(selectedMask);
if isKept
    analysisMask = selectedMask;
else
    analysisMask = validCycles;
end

row = cell(1, columnCount);
row(:) = {NaN};
row{columnCount} = '';
if ~isKept
    row{columnCount} = nd2_workbook_exclusion_reason(result,validCycles);
end
row{1} = referenceRowName(result);
row{12} = summaryValue(result, 'beatRate_bpm');
f0 = fieldOrDefault(result, 'f0_RFU', summaryValue(result, 'f0_RFU'));
row{18} = f0;
% Each kinetics metric has a mean, SD and count before the three trailing fields.
kineticsStart = columnCount - 2 - 3*numel(keys);
if ~any(analysisMask)
    row(kineticsStart+2:3:columnCount-3)={0};
    row{columnCount-2}=0;
    row{17} = summaryValue(result, 'deltaF_F0');
    return
end

sourceBeatIndices = sourceBeatMap(result, nCycles);
rows=sourceBeatIndices(analysisMask);
used(rows(isfinite(rows) & rows>=1 & rows<=numel(used)))=true;
if ismember('TauStatus',result.perBeat.Properties.VariableNames)
    row{columnCount-2}=nnz(used & (result.perBeat.KineticsQC~="OK" | result.perBeat.TauStatus~="OK"));
end
for j=1:numel(keys)
    values=mappedPerBeat(result,keys{j},sourceBeatIndices,analysisMask);
    col=kineticsStart+3*(j-1);
    [row{col},row{col+1}]=meanStd(values);
    row{col+2}=nnz(isfinite(values));
    if row{col+2}<2,row{col+1}=NaN;end
end
amplitude = mappedPerBeat(result, 'CaAmplitude_RFU', ...
    sourceBeatIndices, analysisMask);
decay30 = mappedPerBeat(result, 'Decay30_ms', sourceBeatIndices, analysisMask);
decay50 = mappedPerBeat(result, 'Decay50_ms', sourceBeatIndices, analysisMask);
decay75 = mappedPerBeat(result, 'Decay75_ms', sourceBeatIndices, analysisMask);
upstroke = mappedPerBeat(result, 'Upstroke_ms', sourceBeatIndices, analysisMask);
totalWidth = mappedPerBeat(result, 'TotalWidth_frames', ...
    sourceBeatIndices, analysisMask);
auc = mappedPerBeat(result, 'AUC_RFU_s', sourceBeatIndices, analysisMask);
dCaDt = mappedPerBeat(result, 'Max_dCadt_RFU_per_s', ...
    sourceBeatIndices, analysisMask);
peakTime = mappedPerBeat(result, 'PeakTime_ms', sourceBeatIndices, analysisMask);

normalizeFullTrace=isfield(result,'traceNormalizationEnabled') && ...
    logical(result.traceNormalizationEnabled);
if normalizeFullTrace
    [row{2}, row{3}] = meanStd(amplitude);
else
    [row{2}, row{3}] = roundedMeanStd(amplitude);
end
[row{4}, row{5}] = roundedMeanStd(decay30);
[row{6}, row{7}] = roundedMeanStd(decay50);
[row{8}, row{9}] = roundedMeanStd(decay75);
[row{10}, row{11}] = roundedMeanStd(upstroke);
[row{13}, row{14}] = roundedMeanStd(totalWidth);
if normalizeFullTrace
    [row{15}, row{16}] = meanStd(auc);
else
    [row{15}, row{16}] = roundedMeanStd(auc);
end
if isfinite(row{2}) && isfinite(f0) && f0 ~= 0
    row{17} = row{2} / f0;
else
    row{17} = summaryValue(result, 'deltaF_F0');
end
[row{19}, row{20}] = meanStd(dCaDt);
[row{21}, row{22}] = roundedMeanStd(peakTime);
end

function name = referenceRowName(result)
name = char(string(result.baseName));
suffix = '_amp5';
if isfield(result, 'alignmentMethod') && ~isempty(result.alignmentMethod)
    suffix = ['_' char(string(result.alignmentMethod))];
end
if ~endsWith(name, suffix, 'IgnoreCase', true)
    name = [name suffix];
end
end

function sourceBeatIndices = sourceBeatMap(result, nCycles)
sourceBeatIndices = (1:nCycles)';
if isfield(result, 'alignmentBeatIndices') && ...
        numel(result.alignmentBeatIndices) == nCycles
    sourceBeatIndices = round(result.alignmentBeatIndices(:));
elseif isfield(result, 'perBeat') && height(result.perBeat) < nCycles
    sourceBeatIndices(height(result.perBeat)+1:end) = NaN;
end
end

function values = mappedPerBeat(result, variableName, sourceBeatIndices, cycleMask)
selectedIndices = sourceBeatIndices(cycleMask);
values = nan(numel(selectedIndices), 1);
if ~isfield(result, 'perBeat') || ~istable(result.perBeat) || ...
        ~ismember(variableName, result.perBeat.Properties.VariableNames)
    return
end
for index = 1:numel(selectedIndices)
    beatIndex = selectedIndices(index);
    if isfinite(beatIndex) && beatIndex >= 1 && ...
            beatIndex <= height(result.perBeat)
        values(index) = result.perBeat.(variableName)(round(beatIndex));
    end
end
end

function [average, deviation] = roundedMeanStd(values)
[average, deviation] = meanStd(values);
if isfinite(average), average = round(average); end
if isfinite(deviation), deviation = round(deviation); end
end

function [average, deviation] = meanStd(values)
values = values(isfinite(values));
if isempty(values)
    average = NaN;
    deviation = NaN;
else
    average = mean(values);
    deviation = std(values, 0);
end
end

function value = summaryValue(result, fieldName)
value = NaN;
if isfield(result, 'summary') && isfield(result.summary, fieldName)
    value = result.summary.(fieldName);
end
end

function value = fieldOrDefault(result, fieldName, defaultValue)
value = defaultValue;
if isfield(result, fieldName) && ~isempty(result.(fieldName))
    value = result.(fieldName);
end
end

function formatWorkbook(filePath, columnCount, reasonColumnIndex, keptCount, removedCount)
excel = [];
workbook = [];
try
    excel = actxserver('Excel.Application');
    excel.Visible = false;
    excel.DisplayAlerts = false;
    workbook = excel.Workbooks.Open(char(filePath));
    worksheet = workbook.Worksheets.Item('Sheet1');
    lastColumn = excelColumnName(columnCount);
    removedSectionRow = keptCount + 4;
    removedHeaderRow = removedSectionRow + 1;
    lastRow = removedHeaderRow + removedCount;
    keptSection = worksheet.Range(sprintf('A1:%s1', lastColumn));
    keptSection.Merge();
    keptSection.HorizontalAlignment = -4108;
    keptSection.Font.Bold = true;
    keptSection.Interior.Color = rgbToExcel([198 239 206]);
    removedSection = worksheet.Range(sprintf('A%d:%s%d', ...
        removedSectionRow, lastColumn, removedSectionRow));
    removedSection.Merge();
    removedSection.HorizontalAlignment = -4108;
    removedSection.Font.Bold = true;
    removedSection.Font.Color = rgbToExcel([156 0 6]);
    removedSection.Interior.Color = rgbToExcel([255 199 206]);
    styleHeader(worksheet.Range(sprintf('A2:%s2', lastColumn)));
    styleHeader(worksheet.Range(sprintf('A%d:%s%d', ...
        removedHeaderRow, lastColumn, removedHeaderRow)));
    usedRange = worksheet.Range(sprintf('A1:%s%d', lastColumn, lastRow));
    usedRange.Font.Name = 'Calibri';
    usedRange.Font.Size = 10;
    usedRange.VerticalAlignment = -4108;
    usedRange.Columns.AutoFit();
    worksheet.Columns.Item(1).ColumnWidth = 36;
    worksheet.Columns.Item(reasonColumnIndex-1).ColumnWidth = 26;
    noiseColumn=excelColumnName(reasonColumnIndex-1);
    worksheet.Range(sprintf('%s3:%s%d',noiseColumn,noiseColumn,lastRow)).NumberFormat='0.000000';
    worksheet.Columns.Item(reasonColumnIndex).ColumnWidth = 72;
    reasonColumn = excelColumnName(reasonColumnIndex);
    if removedCount>0
        reasons = worksheet.Range(sprintf('%s%d:%s%d', ...
            reasonColumn,removedHeaderRow+1,reasonColumn,lastRow));
        reasons.WrapText = true;
        reasons.Rows.AutoFit();
    end
    workbook.Save();
    workbook.Close(false);
    workbook = [];
    excel.Quit();
catch
    try
        if ~isempty(workbook), workbook.Close(false); end
    catch
    end
    try
        if ~isempty(excel), excel.Quit(); end
    catch
    end
end
end

function styleHeader(range)
range.Font.Bold = true;
range.Font.Color = rgbToExcel([255 255 255]);
range.Interior.Color = rgbToExcel([31 78 121]);
range.HorizontalAlignment = -4108;
end

function value = rgbToExcel(rgb)
value = double(rgb(1)) + 256 * double(rgb(2)) + 65536 * double(rgb(3));
end

function name = excelColumnName(index)
name = '';
while index > 0
    remainder = mod(index - 1, 26);
    name = [char(65 + remainder) name]; %#ok<AGROW>
    index = floor((index - 1) / 26);
end
end
