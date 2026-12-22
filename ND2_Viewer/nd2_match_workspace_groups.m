function [groups, report] = nd2_match_workspace_groups(files, groups)
%ND2_MATCH_WORKSPACE_GROUPS Assign ND2 filenames using literal keyword rules.
% Rules are case-insensitive and inspect the basename, without its extension.
% matchModes: "any" = OR, "all" = AND, "combinations" = OR of AND clauses.
% For any/all, commas, semicolons and line breaks separate keywords. For
% combinations, semicolons/line breaks separate clauses and commas join the
% required keywords within each clause. Empty rules use the group name.
% excludeKeywords rejects a match if any listed keyword occurs. Keywords are
% literal text; characters such as *, + and brackets are not operators.
% Manual assignments always win. Zero or multiple group matches retain the
% existing assignment and are reported for review rather than guessed.
if nargin < 2 || isempty(groups), groups = struct(); end
paths = string(files(:));
names = "Group 1";
if isfield(groups, 'groupNames') && ~isempty(groups.groupNames)
    names = strip(string(groups.groupNames(:)));
end
for k = 1:numel(names)
    if ismissing(names(k)) || strlength(names(k)) == 0
        names(k) = "Group " + k;
    end
end
groupCount = numel(names);
groups.groupNames=names;
tree=nd2_group_hierarchy(groups);
modes = ruleValues(groups, 'matchModes', groupCount, "any");
modes = lower(strip(modes));
modes(~ismember(modes, ["any", "all", "combinations"])) = "any";
keywords = ruleValues(groups, 'matchKeywords', groupCount, "");
excluded = ruleValues(groups, 'excludeKeywords', groupCount, "");

numbers = ones(numel(paths), 1);
manual = false(numel(paths), 1);
if isfield(groups, 'groupNumbers')
    previousNumbers = double(groups.groupNumbers(:));
    previousManual = false(size(previousNumbers));
    if isfield(groups, 'manualOverrides') && ...
            numel(groups.manualOverrides) == numel(previousNumbers)
        previousManual = logical(groups.manualOverrides(:));
    end
    if isfield(groups, 'filePaths') && ...
            numel(groups.filePaths) == numel(previousNumbers)
        previousPaths = string(groups.filePaths(:));
        [found, previousRows] = ismember(lower(paths), lower(previousPaths));
    elseif numel(previousNumbers) == numel(paths)
        found = true(numel(paths), 1);
        previousRows = (1:numel(paths)).';
    else
        found = false(numel(paths), 1);
        previousRows = zeros(numel(paths), 1);
    end
    for row = find(found).'
        previousRow = previousRows(row);
        number = previousNumbers(previousRow);
        if isfinite(number) && number == fix(number) && ...
                number >= 1 && number <= groupCount
            numbers(row) = number;
            manual(row) = previousManual(previousRow);
        end
    end
end

basenames = strings(numel(paths), 1);
for row = 1:numel(paths)
    [~, name] = fileparts(char(paths(row)));
    basenames(row) = lower(string(name));
end
matches = false(numel(paths), groupCount);
for group = 1:groupCount
    rule = strip(keywords(group));
    if strlength(rule) == 0
        matches(:, group) = contains(basenames, lower(names(group)));
    elseif modes(group) == "combinations"
        clauses = splitTerms(rule, false);
        for clause = 1:numel(clauses)
            terms = splitTerms(clauses(clause), true);
            if isempty(terms), continue; end
            clauseMatch = true(numel(paths), 1);
            for term = 1:numel(terms)
                clauseMatch = clauseMatch & contains(basenames, lower(terms(term)));
            end
            matches(:, group) = matches(:, group) | clauseMatch;
        end
    else
        terms = splitTerms(rule, true);
        if modes(group) == "all" && ~isempty(terms)
            matches(:, group) = true(numel(paths), 1);
        end
        for term = 1:numel(terms)
            termMatch = contains(basenames, lower(terms(term)));
            if modes(group) == "all"
                matches(:, group) = matches(:, group) & termMatch;
            else
                matches(:, group) = matches(:, group) | termMatch;
            end
        end
    end
    excludeTerms = splitTerms(excluded(group), true);
    for term = 1:numel(excludeTerms)
        matches(:, group) = matches(:, group) & ...
            ~contains(basenames, lower(excludeTerms(term)));
    end
end

% Child rules apply only inside their parent branch. A manually assigned
% parent locks the branch while still allowing rules to refine its subgroups.
rawMatches=matches;
for row=find(manual & ~tree.isLeaf(numbers)).'
    rawMatches(row,tree.ancestors(numbers(row),:))=true;
end
for node=1:groupCount
    matches(:,node)=all(rawMatches(:,tree.ancestors(node,:)),2);
end
for row=find(manual & ~tree.isLeaf(numbers)).'
    matches(row,~tree.ancestors(:,numbers(row)))=false;
end
frontier=matches;
for node=find(~tree.isLeaf).'
    frontier(:,node)=matches(:,node) & ~any(matches(:,tree.parents==node),2);
end
matchCount = sum(frontier, 2);
lockedLeaf=manual & tree.isLeaf(numbers);
status = repmat("No match - kept group", numel(paths), 1);
status(matchCount > 1) = "Multiple matches - kept group";
for row = find(matchCount == 1 & ~lockedLeaf).'
    numbers(row) = find(frontier(row, :), 1);
    if tree.isLeaf(numbers(row))
        status(row) = "Matched: " + tree.paths(numbers(row));
    else
        status(row) = "Parent matched - choose a subgroup";
    end
end
status(lockedLeaf) = "Manual assignment";
status(manual & ~tree.isLeaf(numbers)) = "Manual parent - choose a subgroup";
groups.filePaths = paths;
groups.groupNames = names;
groups.groupNumbers = numbers;
groups.manualOverrides = manual;
groups.matchModes = modes;
groups.matchKeywords = keywords;
groups.excludeKeywords = excluded;
groups.parentGroups=tree.parents;
report.status = status;
report.matches = frontier;
report.matchedCounts = sum(frontier, 1).';
report.assignedCounts = accumarray(numbers, 1, [groupCount, 1]);
report.ambiguousCount = nnz(matchCount > 1 & ~manual);
report.unmatchedCount = nnz(matchCount == 0 & ~manual);
report.manualCount = nnz(manual);
report.matchedCount = nnz(matchCount == 1 & ~manual);
report.awaitingSubgroupCount=nnz(~tree.isLeaf(numbers));
end

function values = ruleValues(groups, field, count, defaultValue)
values = repmat(string(defaultValue), count, 1);
if ~isfield(groups, field), return; end
previous = string(groups.(field)(:));
copied = min(count, numel(previous));
values(1:copied) = previous(1:copied);
values(ismissing(values)) = defaultValue;
end

function terms = splitTerms(value, includeComma)
separators = [";", string(newline), string(char(13))];
if includeComma, separators = [separators, ","]; end
terms = strip(split(string(value), separators));
terms = unique(terms(strlength(terms) > 0 & ~ismissing(terms)), 'stable');
end
