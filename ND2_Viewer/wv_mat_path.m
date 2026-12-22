function path=wv_mat_path(path)
%WV_MAT_PATH Do not allow a project writer to replace an ND2 or another file type.
if ismissing(path) || ~endsWith(path,'.mat','IgnoreCase',true) || isfolder(path)
    error('WV:InvalidMatPath','Choose a .mat file for the saved analysis.');
end
if isempty(fileparts(char(path))),path=string(fullfile(pwd,path));end
end
