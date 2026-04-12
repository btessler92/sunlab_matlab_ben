function rename_images(ch1, ch2, ch3, folderlist)
%% rename_images.m
%   rename_images(ch1, ch2, ch3)
%   rename_images(ch1, ch2, ch3, folderlist)
% Rename images in folder to add in florescence speific labels.

  % User select folder
  if ~exist('folderlist','var') || isempty(folderlist)
    folderlist = sunlab.utils.uigetdirMultiSelect(pwd);
    if isempty(folderlist)
      disp('Cancelled by user.');
      return;
    end
  elseif ischar(folderlist)
    folderlist = {folderlist};
  end

  % Process each folder
  cellfun(@procfolder, folderlist);
  

  function procfolder(folder)
    
    % Get all files
    files = dir(folder);
    files = struct2table(files);
    files.newname(:) = {''};
    files.changed(:) = false;
    
    % Look for "_Ch01" etc
    if exist('ch1','var') && ~isempty(ch1)
      sel = contains(files.name,'_Ch01');
      files.newname(sel) = replace(files.name(sel), '_Ch01', ['_Ch01_',ch1]);
      files.changed(sel) = true;
    end

    if exist('ch2','var') && ~isempty(ch2)
      sel = contains(files.name,'_Ch02');
      files.newname(sel) = replace(files.name(sel), '_Ch02', ['_Ch02_',ch2]);
      files.changed(sel) = true;
    end

    if exist('ch3','var') && ~isempty(ch3)
      sel = contains(files.name,'_Ch03');
      files.newname(sel) = replace(files.name(sel), '_Ch03', ['_Ch03_',ch3]);
      files.changed(sel) = true;
    end
    
    % List files to be renamed and ask for confirmation
    files_ = files(files.changed,:);
    files_.fullname    = fullfile(files_.folder, files_.name);
    files_.fullnewname = fullfile(files_.folder, files_.newname);
    fprintf('Folder:  %s\n', folder);
    for ff = 1:height(files_)
      fprintf('  Rename:  %s --> %s\n', files_.name{ff}, files_.newname{ff});
    end
    confirm = input('Confirm rename (y/n)? ','s');
    if ~isempty(confirm) && confirm(1) == 'y'
      for ff = 1:height(files_)
        movefile(files_.fullname{ff},files_.fullnewname{ff})
      end
      fprintf('Renamed. \n\n');
    else
      fprintf('Skipped. \n\n');
    end
      
  end

end