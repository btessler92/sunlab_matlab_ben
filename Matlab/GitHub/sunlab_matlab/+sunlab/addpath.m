function oldpaths = addpath(flag_save)
  oldpaths = path;
  mpath = fileparts(mfilename('fullpath'));
  addpath(fullfile(mpath,'icons'))
  addpath(fullfile(mpath,'utils'))
  addpath(fullfile(mpath,'utils','cleanline'))
  addpath(fullfile(mpath,'uitools'))
  addpath(fullfile(mpath,'..'))
  addpath(fullfile(mpath,'..','TDTSDK','TDTbin2mat'))
  if exist('flag_save','var') && flag_save
    savepath();
  end
end
