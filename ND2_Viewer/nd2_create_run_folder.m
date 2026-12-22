function outputDirectory = nd2_create_run_folder(baseDirectory, runLabel, resultsRootName)
%ND2_CREATE_RUN_FOLDER Create a unique timestamped result directory.

arguments
    baseDirectory (1, 1) string
    runLabel (1, 1) string = "Run"
    resultsRootName (1, 1) string = "AP_Visualization_Results"
end

if ~isfolder(baseDirectory)
    error('APND2:MissingOutputRoot', ...
        'The output root folder does not exist: %s', baseDirectory);
end
safeRootName = regexprep(strtrim(resultsRootName), '[<>:"/\\|?*]+', '_');
if strlength(safeRootName) == 0
    safeRootName = "Results";
end
resultsRoot = fullfile(baseDirectory, safeRootName);
if ~isfolder(resultsRoot)
    mkdir(resultsRoot);
end

safeLabel = regexprep(strtrim(runLabel), '[<>:"/\\|?*\s]+', '_');
safeLabel = regexprep(safeLabel, '^_+|_+$', '');
if strlength(safeLabel) == 0
    safeLabel = "Run";
end
timestamp = string(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
folderName = safeLabel + "_" + timestamp;
outputDirectory = string(fullfile(resultsRoot, folderName));

suffix = 2;
while isfolder(outputDirectory)
    outputDirectory = string(fullfile(resultsRoot, ...
        folderName + "_" + compose('%02d', suffix)));
    suffix = suffix + 1;
end
mkdir(outputDirectory);
end
