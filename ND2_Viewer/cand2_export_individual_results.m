function [individualRoot, report, failureCount] = cand2_export_individual_results( ...
        results, runDirectory, singleImageName, showCycleTraces, progressFcn, ...
        outputSelection)
%CAND2_EXPORT_INDIVIDUAL_RESULTS Export one complete package per processed ND2.
% The report includes SKIPPED inputs. The third output counts FAILED rows.

arguments
    results (1, :) cell
    runDirectory (1, 1) string
    singleImageName (1, 1) string = ""
    showCycleTraces (1, 1) logical = true
    progressFcn = []
    outputSelection struct = struct()
end

[individualRoot, report, failureCount] = nd2_write_individual_packages( ...
    results, runDirectory, singleImageName, showCycleTraces, progressFcn, ...
    outputSelection, "Ca", @cand2_export_result);
if failureCount > 0 && nargout < 3
    warning('CAND2:IndividualExportFailure', ...
        '%d Ca exports failed. See Ca_individual_export_errors.csv in %s.', ...
        failureCount, char(individualRoot));
end
end
