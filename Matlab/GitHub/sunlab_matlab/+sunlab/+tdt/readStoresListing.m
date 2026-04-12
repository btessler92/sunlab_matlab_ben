function info = readStoresListing(storelist)

  % Older Matlab versions may not have readlines()
  rlfun = which('readlines');
  if isempty(rlfun)
    rlfun = @sunlab.utils.readlines;
  else
%     rlfun = @readlines;
    rlfun = @sunlab.utils.readlines;
  end
  
  info = struct();
  info.StoreListing = {};
  info.Experiment   = '';
  info.Subject      = '';

  storelist = char(storelist);
  if ~exist(storelist,'file') || numel(storelist) < 2
    return;
  end
  
  info.StoreListing = rlfun(storelist);
  if numel(info.StoreListing) >= 2
    info.Experiment = sscanf(info.StoreListing{1},'Experiment: %s');
    info.Subject    = sscanf(info.StoreListing{2},'Subject: %s');
  end
end