function [updated, summary, success] = nd2_screen_grouped_cycles( ...
        results, includedIndices, grouping, retention, selector)
%ND2_SCREEN_GROUPED_CYCLES Screen individual cycles or per-file means by group.
if nargin < 5 || isempty(selector)
    selector=@(cycles,t,name,data)nd2_select_cycles(cycles,t,name,struct('MeasuredAPD',data));
end
updated = results;
candidate = results;
success = false;
summary = struct('groupCount',0,'cyclesBefore',0,'cyclesPassing',0, ...
    'cyclesRetained',0,'message','');
if isempty(includedIndices)
    summary.message = 'No included ND2 recordings are available.';
    return
end
paths = string(grouping.filePaths(:));
numbers = double(grouping.groupNumbers(:));
tree=nd2_group_hierarchy(grouping);
groupNames = tree.paths;
groupsForResults = zeros(size(includedIndices));
for k = 1:numel(includedIndices)
    result = results{includedIndices(k)};
    pathIndex = find(strcmpi(string(result.filePath),paths),1);
    if isempty(pathIndex) || pathIndex > numel(numbers) || ...
            ~isfinite(numbers(pathIndex)) || numbers(pathIndex) < 1 || ...
            numbers(pathIndex) > numel(groupNames)
        summary.message = sprintf('Missing group assignment for %s.',result.baseName);
        return
    end
    groupsForResults(k) = numbers(pathIndex);
end
if any(~tree.isLeaf(groupsForResults))
    summary.message='Assign each recording to a final subgroup before selecting cycles.';
    return
end
activeGroups = unique(groupsForResults,'stable');
summary.groupCount = numel(activeGroups);
perFileMean = strcmp(retention.outputMode,'per_file_mean');
retainAll = strcmp(retention.limitMode,'all');
cap = retention.maximumPerRecording;
labelSuffix = '';
if perFileMean, labelSuffix = ' | Per-file means'; end
for groupIndex = activeGroups(:)'
    memberIndices = includedIndices(groupsForResults == groupIndex);
    cycleBlocks = cell(0,1);
    timeBlocks = cell(0,1);
    resultBlocks = zeros(0,1);
    indexBlocks = cell(0,1);
    for resultIndex = memberIndices(:)'
        result = results{resultIndex};
        if isempty(result.beatMatrix), continue; end
        indices = find(all(isfinite(result.beatMatrix),1));
        if isempty(indices), continue; end
        if perFileMean
            if ~retainAll
                indices = evenlySpacedRows(indices,cap);
            end
            cycles = mean(result.beatMatrix(:,indices),2)';
        else
            cycles = result.beatMatrix(:,indices)';
        end
        cycleBlocks{end+1,1} = cycles; %#ok<AGROW>
        timeBlocks{end+1,1} = result.beatTime(:); %#ok<AGROW>
        resultBlocks(end+1,1) = resultIndex; %#ok<AGROW>
        indexBlocks{end+1,1} = indices; %#ok<AGROW>
    end
    if isempty(cycleBlocks)
        summary.message = sprintf('Group %s has no complete cycles.',groupNames(groupIndex));
        return
    end
    commonStart = max(cellfun(@(t)t(1),timeBlocks));
    commonEnd = min(cellfun(@(t)t(end),timeBlocks));
    if ~isfinite(commonStart) || ~isfinite(commonEnd) || commonEnd <= commonStart
        summary.message = sprintf('Cycles in group %s have no overlapping time range.', ...
            groupNames(groupIndex));
        return
    end
    commonTime = linspace(commonStart,commonEnd,1001)';
    blockCounts = cellfun(@(block)size(block,1),cycleBlocks);
    total = sum(blockCounts);
    allCycles = zeros(total,numel(commonTime));
    sourceResult = zeros(total,1);
    sourceCycle = zeros(total,1);
    next = 1;
    for blockIndex = 1:numel(cycleBlocks)
        rows = next:next+blockCounts(blockIndex)-1;
        allCycles(rows,:) = interp1(timeBlocks{blockIndex}, ...
            cycleBlocks{blockIndex}',commonTime,'linear')';
        sourceResult(rows) = resultBlocks(blockIndex);
        if ~perFileMean
            sourceCycle(rows) = indexBlocks{blockIndex};
        end
        next = next+blockCounts(blockIndex);
    end
    label = [char(groupNames(groupIndex)) labelSuffix];
    if nargin(selector)>=4
        measurementData=table();
        if ~perFileMean
            recipes=string(cellfun(@apnd2_measurement_recipe,results(resultBlocks),'UniformOutput',false));
            if all(recipes=="lab_v1_1_0")
                measurementData=apnd2_screening_measurements(results,sourceResult,sourceCycle);
            end
        end
        [~,keep,audit]=selector(allCycles,1000*commonTime,label,measurementData);
    else
        [~,keep,audit] = selector(allCycles,1000*commonTime,label);
    end
    keep = logical(keep(:));
    if numel(keep) ~= total || (~perFileMean && ~any(keep))
        summary.message = sprintf(['Group %s retained no cycles. Previous ' ...
            'selections were preserved.'],groupNames(groupIndex));
        return
    end
    for resultIndex = memberIndices(:)'
        result = candidate{resultIndex};
        localMask = false(1,size(result.beatMatrix,2));
        sourceRows = find(sourceResult == resultIndex);
        localAudit = audit(sourceRows,:);
        if perFileMean
            localAudit.Cycle = ones(numel(sourceRows),1);
            localAudit.ContributingCycles = reshape(cellfun(@numel,indexBlocks(sourceRows)),[],1);
            localAudit.SelectedAfterFileCap = keep(sourceRows);
            if any(keep(sourceRows))
                localMask(indexBlocks{sourceRows}) = true;
            end
            passingCount = nnz(localMask);
            result.cycleCapMethod = 'all complete cycles averaged before screening';
            if ~retainAll
                result.cycleCapMethod = sprintf( ...
                    'maximum %d complete cycles, evenly spaced before averaging and screening',cap);
            end
            summary.cyclesRetained = summary.cyclesRetained + nnz(keep(sourceRows));
        else
            keptBeforeCap = sourceRows(keep(sourceRows));
            keptRows = keptBeforeCap;
            result.cycleCapMethod = 'all cycles passing interactive screening retained';
            if ~retainAll
                keptRows = evenlySpacedRows(keptBeforeCap,cap);
                result.cycleCapMethod = sprintf( ...
                    'maximum %d, evenly spaced after interactive screening',cap);
            end
            localMask(sourceCycle(keptRows)) = true;
            localAudit.Cycle = sourceCycle(sourceRows);
            localAudit.SelectedAfterFileCap = ismember(sourceRows,keptRows);
            capped = localAudit.Status == "KEPT" & ~localAudit.SelectedAfterFileCap;
            localAudit.Status(capped) = "REMOVED";
            if ~retainAll
                localAudit.RemovalStage(capped) = sprintf( ...
                    'Per-recording %d-cycle cap (evenly spaced)',cap);
            end
            passingCount = numel(keptBeforeCap);
            summary.cyclesRetained = summary.cyclesRetained + numel(keptRows);
        end
        result.selectedBeatMask = localMask;
        result.cycleScreeningAudit = localAudit;
        result = nd2_set_cycle_output(result,string(retention.outputMode));
        result.cycleScreened = true;
        result.cycleRetentionLimitMode = retention.limitMode;
        result.maximumSelectedCyclesPerRecording = cap;
        result.cyclesPassingInteractiveScreen = passingCount;
        result.cyclesSelectedAfterFileCap = nnz(localMask);
        if isfield(result, 'analysisType') && ...
                strcmpi(string(result.analysisType), 'calcium')
            result = cand2_refresh_selected_summary(result);
        else
            result = apnd2_refresh_selected_summary(result);
        end
        candidate{resultIndex} = result;
    end
    summary.cyclesBefore = summary.cyclesBefore + total;
    summary.cyclesPassing = summary.cyclesPassing + sum(keep);
end
unit = 'cycles';
if perFileMean, unit = 'ND2 recordings (one mean per file)'; end
summary.message = sprintf(['Cycle screening complete in %d separate group(s): ' ...
    '%d/%d %s retained.'],summary.groupCount, ...
    summary.cyclesRetained,summary.cyclesBefore,unit);
updated = candidate;
success = true;
end

function rows = evenlySpacedRows(rows,maximumCount)
if numel(rows) <= maximumCount, return; end
positions = round(linspace(1,numel(rows),maximumCount));
rows = rows(positions);
end
