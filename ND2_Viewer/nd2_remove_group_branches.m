function groups = nd2_remove_group_branches(groups, selected, destination)
% Remove complete branches and preserve every recording and surviving rule.
tree = nd2_group_hierarchy(groups);
deleted = any(tree.ancestors(:,selected),2);
affected = deleted(groups.groupNumbers);
if all(deleted)
    groups.groupNames = "Group 1";
    groups.parentGroups = 0;
    groups.matchModes = "any";
    groups.matchKeywords = "";
    groups.excludeKeywords = "";
    groups.groupNumbers(:) = 1;
    groups.manualOverrides(:) = false;
    return
end
if any(affected)
    if ~ismember(destination,find(~deleted))
        error('ND2:MissingDestination','Choose a surviving destination group.');
    end
    groups.groupNumbers(affected) = destination;
    groups.manualOverrides(affected) = true;
end
% IDs are positional. Translate both file assignments and parent pointers.
newIDs = cumsum(~deleted);
groups.groupNumbers = reshape(newIDs(groups.groupNumbers),[],1);
parents = tree.parents(~deleted);
children = parents>0;
parents(children) = newIDs(parents(children));
groups.parentGroups = parents;
for field = {'groupNames','matchModes','matchKeywords','excludeKeywords'}
    groups.(field{1}) = groups.(field{1})(~deleted);
end
end
