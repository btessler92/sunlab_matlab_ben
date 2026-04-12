function blkdirs = find_running_experiment(rootdir)

  TDX_THRESH_BYTES = 1000;
  TDX_THRESH_DAYS  = 2;

  if ~exist('rootdir','var')
    rootdir = '.';
  end

  % Grab all the tdx files
  tdxfiles = dir(fullfile(rootdir,'**/*.tdx'));
  tdxfiles = struct2table(tdxfiles);
  tdxfiles.date = datetime(tdxfiles.date);
  
  % Zero byte TDX means a running recording or a crashed recording
  bytemask = tdxfiles.bytes < TDX_THRESH_BYTES;
  datemask = days(datetime('today') - dateshift(tdxfiles.date, 'start', 'day')) <= TDX_THRESH_DAYS;
  tdxfiles = tdxfiles(bytemask & datemask,:);
  
  blkdirs = tdxfiles.folder;
  

end