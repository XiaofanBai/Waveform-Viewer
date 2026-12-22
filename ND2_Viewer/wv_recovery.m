function [out,done]=wv_recovery(action,folder,varargin)
%WV_RECOVERY Per-run checkpoints. Publish each completed file by rename.
out=[];done=[];
switch action
    case 'root'
        out=fullfile(prefdir,'WaveformViewer','Recovery',char(folder));
    case 'list'
        runs=dir(fullfile(folder,'run_*'));
        [~,order]=sort([runs.datenum],'descend');
        out={};
        for k=order
            path=fullfile(folder,runs(k).name);
            if isfile(fullfile(path,'batch.mat')) && ~isfile(fullfile(path,'finished.txt'))
                out{end+1}=path; %#ok<AGROW>
            end
        end
    case 'begin'
        work=varargin{1};indices=varargin{2};
        if ~isfolder(folder),mkdir(folder);end
        [~,id]=fileparts(tempname(folder));
        out=fullfile(folder,['run_' char(datetime('now','Format','yyyyMMdd_HHmmss')) '_' id]);
        mkdir(out);
        if ~isempty(indices)
            work.results(indices)={[]};work.errors(indices)={[]};
            if ~isempty(work.initialSnapshot),work.initialSnapshot(indices)={[]};end
        end
        work.processedDuringSession=true;
        work.recoveryFolder=out;
        payload=struct('work',work,'indices',indices,'schema',1,'software',wv_version());
        commit(out,'batch.mat',payload);
        wv_recovery('log',out,sprintf('Batch created | %d recordings | %d to process',numel(work.files),numel(indices)));
    case 'settings'
        commit(folder,'settings.mat',varargin{1});
    case 'stamp'
        f=dir(folder);
        if isscalar(f) && ~f.isdir,out=[f.bytes f.datenum];end
    case 'record'
        work=varargin{1};k=varargin{2};stamp=varargin{3};
        payload=struct('file',work.files{k},'stamp',stamp,'result',work.results{k},'error',work.errors{k});
        commit(folder,sprintf('item_%08d.mat',k),payload);
    case 'restore'
        b=load(fullfile(folder,'batch.mat'),'payload');
        b=b.payload;app=wv_version();
        if b.schema~=1 || ~strcmp(b.software.version,app.version)
            error('WV:RecoveryVersion','Open this batch with the original Viewer version.');
        end
        out=b.work;out.recoveryFolder=folder;
        if isfile(fullfile(folder,'settings.mat'))
            config=load(fullfile(folder,'settings.mat'),'payload');
            out.setup=config.payload;
        end
        done=false(size(out.files));
        for k=reshape(b.indices,1,[])
            path=fullfile(folder,sprintf('item_%08d.mat',k));
            if ~isfile(path),continue;end
            try
                item=load(path,'payload');item=item.payload;
                if ~strcmp(item.file,out.files{k}) || isempty(item.stamp) || ...
                        ~isequal(item.stamp,wv_recovery('stamp',out.files{k}))
                    out.errors{k}='Source changed or unavailable. Reprocessing required.';
                    continue
                end
                if ~isempty(item.result) && isempty(item.error) && ...
                        strcmp(item.result.filePath,item.file)
                    out.results{k}=item.result;done(k)=true;
                else
                    out.errors{k}=item.error;
                end
            catch problem
                out.errors{k}=['Incomplete checkpoint. Retry this recording. ' problem.message];
            end
        end
    case 'log'
        appendLine(fullfile(folder,'Processing_Log.txt'),varargin{1});
    case 'finish'
        appendLine(fullfile(folder,'finished.txt'),'Recovery closed');
        % Only remove generated checkpoint files after a successful export.
        items=dir(fullfile(folder,'item_*.mat'));
        for k=1:numel(items)
            if ~isempty(regexp(items(k).name,'^item_[0-9]{8}\.mat$','once'))
                delete(fullfile(folder,items(k).name));
            end
        end
        for name={'batch.mat','screened.mat','settings.mat'}
            path=fullfile(folder,name{1});
            if isfile(path),delete(path);end
        end
    otherwise
        error('WV:RecoveryAction','Unknown recovery operation.');
end
end

function commit(folder,name,payload)
temporary=[tempname(folder) '.mat'];
guard=onCleanup(@()removeTemp(temporary));
save(temporary,'payload','-v7.3');
[ok,msg]=movefile(temporary,fullfile(folder,name),'f');
if ~ok,error('WV:CheckpointWrite','Cannot save checkpoint. %s',msg);end
end

function removeTemp(path)
if isfile(path),delete(path);end
end

function appendLine(path,message)
[fid,msg]=fopen(path,'a','n','UTF-8');
if fid<0,error('WV:LogWrite','Cannot open processing log. %s',msg);end
guard=onCleanup(@()fclose(fid));
fprintf(fid,'%s | %s\n',char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')),message);
[msg,n]=ferror(fid);
if n~=0,error('WV:LogWrite','Cannot update processing log. %s',msg);end
end
