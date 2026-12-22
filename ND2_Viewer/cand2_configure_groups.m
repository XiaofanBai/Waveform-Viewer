function [grouping, accepted] = cand2_configure_groups(results, rootDirectory)
%CAND2_CONFIGURE_GROUPS Assign Ca recordings to colored experimental groups.

arguments
    results (1, :) cell
    rootDirectory (1, 1) string = ""
end

[grouping, accepted] = nd2_configure_groups( ...
    results, rootDirectory, "Ca transient");
end
