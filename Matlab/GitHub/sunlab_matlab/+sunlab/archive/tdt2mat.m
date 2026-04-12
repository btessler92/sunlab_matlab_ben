function [cfgs, data] = tdt2mat(blockpaths)
%% TST2MAT.m
%   tdt2mat()
%   tdt2mat(blockpath)
% Save TDT data into mat format.

persistent lastdir;

VERSION = 'v3.0 2021.1.1';


%% Preparation

% Ask for data path
if isempty(lastdir)
  lastdir = '.';
end

if ~exist('blockpaths', 'var') || isempty(blockpaths)
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir); %uigetdir(lastdir);
  if isempty(blockpaths)
    disp('tdt2mat: Cancelled by user.');
    return;
  end
elseif ischar(blockpaths)
  blockpaths = {blockpaths};
end


%% Process each block
cfgs = cell(1,numel(blockpaths));
data = cell(1,numel(blockpaths));
for ii = 1:numel(blockpaths)
  try
    [cfgs{ii}, data{ii}] = processBlock(blockpaths{ii});
  catch ME
    getReport(ME)
  end
end

disp('All done.');

%%
  function [cfg, data_raw] = processBlock(blkdir)
    lastdir = fileparts(blkdir);
    [cfg, data_raw] = sunlab.tdt.tdt2mat(blkdir);
    
    fname = fullfile(cfg.blockpath,[data_raw.info.blockname,'.mat']);
    disp(['Saving data to "',fname,'" ...']);
    w = whos('data_raw');
    if w.bytes / 2^30 >= 2
      save(fname,'-v7.3','-struct','data_raw');
    else
      save(fname,'-struct','data_raw');
    end
    disp(' ');
  end


end