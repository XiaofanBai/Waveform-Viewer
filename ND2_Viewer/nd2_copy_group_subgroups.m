function [groups, report] = nd2_copy_group_subgroups(groups, source, destinations)
%ND2_COPY_GROUP_SUBGROUPS Copy descendants and rules while preserving file assignments.
tree = nd2_group_hierarchy(groups);
count = numel(tree.parents);
validateattributes(source,{'numeric'},{'scalar','integer','>=',1,'<=',count});
validateattributes(destinations,{'numeric'},{'vector','nonempty','integer','>=',1,'<=',count});
destinations = unique(destinations(:),'stable');
if any(tree.ancestors(destinations,source))
    error('ND2:InvalidCopyDestination', ...
        'Choose a destination outside the source group and its subgroups.');
end
descendants = find(tree.ancestors(:,source));
descendants(descendants==source) = [];
if isempty(descendants)
    error('ND2:NoSubgroupsToCopy','The selected group has no subgroups to copy.');
end
[~,order] = sort(tree.depth(descendants));
descendants = descendants(order);
candidate = groups;
candidate.groupNames = strip(string(groups.groupNames(:)));
candidate.parentGroups = tree.parents;
fields = {'matchModes','matchKeywords','excludeKeywords'};
defaults = ["any","",""];
for fieldIndex = 1:numel(fields)
    field = fields{fieldIndex};
    values = repmat(defaults(fieldIndex),count,1);
    if isfield(groups,field)
        previous = string(groups.(field)(:));
        copied = min(count,numel(previous));
        values(1:copied) = previous(1:copied);
        values(ismissing(values)) = defaults(fieldIndex);
    end
    candidate.(field) = values;
end
report = struct('createdCount',0,'reusedCount',0,'destinationCount',numel(destinations));
for destination = destinations'
    mapped = zeros(count,1);
    mapped(source) = destination;
    for node = descendants'
        parent = mapped(tree.parents(node));
        name = candidate.groupNames(node);
        existing = find(candidate.parentGroups==parent & strcmpi(candidate.groupNames,name),1);
        if isempty(existing)
            existing = numel(candidate.groupNames)+1;
            candidate.groupNames(existing,1) = name;
            candidate.parentGroups(existing,1) = parent;
            for fieldIndex = 1:numel(fields)
                field = fields{fieldIndex};
                candidate.(field)(existing,1) = candidate.(field)(node);
            end
            report.createdCount = report.createdCount+1;
        else
            for fieldIndex = 1:numel(fields)
                field = fields{fieldIndex};
                if candidate.(field)(existing) ~= candidate.(field)(node)
                    error('ND2:ConflictingSubgroupRules', ...
                        ['Subgroup "%s" already exists under "%s" with different rules. ' ...
                        'Choose another destination or reconcile its rules first.'], ...
                        name,candidate.groupNames(parent));
                end
            end
            report.reusedCount = report.reusedCount+1;
        end
        mapped(node) = existing;
    end
end
nd2_group_hierarchy(candidate);
groups = candidate;
end
