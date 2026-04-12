function remote_tdt_extract(localfolder, remotefolder)
%% remote_tdt_extract.m
%   remote_tdt_extract(localfolder, remotefolder)
% Scans remotefolder for localfolder TEV files that have not been
% extracted. Execute TDT extract by loading the local TEV but saving output
% remotely.

  % Scan folders
  local_tbk  = dir(fullfile(localfolder, '**','*.tbk'));
  remote_tbk = dir(fullfile(remotefolder,'**','*.tbk'));
  remote_mat = dir(fullfile(remotefolder,'**','*.mat'));
  
  local_tbk  = struct2table(local_tbk);
  remote_tbk = struct2table(remote_tbk);
  remote_mat = struct2table(remote_mat);
    
  % Identify remote TBKs without MAT
  matfolders = unique(remote_mat.folder);
  hasmat     = ismember(remote_tbk.folder, matfolders);
  remote_tbk = remote_tbk(~hasmat,:);

  % Remove TEVs still under recording
  %   Not always true, but let's filter out check TBK file < 1000 bytes
  remote_tbk = remote_tbk(remote_tbk.bytes > 1000, :);  
  if isempty(remote_tbk)
      remote_tbk
      disp('No remote files found.');
      return
  end
  
  if isempty(local_tbk)
      local_tbk
      disp('No local files found.');
      return
  end
  
  % Identify remote TBKs with local TBK 
  haslocal   = ismember(remote_tbk.name, local_tbk.name);
  remote_tbk = remote_tbk(haslocal,:);  
  proclist   = outerjoin(remote_tbk, local_tbk, 'Type', 'left', 'Keys', 'name');
  
  % Extract TDT
  if ~isempty(proclist)
    [proclist.folder_local_tbk, proclist.folder_remote_tbk]
%     cfg = struct();
%     cfg.savepaths = proclist.folder_remote_tbk;
%     sunlab.extractTDT_ensemble(proclist.folder_local_tbk, cfg);
    % keeping a copy locally now
    sunlab.extractTDT_ensemble(proclist.folder_local_tbk);
    for ii = 1:numel(proclist.folder_local_tbk)
      copyfile(fullfile(proclist.folder_local_tbk{ii},'*.mat'), ...
               proclist.folder_remote_tbk{ii});
    end
  else
    disp("Proclist empty.");
  end
  
end