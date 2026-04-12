function [cfgs, data] = tdt2mat_duet(blockpaths)
%% TST2MAT_duet.m
%   tdt2mat_duet()
%   tdt2mat_duet(blockpath)
% Save TDT data into mat format for dual-animal recordings.

persistent lastdir;

VERSION = 'v1.0 2020.12.24';


%% Preparation

% Ask for data path
if isempty(lastdir)
  lastdir = '.';
end

if ~exist('blockpaths', 'var') || isempty(blockpaths)
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir); %uigetdir(lastdir);
  if isempty(blockpaths)
    disp('tdt2mat_duet: Cancelled by user.');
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
    
    % FIXME: no checks to see if this is a real duet file
    [cfg, data_raw] = sunlab.tdt.tdt2mat(blkdir);
        
    % separate duet data
    [data_raw_A, data_raw_B] = sunlab.tdt.dat2duet(data_raw);
    
    fileA = fullfile(blkdir,[data_raw_A.info.blockname,'.mat']);
    fileB = fullfile(blkdir,[data_raw_B.info.blockname,'.mat']);
    disp(['Saving data to "',fileA,'" ...']);
    save(fileA,'-struct','data_raw_A');
    disp(['Saving data to "',fileB,'" ...']);
    save(fileB,'-struct','data_raw_B');
    disp(' ');
  end


end