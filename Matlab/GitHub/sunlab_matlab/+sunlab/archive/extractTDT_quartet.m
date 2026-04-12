function cfgs = extractTDT_quartet(blockpaths)
%% TDT2MAT_duet.m
%   tdt2mat_duet()
%   tdt2mat_duet(blockpath)
% Save TDT data into mat format for dual-animal recordings.

persistent lastdir;

VERSION = 'v4.3 2021.7.25';


%% Preparation

% Ask for data path
if isempty(lastdir)
  lastdir = '.';
end

if ~exist('blockpaths', 'var') || isempty(blockpaths)
  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir); %uigetdir(lastdir);
  if isempty(blockpaths)
    disp('extractTDT_duet: Cancelled by user.');
    return;
  end
elseif ischar(blockpaths)
  blockpaths = {blockpaths};
end


%% Process each block
cfgs = cell(1,numel(blockpaths));
for ii = 1:numel(blockpaths)
  try
    cfgs{ii} = processBlock(blockpaths{ii});
  catch ME
    getReport(ME)
  end
end

disp('All done.');

%%
  function cfg = processBlock(blkdir)
    lastdir = fileparts(blkdir);
    [thead, tseg] = sunlab.tdt.tdtsplit(blkdir, 5*3600);
    
    % FIXME: no checks to see if this is a real quartet file

    % Generate subtitle for videos
    avifiles = dir(fullfile(blkdir,'*.avi'));
    for vv = 1:numel(avifiles)
      [~,subfile] = fileparts(avifiles(vv).name);
      subfile = fullfile(blkdir,[subfile,'.sub']);
      camstr  = avifiles(vv).name(end-7:end-4);
      sunlab.tdt.tdtmat2sub(thead.stores, camstr, subfile);
    end        
    
    % Extract to smaller record segments as necessary
    cfg = cell(size(tseg,1),1);
    has_segs = size(tseg,1) > 1;
    for ss = 1:size(tseg,1)
      if has_segs
        suffix = char('a'+(ss-1));
      else
        suffix = '';
      end
      cfg{ss} = processSeg(blkdir, thead, tseg(ss,:), suffix);
    end
    cfg = cfg{1};

    disp(' ');    
        
  end


end


function cfg = processSeg(blkdir, thead, tseg, suffix)

  [cfg, data_raw] = sunlab.tdt.tdt2mat(blkdir, ...
    'HEADERS', thead, 'T1', tseg(1), 'T2', tseg(2));

  if ~isempty(suffix)
    data_raw.info.segtimes  = tseg;
    data_raw.info.segment   = suffix;
    data_raw.info.blockname = [data_raw.info.blockname,data_raw.info.segment];
  end

  FF   = fieldnames(data_raw.streams);
  eegF = cellfun(@(x) startsWith(x,'EEG'), FF);
  FF   = [FF(eegF); FF(~eegF)];
  data_raw.streams = orderfields(data_raw.streams, FF);

  w = whos('data_raw');
  saveV73 = w.bytes / 2^30 >= 8;

  % Loop through banks one-by-one to conserve memory usage
  BANKS = 'ABCD';
  for bb = 1:numel(BANKS)
    data_bank = sunlab.tdt.dat2quartet1(data_raw, BANKS(bb));
    if ~strcmp(data_bank.info.mouse,'000')

      % save MAT
      matfile = fullfile(blkdir,[data_bank.info.blockname,'.mat']);
      if saveV73
        disp(['Saving data to "',matfile,'" ...']);
        save(matfile,'-v7.3','-struct','data_bank');
      else
        disp(['Saving data to "',matfile,'" ...']);
        save(matfile,'-struct','data_bank');
      end

      % saveEDF
      data_bank.epocs  = [];  % SaveEDF is taking too long to process epocs into annotations
      edffile = fullfile(blkdir,[data_bank.info.blockname,'.edf']);
      sunlab.tdt.tdtmat2edf(data_bank, edffile);

    end
  end
end