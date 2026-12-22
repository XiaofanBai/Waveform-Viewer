function path=wv_group_sheets(csvPath,data,labels,layout,force)
%WV_GROUP_SHEETS Preserve the CSV and mirror its grouped data in an XLSX.
arguments
    csvPath (1,1) string
    data table
    labels (:,1) string
    layout (1,1) string {mustBeMember(layout,["rows","curves"])} = "rows"
    force (1,1) logical = false
end
path="";
if isempty(data),return;end
names=unique(labels,'stable');
if numel(names)<2 && ~force,return;end
if any(ismissing(labels) | strlength(labels)==0) || ...
        (layout=="rows" && numel(labels)~=height(data)) || ...
        (layout=="curves" && (numel(labels)~=width(data)-1 || numel(names)~=numel(labels)))
    error('WV:GroupMapping','A group must be supplied for each exported recording or mean curve.');
end
[folder,stem]=fileparts(csvPath);
path=fullfile(folder,stem+"_by_group.xlsx");
% A fresh workbook prevents sheets from an earlier export surviving a rewrite.
tmp=string(tempname(folder))+".xlsx";
guard=onCleanup(@()discard(tmp));
used=strings(0,1);
for k=1:numel(names)
    name=names(k);
    if layout=="curves"
        part=data(:,[1 k+1]);
    else
        part=data(labels==name,:);
        if ~ismember('ExperimentalGroup',part.Properties.VariableNames)
            part.ExperimentalGroup=repmat(name,height(part),1);
        end
    end
    % Excel forbids some punctuation, 32+ characters and duplicate names.
    clean=regexprep(name,'\s*/\s*',' - ');
    clean=strip(regexprep(clean,'[:\\?*\[\]\x00-\x1F'']','_'));
    if strlength(clean)==0,clean="Group";end
    suffix="";n=1;
    while true
        sheet=strip(extractBefore(clean,min(31-strlength(suffix),strlength(clean))+1))+suffix;
        if ~strcmpi(sheet,"History") && ~any(strcmpi(sheet,used)),break;end
        n=n+1;
        suffix=" ("+n+")";
    end
    used(end+1,1)=sheet; %#ok<AGROW>
    writetable(part,tmp,'Sheet',sheet);
end
[ok,message]=movefile(tmp,path,'f');
if ~ok,error('WV:GroupSaveFailed','Could not save grouped workbook. %s',message);end
end

function discard(path)
if isfile(path),delete(path);end
end
