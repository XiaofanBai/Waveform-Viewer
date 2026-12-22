function prepared = cand2_prepare_all_processed_results(results)
%CAND2_PREPARE_ALL_PROCESSED_RESULTS Freeze Ca output before any screening.
arguments
    results (1,:) cell
end
prepared = cell(size(results));
for index = find(~cellfun(@isempty, results))
    result = results{index};
    valid = all(isfinite(result.beatMatrix), 1);
    result.selectedBeatMask = valid;
    result = nd2_set_cycle_output(result, "individual");
    result = cand2_refresh_selected_summary(result);
    result.cycleScreened = false;
    result.groupScreened = false;
    result.groupIncluded = true;
    result.groupExclusionReason = ...
        'Full processed result frozen before screening';
    result.cycleScreeningAudit = table();
    prepared{index} = result;
end
end
