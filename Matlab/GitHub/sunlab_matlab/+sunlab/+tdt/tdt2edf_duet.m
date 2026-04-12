function [cfgs, data] = tdt2edf_duet(blockpaths)
% TDT2EDF.m
%   tdt2edf()
%   tdt2edf(blockpaths)
% Converts data in TDT block folder to EDF file.

persistent lastdir;

VERSION = 'v1.1 2020.12.9';


%% Preparation

if isempty(lastdir)
  lastdir = '.';
end

if ~exist('blockpaths', 'var') || isempty(blockpaths)
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir); %uigetdir(lastdir);
  if isempty(blockpaths)
    disp('tdt2edf: Cancelled by user.');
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
    data_raw.epocs  = [];  % SaveEDF is taking too long to process epocs into annotations

    % Order stream fields so that EEG goes first
    % For EDF readers that uses the sampling rate of the first channel as reference
    % (e.g. Brainstorm)
    FF   = fieldnames(data_raw.streams);
    eegF = cellfun(@(x) startsWith(x,'EEG'), FF);
    FF   = [FF(eegF); FF(~eegF)];
    data_raw.streams = orderfields(data_raw.streams, FF);
    
    % separate duet data
    [data_raw_A, data_raw_B] = sunlab.tdt.dat2duet(data_raw);

    % convert to EDF
    edffileA = fullfile(blkdir,[data_raw_A.info.blockname,'.edf']);
    edffileB = fullfile(blkdir,[data_raw_B.info.blockname,'.edf']);
    disp(['Saving data to "',edffileA,'" ...']);
    sunlab.tdtmat2edf(data_raw_A, edffileA);    
    disp(['Saving data to "',edffileB,'" ...']);
    sunlab.tdtmat2edf(data_raw_B, edffileB);    
    disp(' ');    
    
  end


end