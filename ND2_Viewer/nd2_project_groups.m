function groups=nd2_project_groups(files,root,previous,indices,labels)
% Preserve editable hierarchy and add full export paths from imported batches.
groups=nd2_reconcile_workspace_groups(files,root,previous);
tree=nd2_group_hierarchy(groups);
for index=1:numel(indices)
    group=find(strcmpi(string(labels(index)),tree.paths),1);
    if isempty(group)
        parts=split(string(labels(index))," / ");parent=0;
        for part=1:numel(parts)
            group=find(groups.parentGroups==parent & strcmpi(groups.groupNames,parts(part)),1);
            if isempty(group)
                group=numel(groups.groupNames)+1;
                groups.groupNames(group,1)=parts(part);
                groups.parentGroups(group,1)=parent;
            end
            parent=group;
        end
        tree=nd2_group_hierarchy(groups);
    end
    groups.groupNumbers(indices(index))=group;
end
groups=nd2_reconcile_workspace_groups(files,root,groups);
end
