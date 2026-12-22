function [root, report, failureCount] = nd2_write_individual_packages( ...
        results, runDirectory, imageName, showTraces, progress, selection, prefix, writer)
%ND2_WRITE_INDIVIDUAL_PACKAGES Preserve input indices and isolate each export run.
selection = nd2_individual_export_options(selection);
if ~any(structfun(@logical,selection))
    error([upper(char(prefix)) 'ND2:NoIndividualOutputs'], ...
        'Select at least one output for the individual ND2 export.');
end
root = newRoot(runDirectory);
n = numel(results);
single = nnz(~cellfun(@isempty,results)) == 1;
SourceIndex = (1:n)';
Recording = strings(n,1);
File = strings(n,1);
Status = strings(n,1);
ErrorMessage = strings(n,1);
OutputFolder = strings(n,1);
for k = 1:n
    result = results{k};
    if isempty(result)
        Status(k) = "SKIPPED";
        ErrorMessage(k) = "Empty input slot. No result was supplied for this export scope.";
        notifyProgress(progress,k,n,"Input "+k,Status(k));
        continue
    end
    try
        Recording(k) = string(result.baseName);
        File(k) = string(result.filePath);
        notifyProgress(progress,k,n,Recording(k),"STARTING");
        stem = nd2_sanitize_image_name(Recording(k),"ND2_recording");
        folder = fullfile(root,sprintf('%03d_%s',k,char(stem)));
        [ok,msg] = mkdir(folder);
        if ~ok, error('ND2:OutputFolder','%s',msg); end
        OutputFolder(k) = folder;
        label = stem + "_03_" + prefix + "_Cycles";
        if single && strlength(imageName)>0, label = imageName; end
        writer(result,folder,label,showTraces,selection);
        Status(k) = "EXPORTED";
    catch exception
        Status(k) = "FAILED";
        ErrorMessage(k) = string(exception.message);
    end
    notifyProgress(progress,k,n,Recording(k),Status(k));
end
report = table(SourceIndex,Recording,File,Status,ErrorMessage,OutputFolder);
writetable(report,fullfile(root,prefix+"_individual_export_status.csv"));
failed = Status=="FAILED";
failureCount = nnz(failed);
if failureCount>0
    writetable(report(failed,:),fullfile(root,prefix+"_individual_export_errors.csv"));
end
end

function folder = newRoot(parent)
stem = fullfile(parent,"Individual_ND2_Results");
folder = stem;
suffix = 1;
while true
    if ~isfolder(folder) && ~isfile(folder)
        [ok,msg,id] = mkdir(folder);
        if ~ok, error('ND2:OutputFolder','%s',msg); end
        if isempty(id), return; end
        if ~strcmp(id,'MATLAB:MKDIR:DirectoryExists')
            error('ND2:OutputFolder','%s',msg);
        end
    end
    suffix = suffix+1;
    folder = stem + sprintf('_%03d',suffix);
end
end

function notifyProgress(progressFcn, currentIndex, totalCount, recording, status)
if isempty(progressFcn)
    return
end
try
    progressFcn(currentIndex, totalCount, recording, status);
catch
    % A display-only progress callback must never interrupt data export.
end
end
