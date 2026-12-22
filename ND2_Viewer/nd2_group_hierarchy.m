function tree = nd2_group_hierarchy(groups)
%ND2_GROUP_HIERARCHY Resolve arbitrary parent/child groups without flattening IDs.
names=strip(string(groups.groupNames(:)));
count=numel(names);
parents=zeros(count,1);
if isfield(groups,'parentGroups') && ~isempty(groups.parentGroups)
    parents=double(groups.parentGroups(:));
end
if numel(parents)~=count || any(~isfinite(parents) | parents<0 | ...
        parents>count | parents~=fix(parents))
    error('ND2:InvalidGroupHierarchy','Each parent must be 0 (top level) or an existing group number.');
end
ancestors=false(count);paths=strings(count,1);depth=zeros(count,1);
for node=1:count
    chain=zeros(0,1);current=node;
    while current>0
        if any(chain==current)
            error('ND2:InvalidGroupHierarchy','A group cannot be its own parent or a descendant of itself.');
        end
        chain(end+1,1)=current; %#ok<AGROW>
        current=parents(current);
    end
    ancestors(node,chain)=true;
    depth(node)=numel(chain)-1;
    paths(node)=join(names(flipud(chain))," / ");
end
if any(ismissing(names) | strlength(names)==0) || ...
        numel(unique(lower(paths)))~=count
    error('ND2:InvalidGroupHierarchy','Use a distinct, nonempty name for each group within the same parent.');
end
leaf=true(count,1);leaf(parents(parents>0))=false;
tree=struct('parents',parents,'paths',paths,'depth',depth, ...
    'isLeaf',leaf,'ancestors',ancestors);
end
