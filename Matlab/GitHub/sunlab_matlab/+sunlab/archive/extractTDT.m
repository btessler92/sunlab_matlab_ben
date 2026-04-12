function [cfgs, data] = extractTDT(blockpaths)
%% TST2MAT.m
%   tdt2mat()
%   tdt2mat(blockpath)
% Save TDT data into mat format.

persistent lastdir;

VERSION = 'v4.1 2021.7.12';


%% Preparation

% Ask for data path
if isempty(lastdir)
  lastdir = '.';
end

if ~exist('blockpaths', 'var') || isempty(blockpaths)
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir); %uigetdir(lastdir);
  if isempty(blockpaths)
    disp('extractTDT: Cancelled by user.');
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
    [thead, tseg] = sunlab.tdt.tdtsplit(blkdir);
    
    % Generate subtitle for videos
    avifiles = dir(fullfile(blkdir,'*.avi'));
    for vv = 1:numel(avifiles)
      [~,subfile] = fileparts(avifiles(vv).name);
      subfile = fullfile(blkdir,[subfile,'.sub']);
      camstr  = avifiles(vv).name(end-7:end-4);
      sunlab.tdt.tdtmat2sub(thead.stores, camstr, subfile);
    end        

    for ss = 1:size(tseg,1)
%       [cfg, data_raw] = sunlab.tdt.tdt2mat(blkdir);

      [cfg, data_raw] = sunlab.tdt.tdt2mat(blkdir, ...
        'HEADERS', thead, 'T1', tseg(ss,1), 'T2', tseg(ss,2));

      if size(tseg,1) > 1
        data_raw.info.segtimes  = tseg;
        data_raw.info.segment   = char('a'+(ss-1));
        data_raw.info.blockname = [data_raw.info.blockname,data_raw.info.segment];
      end

      %% MAT
      fname = fullfile(cfg.blockpath,[data_raw.info.blockname,'.mat']);
      disp(['Saving data to "',fname,'" ...']);
      w = whos('data_raw');
      if w.bytes / 2^30 >= 2
        save(fname,'-v7.3','-struct','data_raw');
      else
        save(fname,'-struct','data_raw');
      end

      %% EDF
      data_raw.epocs  = [];  % SaveEDF is taking too long to process epocs into annotations

      % Order stream fields so that EEG goes first
      % For EDF readers that uses the sampling rate of the first channel as reference
      % (e.g. Brainstorm)
      FF   = fieldnames(data_raw.streams);
      eegF = cellfun(@(x) startsWith(x,'EEG'), FF);
      FF   = [FF(eegF); FF(~eegF)];
      data_raw.streams = orderfields(data_raw.streams, FF);

      edffile = fullfile(blkdir,[data_raw.info.blockname,'.edf']);
      sunlab.tdt.tdtmat2edf(data_raw, edffile);    
    end
    
    disp(' ');
    
  end


end