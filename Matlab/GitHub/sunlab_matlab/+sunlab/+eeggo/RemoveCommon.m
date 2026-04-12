function cfg = RemoveCommon(matpath, cfg_)
%% RemoveCommon.m
%   out = RemoveCommon(matpath, cfg)
% Remove common signal from data.

  VERSION = 'v1.2, 2023.12.14';

  %% Preparation

  if isstruct(matpath)
    blkpath = char(cfg_.blkpath);
    tdtmat  = char(matpath.info.blockname);
  else
    [blkpath, tdtmat] = fileparts(matpath);
  end

  % Load config
  cfg = sunlab.eeggocfg.RemoveCommon();
  cfg.VERSION = VERSION;
  cfg.blockpath = blkpath;    
  [~,cfg.blockname] = fileparts(tdtmat);
  customcfg = fieldnames(cfg_);
  for ff = 1:numel(customcfg)
    cfg.(customcfg{ff}) = cfg_.(customcfg{ff});
  end

  disp(['Identifying common-mode EEG signal in "',fullfile(blkpath,tdtmat),'" ...']);

  %% Load TDT data
  if isstruct(matpath)
    data_raw = matpath;
  else
    data_raw = load(fullfile(blkpath,tdtmat));    
  end
  if isfield(data_raw.info,'bank') && ~isempty(data_raw.info.bank)
    cfg.blockname = data_raw.info.blockname;
  end
  
  %% Process data
  Stores = fieldnames(data_raw.streams);
  EEG    = Stores(startsWith(Stores,'EEG') | startsWith(Stores,'Raw'));
  rmstruct = struct();

  for ff = 1:numel(EEG)
    [chs, nsamp] = size(data_raw.streams.(EEG{ff}).data);

    rmstruct.(EEG{ff}) = struct();
    if isfield(cfg,'ExcludePC1')
      rmstruct.(EEG{ff}).ExcludePC1 = cfg.ExcludePC1;
    end

    % Consider only the stim period if stim exists
    ts   = (0:nsamp-1) / data_raw.streams.(EEG{ff}).fs;
    stim = zeros(size(ts));
    if isfield(data_raw.epocs,'Brst')
      for ss = 1:numel(data_raw.epocs.Brst.onset)
        stim(ts >= data_raw.epocs.Brst.onset(ss) & ts <= data_raw.epocs.Brst.offset(ss)) = 1;
      end    
      rmstruct.(EEG{ff}).SampleWeights = stim + eps;
    elseif isfield(data_raw.epocs,'Pls_')
      for ss = 1:numel(data_raw.epocs.Pls_.onset)
        stim(ts >= data_raw.epocs.Pls_.onset(ss) & ts <= data_raw.epocs.Pls_.onset(ss)+0.1) = 1;
      end  
      rmstruct.(EEG{ff}).SampleWeights = stim + eps;
    end      

    % Consider only the first 2 channels for a 3ch implant
    if chs == 2
      rmstruct.(EEG{ff}).SignalChans = 1:2;

    % Consider only the first 4 channels for a 6ch implant
    elseif chs == 6
      rmstruct.(EEG{ff}).SignalChans = 1:4;

    % Consider only the first 10 channels for a 12ch implant
    elseif chs == 12
      rmstruct.(EEG{ff}).SignalChans = 1:10;
    end

    % Reduce load on PCA by sub-sampling if data greater than 5,000,000
    if size(data_raw.streams.(EEG{ff}).data,2) > 5000000
      rmstruct.(EEG{ff}).SampleSteps = ceil(size(data_raw.streams.(EEG{ff}).data,2) / 5000000);
      rmstruct.(EEG{ff}).SampleSteps = min(rmstruct.(EEG{ff}).SampleSteps,24);
    end
    % rmstruct.(EEG{ff})

    % Remove common signal
    [cfg.cleandata.(EEG{ff}), rmstruct.(EEG{ff}).pcaout] = ...
        sunlab.eeg.remove_common_signal(data_raw.streams.(EEG{ff}).data, rmstruct.(EEG{ff}));
      
    cfg.commonsig.(EEG{ff}) = rmstruct.(EEG{ff}).pcaout.CommonSig;
    if ~cfg.save_fullpca
      rmstruct.(EEG{ff}).pcaout.SCORE_common = rmstruct.(EEG{ff}).pcaout.SCORE(:,rmstruct.(EEG{ff}).pcaout.CommonPC);
      rmstruct.(EEG{ff}).pcaout.SCORE     = [];
      rmstruct.(EEG{ff}).pcaout.CommonSig = [];
      rmstruct.(EEG{ff}).SampleWeights    = [];
    end

  end
  cfg.rmstruct = rmstruct;

  %% Save output in multiple files
  if cfg.save_output
    datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
    if ~exist(datapath,'dir')
      mkdir(datapath)
    end    

    disp(['Saving data to "',datapath,'" ...']);   
    save(fullfile(datapath,'rm_common'), 'cfg', 'rmstruct');

    %% Overwrite mat/edf files
    if cfg.save_overwrite
      EEG = fieldnames(rm_common.cleandata);
      for ff = 1:numel(EEG)
        data_bank.streams.(EEG{ff}).data = ...
          [rm_common.cleandata.(EEG{ff}); 
           rm_common.commonsig.(EEG{ff})];
        data_bank.streams.(EEG{ff}).rmcommon = true;
      end    
      sunlab.tdt.save_tdtmat(data_raw, cfg.blockpath); 
    end
  end

  %%
  disp(' ');
    
end