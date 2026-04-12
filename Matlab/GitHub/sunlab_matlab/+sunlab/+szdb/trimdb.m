function fout = trimdb(folder, filename)
%% trimdb.m
%   trimdb(folder)
%   trimdb(folder, filename)
% Clears the _dbhistory folder of old files. Rules:
%   1. Keep all files from the past 2 week
%   2. Keep one file per day for the past 2 months
%   3. Keep one file per month for the rest

  if ~exist('filename','var')
    filename = '*';  % Process all files
  end

  fout = {};
  
  allfiles = dir(fullfile(folder,[filename,'_D*']));
  allfiles = struct2table(allfiles);
  if isempty(allfiles), return; end
  
  allfiles.fullfile = fullfile(allfiles.folder,allfiles.name);
  allfiles.db    = string(extractBefore(strtok(allfiles.name,'.'), '_D'));
  
  % Extract file time stamp
  dbts = string(extractAfter(strtok(allfiles.name,'.'), '_D'));
  allfiles.date  = datetime(dbts,'InputFormat','yyyyMMdd_HHmmss');
  allfiles = allfiles(~isnat(allfiles.date),:);  
  
  allfiles.time  = timeofday(allfiles.date);
  allfiles.day   = allfiles.date - allfiles.time;
  allfiles.month = allfiles.day - day(allfiles.day) + 1;

  % extract db name

  % cleanup
  grps = findgroups(allfiles.db);
  for gg = 1:max(grps)
    idx = grps == gg;
    fout{gg} = allfiles(idx,:);
    fout_ = cleanup(fout{gg});
    fout{gg}.Deleted = ~ismember(fout{gg}.name, fout_.name);
  end
  if numel(fout), fout = fout{1}; end

  function fout = cleanup(filetable)
    filetable = sortrows(filetable,'date');
    today     = datetime();
    today     = today - timeofday(today);
    day14     = today - 14;
    month2    = today - 60;
    month2    = month2 - day(month2) + 1;
    
    % Keep 1 file per month for anything older than month2
    file_ = filetable(filetable.day < month2, :);
    grps_ = findgroups(file_.month);
    fout1 = cell(max(grps_),1);
    for kk = 1:max(grps_)
      idx_ = grps_ == kk;
      fout1{kk} = keep1(file_(idx_,:));
    end

    % Keep 1 file per day for anything older than day14
    file_ = filetable(filetable.day >= month2 & filetable.day < day14, :);
    grps_ = findgroups(file_.day);
    fout2 = cell(max(grps_),1);
    for kk = 1:max(grps_)
      idx_ = grps_ == kk;
      fout2{kk} = keep1(file_(idx_,:));
    end
    
    fout = [filetable(filetable.date >= day14, :); cat(1,fout2{:}); cat(1,fout1{:})];
    
    function f1 = keep1(ft)
      ft = sortrows(ft,'date','descend');
      f1 = ft(1,:);
      for ii = 2:height(ft)
%         disp(ft.fullfile{ii});
        delete(ft.fullfile{ii});
      end
    end
        
  end

end