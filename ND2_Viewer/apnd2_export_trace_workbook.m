function filePath = apnd2_export_trace_workbook(results, filePath, populationMode)
%APND2_EXPORT_TRACE_WORKBOOK Export one Compiled APD row per ND2 file.

arguments
    results (1, :) cell
    filePath (1, 1) string
    populationMode (1, 1) string = "selected"
end

populationMode = lower(strip(populationMode));
if ~ismember(populationMode, ["selected", "all_detected"])
    error('APND2:BadWorkbookPopulation', ...
        'Workbook population must be selected or all_detected.');
end

if ismissing(filePath) || ~endsWith(filePath,'.xlsx','IgnoreCase',true)
    error('WV:InvalidWorkbookPath','Choose an .xlsx file for the workbook.');
end
if isempty(fileparts(char(filePath))),filePath=fullfile(pwd,filePath);end
results = results(~cellfun(@isempty, results));
if isempty(results)
    error('APND2:NoResults', 'There are no ND2 traces to export.');
end

% Keep the uncorrected measurements in their original order.
headers = {'Row', 'Amp', 'Amp_std', 'APD30', 'APD30_std', 'APD50', ...
    'APD50_std', 'APD80', 'APD80_std', 'APD90', 'APD90_std', 'UPD', ...
    'UPD_std', 'TotalWidth', 'TotalWidth_std', 'BPM', 'delF_f0', 'f0', ...
    'DVDT', 'DVDT_std', 'PeakTime', 'PeakTime_std', ...
    'Noise-to-Signal Ratio', 'Exclusion reason'};

keptRows = cell(0, numel(headers));
removedRows = cell(0, numel(headers));
for resultIndex = 1:numel(results)
    [row, isKept] = resultRow(results{resultIndex}, numel(headers), ...
        populationMode);
    row{end-1}=wv_noise_ratio(results{resultIndex},row{2});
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
if populationMode == "all_detected"
    lastRow = keptCount + 2;
    content = cell(lastRow, numel(headers));
    content{1, 1} = sprintf([ ...
        'INITIAL ND2 PROCESSING (%d successfully processed files; ' ...
        'all valid detected cycles)'], keptCount);
    content(2, :) = headers;
    if keptCount > 0
        content(3:lastRow, :) = keptRows;
    end
else
    removedSectionRow = keptCount + 4;
    removedHeaderRow = removedSectionRow + 1;
    lastRow = removedHeaderRow + removedCount;
    content = cell(lastRow, numel(headers));
    content{1, 1} = sprintf('KEPT TRACES (%d ND2 files)', keptCount);
    content(2, :) = headers;
    if keptCount > 0
        content(3:2+keptCount, :) = keptRows;
    end
    content{removedSectionRow, 1} = sprintf( ...
        'REMOVED TRACES (%d ND2 files)', removedCount);
    content(removedHeaderRow, :) = headers;
    if removedCount > 0
        content(removedHeaderRow+1:lastRow, :) = removedRows;
    end
end

parentDirectory = fileparts(filePath);
if ~isfolder(parentDirectory)
    mkdir(parentDirectory);
end
writecell(content, filePath, 'Sheet', 'Sheet1', 'WriteMode', 'overwritesheet');
normalizationNotes=cell(numel(results)+2,6);
normalizationNotes(1,:)={'Recording','Full trace normalized','Scale (RFU)', ...
    'AP measurement recipe','TotalWidth units','Summary precision'};
normalizationNotes(2,:)={'Amp, f0 and DVDT use normalized units when enabled.',[],[], ...
    'Lab v1 uses max dV/dt activation and linear crossings.',[],[]};
for resultIndex=1:numel(results)
    current=results{resultIndex};
    enabled=isfield(current,'traceNormalizationEnabled') && ...
        logical(current.traceNormalizationEnabled);
    recipe=apnd2_measurement_recipe(current);
    units='frames';precision='legacy rounding';
    if recipe=="lab_v1_1_0",units='ms';precision='unrounded; sample SD requires >=2 finite values';end
    normalizationNotes(resultIndex+2,:)={referenceRowName(current),enabled,1,char(recipe),units,precision};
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
    'UPD / Upstroke_ms / Upstroke10_90_ms','ms','Lab v1 activation to peak. The legacy field name does not denote a 10-90% rise.'
    'TotalWidth','See Analysis metadata','Lab v1 uses elapsed ms between successive activations. Older recipes may use frames.'
    'PeakTime / PeakTime_ms','ms','Lab v1 duration above 80% of the local amplitude.'
    'PeakTime_s','s','Peak coordinate on the AP analysis clock.'
    'Amp / f0','RFU or normalized units','See Analysis metadata for the full-trace normalization setting.'
    'DVDT','RFU/s or normalized units/s','Maximum fluorescence rate of rise.'
    'APD30 / APD50 / APD80 / APD90','ms','Lab v1 activation to 70%, 50%, 20% or 10% remaining.'
    'delF_f0','ratio','Amplitude divided by the fitted reference fluorescence.'
    '_std','Same units as source','Standard deviation. CV is a unitless ratio.'
    };
writecell(fields,filePath,'Sheet','Field definitions','Range','A1');
formatWorkbook(filePath, numel(headers), reasonColumnIndex, keptCount, removedCount, ...
    populationMode,all(cellfun(@(r)apnd2_measurement_recipe(r)=="lab_v1_1_0",results)));
end

function [row, isKept] = resultRow(result, columnCount, populationMode)
isV1=apnd2_measurement_recipe(result)=="lab_v1_1_0";
nCycles = size(result.beatMatrix, 2);
validCycles = false(1, nCycles);
if nCycles > 0
    validCycles = all(isfinite(result.beatMatrix), 1);
end
if populationMode == "all_detected"
    % This is the frozen first-pass result: ignore every later whole-file
    % and manual cycle-screening decision and summarize every valid cycle.
    analysisMask = validCycles;
    isKept = true;
else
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
        % Whole-record exclusions still receive one auditable summary row.
        analysisMask = validCycles;
    end
end

row = cell(1, columnCount);
row(:) = {NaN};
row{columnCount} = '';
if ~isKept
    row{columnCount} = nd2_workbook_exclusion_reason(result,validCycles);
end
row{1} = referenceRowName(result);
row{16} = summaryValue(result, 'beatRate_bpm');

f0 = fieldOrDefault(result, 'f0_RFU', NaN);
if ~isfinite(f0)
    f0 = summaryValue(result, 'f0_RFU');
end
row{18} = f0;
if ~any(analysisMask)
    row{17} = summaryValue(result, 'amplitude_dFF_percent') / 100;
    return
end

sourceBeatIndices = sourceBeatMap(result, nCycles);
amplitude = mappedPerBeat(result, 'Amplitude_RFU', sourceBeatIndices, analysisMask);
apd30 = mappedPerBeat(result, 'APD30_ms', sourceBeatIndices, analysisMask);
apd50 = mappedPerBeat(result, 'APD50_ms', sourceBeatIndices, analysisMask);
apd80 = mappedPerBeat(result, 'APD80_ms', sourceBeatIndices, analysisMask);
apd90 = mappedPerBeat(result, 'APD90_ms', sourceBeatIndices, analysisMask);
upstroke = mappedPerBeat(result, 'Upstroke10_90_ms', sourceBeatIndices, analysisMask);
dVdt = mappedPerBeat(result, 'Max_dFdt_RFU_per_s', ...
    sourceBeatIndices, analysisMask);
if all(~isfinite(dVdt))
    dVdt = mappedPerBeat(result, 'Max_dFFdt_per_s', ...
        sourceBeatIndices, analysisMask);
    if isfinite(f0)
        dVdt = dVdt * f0;
    end
end
widthField='TotalWidth_frames';if isV1,widthField='TotalWidth_ms';end
totalWidth = mappedPerBeat(result, widthField, ...
    sourceBeatIndices, analysisMask);
peakTime = mappedPerBeat(result, 'PeakTime_ms', sourceBeatIndices, analysisMask);

calculateMeanStd=@roundedMeanStd;
if isV1,calculateMeanStd=@v1MeanStd;end
if isV1
    [row{2},row{3}]=calculateMeanStd(amplitude);
elseif isfield(result,'traceNormalizationEnabled') && ...
        result.traceNormalizationEnabled
    % Amplitude and its SD are in normalized units and must keep decimals.
    [row{2}, row{3}] = meanStd(amplitude);
else
    [row{2}, row{3}] = roundedMeanStd(amplitude);
end
[row{4}, row{5}] = calculateMeanStd(apd30);
[row{6}, row{7}] = calculateMeanStd(apd50);
[row{8}, row{9}] = calculateMeanStd(apd80);
[row{10}, row{11}] = calculateMeanStd(apd90);
[row{12}, row{13}] = calculateMeanStd(upstroke);
[row{14}, row{15}] = calculateMeanStd(totalWidth);
if isfinite(row{2}) && isfinite(f0) && f0 ~= 0
    row{17} = row{2} / f0;
else
    row{17} = summaryValue(result, 'amplitude_dFF_percent') / 100;
end
[row{19}, row{20}] = meanStd(dVdt);
if isV1,[row{19},row{20}]=v1MeanStd(dVdt);end
[row{21}, row{22}] = calculateMeanStd(peakTime);
end

function [average,deviation]=v1MeanStd(values)
values=values(isfinite(values));average=NaN;deviation=NaN;
if ~isempty(values),average=mean(values);end
if numel(values)>=2,deviation=std(values,0);end
end

function name = referenceRowName(result)
% Keep the original ND2 stem; method provenance has its own metadata fields.
name = char(string(result.baseName));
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
    if isfinite(beatIndex) && beatIndex >= 1 && beatIndex <= height(result.perBeat)
        values(index) = result.perBeat.(variableName)(round(beatIndex));
    end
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

function [average, deviation] = roundedMeanStd(values)
[average, deviation] = meanStd(values);
if isfinite(average)
    average = round(average);
end
if isfinite(deviation)
    deviation = round(deviation);
end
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

function formatWorkbook(filePath, columnCount, reasonColumnIndex, keptCount, removedCount, ...
        populationMode,preserveDecimals)
% Excel formatting is best-effort; the labelled divider remains present
% even on systems without Microsoft Excel.
excel = [];
workbook = [];
try
    excel = actxserver('Excel.Application');
    excel.Visible = false;
    excel.DisplayAlerts = false;
    workbook = excel.Workbooks.Open(char(filePath));
    worksheet = workbook.Worksheets.Item('Sheet1');
    lastColumn = excelColumnName(columnCount);
    if populationMode == "all_detected"
        lastRow = keptCount + 2;
    else
        removedSectionRow = keptCount + 4;
        removedHeaderRow = removedSectionRow + 1;
        lastRow = removedHeaderRow + removedCount;
    end

    keptSection = worksheet.Range(sprintf('A1:%s1', lastColumn));
    keptSection.Merge();
    keptSection.HorizontalAlignment = -4108;
    keptSection.Font.Bold = true;
    keptSection.Font.Size = 12;
    keptSection.Interior.Color = rgbToExcel([198 239 206]);

    styleHeader(worksheet.Range(sprintf('A2:%s2', lastColumn)));
    if populationMode ~= "all_detected"
        removedSection = worksheet.Range(sprintf('A%d:%s%d', ...
            removedSectionRow, lastColumn, removedSectionRow));
        removedSection.Merge();
        removedSection.HorizontalAlignment = -4108;
        removedSection.Font.Bold = true;
        removedSection.Font.Size = 12;
        removedSection.Font.Color = rgbToExcel([156 0 6]);
        removedSection.Interior.Color = rgbToExcel([255 199 206]);
        removedSection.Borders.Item(8).Weight = 4;
        removedSection.Borders.Item(9).Weight = 4;
        styleHeader(worksheet.Range(sprintf('A%d:%s%d', ...
            removedHeaderRow, lastColumn, removedHeaderRow)));
    end

    usedRange = worksheet.Range(sprintf('A1:%s%d', lastColumn, lastRow));
    usedRange.Font.Name = 'Calibri';
    usedRange.Font.Size = 10;
    usedRange.VerticalAlignment = -4108;
    usedRange.Columns.AutoFit();
    for column = 2:reasonColumnIndex-1
        usedRange.Columns.Item(column).ColumnWidth = min(14, ...
            usedRange.Columns.Item(column).ColumnWidth);
    end
    worksheet.Columns.Item(1).ColumnWidth = 36;
    worksheet.Range(sprintf('B3:O%d', lastRow)).NumberFormat = '0';
    worksheet.Range(sprintf('P3:P%d', lastRow)).NumberFormat = '0.000';
    worksheet.Range(sprintf('Q3:Q%d', lastRow)).NumberFormat = '0.000000';
    worksheet.Range(sprintf('R3:T%d', lastRow)).NumberFormat = '0.000';
    worksheet.Range(sprintf('U3:V%d', lastRow)).NumberFormat = '0';
    if preserveDecimals
        worksheet.Range(sprintf('B3:V%d',lastRow)).NumberFormat='0.000000';
    end
    worksheet.Columns.Item(reasonColumnIndex-1).ColumnWidth = 26;
    noiseColumn=excelColumnName(reasonColumnIndex-1);
    worksheet.Range(sprintf('%s3:%s%d',noiseColumn,noiseColumn,lastRow)).NumberFormat='0.000000';
    worksheet.Columns.Item(reasonColumnIndex).ColumnWidth = 72;
    reasonColumn = excelColumnName(reasonColumnIndex);
    if populationMode ~= "all_detected" && removedCount>0
        reasons = worksheet.Range(sprintf('%s%d:%s%d', ...
            reasonColumn,removedHeaderRow+1,reasonColumn,lastRow));
        reasons.WrapText = true;
        reasons.Rows.AutoFit();
    end
    worksheet.Activate();
    excel.ActiveWindow.DisplayGridlines = true;
    excel.ActiveWindow.SplitRow = 2;
    excel.ActiveWindow.FreezePanes = true;
    workbook.Save();
    workbook.Close(false);
    workbook = [];
    excel.Quit();
catch
    try
        if ~isempty(workbook)
            workbook.Close(false);
        end
    catch
    end
    try
        if ~isempty(excel)
            excel.Quit();
        end
    catch
    end
end
end

function styleHeader(range)
range.Font.Bold = true;
range.Font.Color = rgbToExcel([255 255 255]);
range.Interior.Color = rgbToExcel([31 78 121]);
range.HorizontalAlignment = -4108;
range.WrapText = false;
range.RowHeight = 22;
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
