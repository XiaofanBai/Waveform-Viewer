function groups = nd2_reconcile_workspace_groups(files, rootDirectory, previous)
%ND2_RECONCILE_WORKSPACE_GROUPS Keep experimental assignments aligned with ND2 paths.
% Existing assignments and keyword rules are preserved without re-matching.
% Parent folders initialize an unset grouping. An established/custom grouping
% keeps its group count when recordings are added; new paths start in the
% matching existing folder group, or group 1, until rules/manual edits apply.
if nargin < 3 || isempty(previous), previous = struct(); end
paths = string(files(:));
names = strings(0, 1);
if isfield(previous, 'groupNames')
    names = strip(string(previous.groupNames(:)));
    for group = 1:numel(names)
        if ismissing(names(group)) || strlength(names(group)) == 0
            names(group) = "Group " + group;
        end
    end
end
hasRules = false;
for field = {'matchKeywords', 'excludeKeywords'}
    if isfield(previous, field{1})
        values = strip(string(previous.(field{1})(:)));
        hasRules = hasRules || any(strlength(values) > 0 & ~ismissing(values));
    end
end
if ~isempty(paths) && isequal(names, "Group 1") && ...
        (~isfield(previous, 'filePaths') || isempty(previous.filePaths)) && ~hasRules
    names = strings(0, 1);
end
initializeFromFolders = isempty(names);
oldPaths = strings(0, 1);
oldNumbers = zeros(0, 1);
oldManual = false(0, 1);
if isfield(previous, 'filePaths') && isfield(previous, 'groupNumbers')
    oldPaths = string(previous.filePaths(:));
    oldNumbers = double(previous.groupNumbers(:));
    if isfield(previous, 'manualOverrides')
        oldManual = logical(previous.manualOverrides(:));
    else
        oldManual = false(numel(oldPaths), 1);
    end
    if numel(oldNumbers) ~= numel(oldPaths) || numel(oldManual) ~= numel(oldPaths)
        oldPaths = strings(0, 1);
        oldNumbers = zeros(0, 1);
        oldManual = false(0, 1);
    end
end

numbers = ones(numel(paths), 1);
manual = false(numel(paths), 1);
for row = 1:numel(paths)
    oldRow = find(strcmpi(paths(row), oldPaths), 1);
    if ~isempty(oldRow) && isfinite(oldNumbers(oldRow)) && ...
            oldNumbers(oldRow) == fix(oldNumbers(oldRow)) && oldNumbers(oldRow) >= 1 && ...
            oldNumbers(oldRow) <= numel(names)
        numbers(row) = oldNumbers(oldRow);
        manual(row) = oldManual(oldRow);
        continue
    end
    [parent, ~] = fileparts(char(paths(row)));
    [~, parentName] = fileparts(parent);
    if isempty(parentName)
        [~, parentName] = fileparts(char(rootDirectory));
    end
    if isempty(parentName), parentName = 'Group 1'; end
    groupName = string(parentName);
    groupNumber = find(strcmpi(groupName, names), 1);
    if isempty(groupNumber)
        if initializeFromFolders
            names(end+1, 1) = groupName; %#ok<AGROW>
            groupNumber = numel(names);
        else
            groupNumber = 1;
        end
    end
    numbers(row) = groupNumber;
end
if isempty(names), names = "Group 1"; end
groups = struct('filePaths', paths, 'groupNumbers', numbers, ...
    'groupNames', names, 'manualOverrides', manual);
groups.parentGroups=zeros(numel(names),1);
if isfield(previous,'parentGroups')
    copied=min(numel(names),numel(previous.parentGroups));
    groups.parentGroups(1:copied)=previous.parentGroups(1:copied);
    % Shrinking the group list promotes children whose parent was removed.
    groups.parentGroups(groups.parentGroups>numel(names))=0;
end
nd2_group_hierarchy(groups);
ruleFields = {'matchModes', 'matchKeywords', 'excludeKeywords'};
for index = 1:numel(ruleFields)
    field = ruleFields{index};
    defaultValue = "";
    if strcmp(field, 'matchModes'), defaultValue = "any"; end
    values = repmat(defaultValue, numel(names), 1);
    if isfield(previous, field)
        oldValues = string(previous.(field)(:));
        count = min(numel(values), numel(oldValues));
        values(1:count) = oldValues(1:count);
        values(ismissing(values)) = defaultValue;
    end
    if strcmp(field, 'matchModes')
        values = lower(strip(values));
        values(~ismember(values, ["any", "all", "combinations"])) = "any";
    end
    groups.(field) = values;
end
end
