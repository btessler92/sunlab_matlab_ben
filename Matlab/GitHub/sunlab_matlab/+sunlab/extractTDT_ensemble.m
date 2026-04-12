function tdtcfgs = extractTDT_ensemble(blockpaths, cfg_)
%% extractTDT_ensemble.m
%   extractTDT_ensemble()
%   extractTDT_ensemble(blockpath)
%   extractTDT_ensemble(blockpath, cfg)
% Save TDT data into mat format for ensemble-animal recordings.
%
% Configuration options:
%   savepaths
%   save_edf
%   save_raw
%   save_nostreamdata
%   split_long
%   split_time__sec
%   cleaneeg
%   rm_xtalk

persistent lastdir;

VERSION = 'v8.6, 2025.6.28';

cfg = struct();
cfg.savepaths          = [];
cfg.deferred.raweeg    = true;
cfg.deferred.filteeg   = true;
cfg.deferred.demodphtm = true;
cfg.deferred.rawphtm   = true;
cfg.deferred.allother  = true;
cfg.split_long         = true;
cfg.split_time__sec    = 6*3600;
cfg.cleaneeg           = false;
cfg.rm_xtalk           = true;

% Ask for data path
if ~exist('blockpaths', 'var') || isempty(blockpaths)
  if isempty(lastdir)
    lastdir = '.';
  end

  blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir); %uigetdir(lastdir);
  if isempty(blockpaths)
    disp('extractTDT_ensemble: Cancelled by user.');
    return;
  end
elseif ischar(blockpaths)
  blockpaths = {blockpaths};
end

% Config struct supplied
if exist('cfg_','var')
  FF = fieldnames(cfg_);
  for ff = 1:numel(FF), cfg.(FF{ff}) = cfg_.(FF{ff}); end
end

if ~cfg.split_long
  cfg.split_time__sec = Inf;
end

if isempty(cfg.savepaths)
  cfg.savepaths = blockpaths;
elseif ischar(cfg.savepaths)
  cfg.savepaths = {cfg.savepaths};
end
  


%% Process each block
tdtcfgs = cell(1,numel(blockpaths));
for ii = 1:numel(blockpaths)
  try
    tdtcfgs{ii} = processBlock(blockpaths{ii}, cfg.savepaths{ii});
  catch ME
    getReport(ME)
  end
end

disp('All done.');

%%
  function tdtcfg = processBlock(blkdir, savedir)
    lastdir = fileparts(blkdir);
    
    % Determine ensemble size and mouse ID
    [~,blkname] = fileparts(blkdir);
    [mouse, ensemble] = sunlab.tdt.getMouse(blkname);
    
    % Extract TDT head and determine segmentation needs    
    [thead, tseg]  = sunlab.tdt.tdtsplit(blkdir, cfg.split_time__sec);
    thead.mouse    = mouse;
    thead.ensemble = ensemble;

    % % % if cleaneeg flag not defined, clean only if ...
    % % if isnan(cfg.cleaneeg)
    % % end

    % Ignore file splitting if there is no EEG recording
    FF = fieldnames(thead.stores);
    if ~any(startsWith(FF,'EEG') | startsWith(FF,'Raw'))
      tseg = [0 0];
    end
    thead.tseg = tseg;
    tseg
    
    storelist = fullfile(blkdir,'StoresListing.txt');
    thead.storeinfo = sunlab.tdt.readStoresListing(storelist);   

    % Generate subtitle for videos
    generateVidSub(blkdir, thead);
    
    % Extract to smaller record segments as necessary
    tdtcfg = struct('blkdir',blkdir,'thead',thead);    
    tdtcfg.processSeg = cell(size(tseg,1),1);
    has_segs = size(tseg,1) > 1;
    for ss = 1:size(tseg,1)
      if has_segs
        suffix = char('a'+(ss-1));
      else
        suffix = '';
      end
      tdtcfg.processSeg{ss} = processSeg(blkdir, thead, tseg(ss,:), suffix, savedir, cfg);
    end
    % tdtcfg = tdtcfg{1};

    disp(' ');    
        
  end


end


function generateVidSub(blkdir, thead)
  % Generate subtitle for videos
  avifiles = dir(fullfile(blkdir,'*.avi'));
  for vv = 1:numel(avifiles)
    [~,subfile] = fileparts(avifiles(vv).name);
    subfile = fullfile(blkdir,[subfile,'.sub']);
    camstr  = avifiles(vv).name(end-7:end-4);
    sunlab.tdt.tdtmat2sub(thead.stores, camstr, subfile);
  end            
end


function tdtcfg = processSeg(blkdir, thead, tseg, suffix, savedir, cfg)

  % Loop through banks one-by-one to conserve memory usage
  switch thead.ensemble
    case "quartet"
      BANKS = 'ABCD';
    case "duet"
      BANKS = 'AB';
    otherwise
      BANKS = ' ';
  end
  
  tdtcfg = cell(1,numel(BANKS));
  for bb = 1:numel(BANKS)

    %% Setting for extraction

    if endsWith(thead.mouse(bb),"000")
      continue;
    elseif BANKS(bb) == ' '
      Stores = structfun(@(x) x.name, thead.stores, 'UniformOutput', false);
      Stores = struct2cell(Stores);
    else
      Stores = sunlab.tdt.filterHeaderStores(thead, BANKS(bb), thead.storeinfo.Experiment);
%       BANKS(bb)
%       thead_.stores
    end
    
    % Identified deferred data streams
    Stores_       = strrep(Stores,'/','_');
    streammask    = cellfun(@(x) strcmp(thead.stores.(x).typeStr,'streams'), Stores_, 'UniformOutput', true);
    StreamStores  = struct();
    StreamStores.all        = Stores(streammask);
    StreamStores.raweeg     = StreamStores.all(startsWith(StreamStores.all,'Raw'));
    StreamStores.filteeg    = StreamStores.all(startsWith(StreamStores.all,'EEG'));
    StreamStores.rawphtm    = StreamStores.all(startsWith(StreamStores.all,'Fi'));
    StreamStores.demodphtm  = StreamStores.all(startsWith(StreamStores.all,{'Isb','IG','IR','GCa','RCa'}));
    StreamStores.other      = setdiff(StreamStores.all, [StreamStores.raweeg; StreamStores.filteeg; StreamStores.rawphtm; StreamStores.demodphtm]);
    
    ExtractStores = {};
    if ~cfg.deferred.raweeg || cfg.cleaneeg
      ExtractStores = [ExtractStores; StreamStores.raweeg];
    end
    if ~cfg.deferred.filteeg
      ExtractStores = [ExtractStores; StreamStores.filteeg];
    end
    if ~cfg.deferred.rawphtm || cfg.rm_xtalk
      ExtractStores = [ExtractStores; StreamStores.rawphtm];
    end
    if ~cfg.deferred.demodphtm || cfg.rm_xtalk
      ExtractStores = [ExtractStores; StreamStores.demodphtm];
    end
    if ~cfg.deferred.allother
      ExtractStores = [ExtractStores; StreamStores.other];
    end
    
    DeferredStores = setdiff(StreamStores.all, ExtractStores);
    Stores = setdiff(Stores, DeferredStores);
    
    
    %% Extract TDT data
    [tdtcfg_, data_bank] = sunlab.tdt.tdt2mat(blkdir, ...
      'HEADERS', thead, 'STORE', Stores, 'T1', tseg(1), 'T2', tseg(2));
    data_bank.tdtheader = thead;  
    tdtcfg_.thead  = thead;
    tdtcfg_.Stores = Stores;
    tdtcfg_.DeferredStores = DeferredStores;
    tdtcfg_.tseg   = tseg;
    tdtcfg_.mouse = char(thead.mouse(bb));
    tdtcfg_.bank  = strip(BANKS(bb));
    
    if isempty(data_bank.streams)
      data_bank.streams = struct();
    end

    %% Update Mouse ID and Bank and align other information
    data_bank.info.mouse = char(thead.mouse(bb));
    data_bank.info.bank  = strip(BANKS(bb));
    if thead.ensemble ~= "solo"
      expdate = split(data_bank.info.blockname,'-');
      data_bank.info.blockname = [data_bank.info.mouse, data_bank.info.bank, ...
        '-',expdate{end-1},'-',expdate{end}];
    end
    data_bank.info.blockdir = blkdir;

    % Update segment info
    if ~isempty(suffix)
      data_bank.info.segtimes  = thead.tseg;
      data_bank.info.segment   = suffix;
      data_bank.info.blockname = [data_bank.info.blockname,data_bank.info.segment];
    end
    tdtcfg_.segment   = suffix;
    tdtcfg_.blockname = data_bank.info.blockname;

    % Restore all epoc data irrespective of segment (except Cam1 Cam2)
    epfields = fieldnames(data_bank.epocs);
    epfields = epfields(~startsWith(epfields,'Cam'));
    for ff = 1:numel(epfields)
      data_bank.epocs.(epfields{ff}).onset  = thead.stores.(epfields{ff}).onset';
      data_bank.epocs.(epfields{ff}).offset = thead.stores.(epfields{ff}).offset';
      data_bank.epocs.(epfields{ff}).data   = thead.stores.(epfields{ff}).data';
    end

    % Keep all scalar data irrespective of segment
    if ~isempty(data_bank.scalars)
      scfields = fieldnames(data_bank.scalars);
      for ff = 1:numel(scfields)
        scdat = table(thead.stores.(scfields{ff}).ts', thead.stores.(scfields{ff}).chan', thead.stores.(scfields{ff}).data', ...
          'VariableNames',{'ts','chan','data'});
        scdat = sortrows(scdat, {'ts','chan'});
        ts    = unique(thead.stores.(scfields{ff}).ts);      
        data_bank.scalars.(scfields{ff}).ts   = ts;
        data_bank.scalars.(scfields{ff}).data = reshape(scdat.data,[],numel(ts));
      end
    end
    
    % Kindling protocol hack
    if contains(data_bank.info.Experiment,{'Kindling','KiPh'})
      if ~isfield(data_bank.epocs,'Pls_')
        if isfield(data_bank.epocs,'TR3_')
          data_bank.epocs.Pls_ = data_bank.epocs.TR3_;
        elseif isfield(data_bank.streams,'Wav1')
          onset  = find(diff(data_bank.streams.Wav1.data) > 0)';
          offset = find(diff(data_bank.streams.Wav1.data) < 0)';
          data_bank.epocs.Pls_ = struct();
          data_bank.epocs.Pls_.name     = 'Wav1';
          data_bank.epocs.Pls_.onset    = onset  / data_bank.streams.Wav1.fs;
          data_bank.epocs.Pls_.offset   = offset / data_bank.streams.Wav1.fs;
          data_bank.epocs.Pls_.type     = 'onset';
          data_bank.epocs.Pls_.typeStr  = 'epocs';
          data_bank.epocs.Pls_.typeNum  = 2;
          data_bank.epocs.Pls_.data     = data_bank.streams.Wav1.data(onset+1)';
          data_bank.epocs.Pls_.dform    = nan;
          data_bank.epocs.Pls_.size     = nan;
        end
      end
      if ~isfield(data_bank.epocs,'Brst') && isfield(data_bank.epocs,'TR1_')
        data_bank.epocs.Brst = data_bank.epocs.TR1_;
      end
    end
    
    % Combine closely spaced Bursts (FlexiPhOpto hack)
    if isfield(data_bank.epocs, 'Brst')
      nbrst   = min(numel(data_bank.epocs.Brst.onset), numel(data_bank.epocs.Brst.offset));
      onidx   = 2:nbrst;
      offidx  = 1:nbrst-1;
      brstsep = data_bank.epocs.Brst.onset(onidx) - data_bank.epocs.Brst.offset(offidx);
      closebrst = brstsep < 10; % seconds
      if any(closebrst)
        data_bank.epocs.Brst0 = data_bank.epocs.Brst;
        data_bank.epocs.Brst.onset(onidx(closebrst))   = [];
        data_bank.epocs.Brst.offset(offidx(closebrst)) = [];
        data_bank.epocs.Brst.data = (1:numel(data_bank.epocs.Brst.onset))';
      end
    end        
    
    %% Automated data processing

    DeferredOrgData = {};

    % Remove photometry crosstalk
    if cfg.rm_xtalk

      data_bank = sunlab.mufix.rmCrosstalk_tdtmat(data_bank);

      if cfg.deferred.rawphtm
        DeferredStores = [DeferredStores; StreamStores.rawphtm];
      end
      
      if cfg.deferred.demodphtm
        try  % lazy way to deal with no photometry case
          DeferredOrgData = [DeferredOrgData; phmap.StoreName];
        end
      end      
    end
        
    % Re-filter EEG
    raweeg  = StreamStores.raweeg;
    filteeg = strrep(raweeg,'Raw','EEG');
    if cfg.cleaneeg

      cfg_ = struct();
      cfg_.SlidingWinLength = 2;
      cfg_.SlidingWinStep   = 2;
      cfg_.Bandwidth        = 2;        

      for gg = 1:numel(raweeg)
        cleandat = sunlab.eeg.cleaneeg(data_bank.streams.(raweeg{gg}), cfg_);
        % filteeg  = strrep(raweeg{gg},'Raw','EEG');
        if ~isfield(data_bank.streams,filteeg{gg})
          data_bank.streams.(filteeg{gg})      = data_bank.streams.(raweeg{gg});
          data_bank.streams.(filteeg{gg}).name = filteeg{gg};
          data_bank.streams.(filteeg{gg}).data = [];
        end
        data_bank.streams.(filteeg{gg}).orgdata      = data_bank.streams.(filteeg{gg}).data;
        data_bank.streams.(filteeg{gg}).data         = cleandat.data;
        data_bank.streams.(filteeg{gg}).cleaneeg_cfg = cleandat.cleaneeg_cfg;
  
        nsamp  = round(data_bank.streams.(raweeg{gg}).fs);
        delays = finddelay(data_bank.streams.(raweeg {gg}).data(:,nsamp + (1:nsamp))', ...
                           data_bank.streams.(filteeg{gg}).data(:,nsamp + (1:nsamp))');
        D.(filteeg{gg}).raw_delay__n = median(delays);
      end

      if cfg.deferred.filteeg
        DeferredOrgData = [DeferredOrgData; filteeg];
        DeferredStores(ismember(DeferredStores,filteeg)) = [];
      end
      
      if cfg.deferred.raweeg
        DeferredStores = [DeferredStores; raweeg];
      end 

    else

      % Estimates time delay
      raweeg  = StreamStores.raweeg;
      filteeg = strrep(raweeg,'Raw','EEG');
      for gg = 1:numel(raweeg)
      [~, data_] = sunlab.tdt.tdt2mat(blkdir, ...
        'HEADERS', thead, 'STORE', [raweeg; filteeg], 'T1', tseg(1), 'T2', tseg(1)+3);
      end
      
      for gg = 1:numel(raweeg)
        nsamp  = round(data_.streams.(raweeg{gg}).fs);
        delays = finddelay(data_.streams.(raweeg {gg}).data(:,nsamp + (1:nsamp))', ...
                           data_.streams.(filteeg{gg}).data(:,nsamp + (1:nsamp))');
        D.(filteeg{gg}).raw_delay__n = median(delays);
      end

    end

    
    

    %% Add instructions for deferred data extraction
    for ff = 1:numel(DeferredStores)
      data_bank.streams.(DeferredStores{ff}) = thead.stores.(DeferredStores{ff});
      data_bank.streams.(DeferredStores{ff}).ts   = [];
      data_bank.streams.(DeferredStores{ff}).data = [];
      data_bank.streams.(DeferredStores{ff}).chan = [];
      data_bank.streams.(DeferredStores{ff}).getstreamdata = sprintf('Call sunlab.tdt.getstreamdata(tdtmat, "%s") to extract data.', DeferredStores{ff});
    end

    for ff = 1:numel(DeferredOrgData)
      data_bank.streams.(DeferredOrgData{ff}).orgdata = thead.stores.(DeferredOrgData{ff});
      data_bank.streams.(DeferredOrgData{ff}).orgdata.getstreamdata = sprintf('Call sunlab.tdt.getstreamdata(tdtmat, "%s") to extract data.', DeferredStores{ff});
    end

    % Assign delays
    for ff = 1:numel(filteeg)
      data_bank.streams.(filteeg{ff}).raw_delay__n = D.(filteeg{ff}).raw_delay__n;
    end
    

    %% Save output
    sunlab.tdt.save_tdtmat(data_bank, savedir);
    tdtcfg_.info = data_bank.info;
    tdtcg_.cfg  = cfg;
    tdtcfg{bb} = tdtcfg_;
    

  end
end