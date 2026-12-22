function wv_write_json(path,data)
%WV_WRITE_JSON Write portable UTF-8 metadata and report storage errors.
text=jsonencode(data,'PrettyPrint',true);
[fid,message]=fopen(path,'w','n','UTF-8');
if fid<0,error('WV:WriteFailed','Cannot write %s. %s',path,message);end
guard=onCleanup(@()fclose(fid));
fprintf(fid,'%s\n',text);
[message,number]=ferror(fid);
if number~=0,error('WV:WriteFailed','Cannot write %s. %s',path,message);end
end
