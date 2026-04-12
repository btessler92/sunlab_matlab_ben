function [matpath, procout] = batch_process(routine, blockpaths, cfg)
%% batch_process.m
%   cfgs = batch_process(@routine, blockpaths, cfg)
% Batch process an EEGGO routine on multiple folder or files blockpaths.

persistent lastdir;

VERSION = 'v4.0 2021.10.18';

%% Preparation
if ~exist('cfg','var')
  cfg = struct();
end

% Ask for data path
if isempty(lastdir)
  lastdir = '.';
end
if ~exist('blockpaths', 'var')
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir);
  if isempty(blockpaths)
    disp('eeggo: Cancelled by user.');
    return;
  end
elseif ischar(blockpaths)
  blockpaths = {blockpaths};
end

matpath = {};
procout = {};
cc      = 1;
for ii = 1:numel(blockpaths)
  if isfile(blockpaths{ii})
    tdtmat = struct();
    [blockpaths{ii}, tdtmat.name] = fileparts(blockpaths{ii});
  else
    tdtmat = dir(fullfile(blockpaths{ii},'*.mat'));
  end
  for jj = 1:numel(tdtmat)
    try
      matpath{cc} = fullfile(blockpaths{ii},tdtmat(jj).name);
      procout{cc} = routine(matpath{cc}, cfg);
      cc = cc + 1;
    catch ME
      getReport(ME)
    end
  end
end
lastdir = fileparts(blockpaths{end});

disp('All done.');

end