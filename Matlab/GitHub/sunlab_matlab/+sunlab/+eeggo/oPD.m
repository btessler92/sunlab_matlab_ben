function cfg = oPD(matpath, cfg_)
%% oPD.m
%   out = oPD(matpath, cfg)
% Analyse optogenetic population discharge

  VERSION = 'v2.0 2022.1.18';

  %% Calling without input
  if ~exist('matpath','var')
    cfg = sunlab.eeggo.batch_process(@sunlab.eeggo.oPD);
    return;
  end
  

  %% Preparation
  if isstruct(matpath)
    % read blkpath and tdtmat from tdtstruct
%     [blkpath, tdtmat] = fileparts(matpath);
    blkpath = cfg_.blkpath;
    tdtmat  = matpath.info.blockname;
  else
    [blkpath, tdtmat] = fileparts(matpath);
  end

  % Load config
  cfg = sunlab.eeggocfg.oPD();
  cfg.VERSION = VERSION;
  cfg.blockpath = blkpath;    
  [~,cfg.blockname] = fileparts(tdtmat);
  if exist('cfg_','var')
    customcfg = fieldnames(cfg_);
    for ff = 1:numel(customcfg)
      cfg.(customcfg{ff}) = cfg_.(customcfg{ff});
    end
  end

  figs = struct();
  disp(['Processing "',fullfile(blkpath,tdtmat),'" ...']);
  

  %% Load TDT data
  if isstruct(matpath)
    data_raw = matpath;
  else
    data_raw = load(fullfile(blkpath,tdtmat));    
  end
  if isfield(data_raw.info,'bank') && ~isempty(data_raw.info.bank)
    cfg.tdt.raweeg_stream(end) = data_raw.info.bank;
    cfg.tdt.filteredeeg_stream(end) = data_raw.info.bank;
    cfg.blockname = data_raw.info.blockname;
  else
    data_raw.info.mouse = strtok(data_raw.info.blockname,'-_');
  end  
  EEG  = cfg.tdt.raweeg_stream;
  STIM = cfg.tdt.stim_wave;

  mouse   = data_raw.info.mouse;
  expdate = data_raw.info.blockname(end-12:end-2);
  cfg.expid = [mouse,'_D',expdate];

  cfg.tdt.stim_on__sec  = data_raw.epocs.(cfg.tdt.stim_train).onset(1);
  cfg.tdt.stim_off__sec = data_raw.epocs.(cfg.tdt.stim_train).offset(end);


  %% Analyze stim-driven response
  %  and choose appropriate ipsi CA1 channel for further analysis
  resp_stim = sunlab.eeg.analyze_stimresp2(data_raw, cfg);

  figs.stimresp = sunlab.eeg.plot_stimresp2( ...
    [cfg.expid,': Stimulus-driven response'], ...
    resp_stim);


  %% Save output in multiple files

  datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
  if ~exist(datapath,'dir')
    mkdir(datapath)
  end        
  fname = fullfile(datapath,'resp_stim');
  disp(['Saving results to "',fname,'" ...']);    
  save(fname, '-struct', 'resp_stim');

  % Save plots as fig and jpg
  figpath = fullfile(datapath,'figs');
  if ~exist(figpath,'dir')
    mkdir(figpath);
  end    
  fname = fullfile(figpath,[cfg.expid,'_oPD']);
  disp(['Saving plot to "',figpath,'" ...']);
  print(figs.stimresp, '-djpeg', '-r300', fname);


  %%
  disp(' ');
    
  
% %% Preparation
% 
% % Ask for data path
% if isempty(lastdir)
%   lastdir = '.';
% end
% if ~exist('blockpaths', 'var')
%   blockpaths = sunlab.utils.uigetdirMultiSelect(lastdir);
%   if isempty(blockpaths)
%     disp('eeggo: Cancelled by user.');
%     return;
%   end
% elseif ischar(blockpaths)
%   blockpaths = {blockpaths};
% end
% 
% cfgs = {};
% cc   = 1;
% for bb = 1:numel(blockpaths)
%   if isfile(blockpaths{bb})
%     tdtmat = struct();
%     [blockpaths{bb}, tdtmat.name] = fileparts(blockpaths{bb});
%   else  
%     tdtmat = dir(fullfile(blockpaths{bb},'*.mat'));
%   end
%   for jj = 1:numel(tdtmat)
%     try 
%       cfgs{cc} = processBlock(blockpaths{bb}, tdtmat(jj).name);
%       cc = cc + 1;
%     catch ME
%       getReport(ME)
%     end
%   end
% end
% 
% disp('All done.');
% 
% 
% %%
%   function cfg = processBlock(blkpath, tdtmat)
% 
%     figs = struct();
%     lastdir = fileparts(blkpath);
%     disp(['Processing "',fullfile(blkpath,tdtmat),'" ...']);
%     
%     %% Load existing config
%     
%     cfg = sunlab.eeggocfg.oPD();
%     cfg.VERSION = VERSION;
%     cfg.blockpath = blkpath;    
%     [~,cfg.blockname] = fileparts(tdtmat);
% 
%     
%     %% Load TDT data
% 
%     data_raw = load(fullfile(blkpath,tdtmat));    
%     if isfield(data_raw.info,'bank')
%       cfg.tdt.raweeg_stream(end) = data_raw.info.bank;
%       cfg.tdt.filteredeeg_stream(end) = data_raw.info.bank;
%       cfg.blockname = data_raw.info.blockname;
%     else
%       data_raw.info.mouse = strtok(data_raw.info.blockname,'-_');
%     end
%     EEG  = cfg.tdt.raweeg_stream;
%     STIM = cfg.tdt.stim_wave;
%     
%     mouse   = data_raw.info.mouse;
%     expdate = data_raw.info.blockname(end-12:end-2);
%     cfg.expid = [mouse,'_D',expdate];
%     
%     cfg.tdt.stim_on__sec  = data_raw.epocs.(cfg.tdt.stim_train).onset(1);
%     cfg.tdt.stim_off__sec = data_raw.epocs.(cfg.tdt.stim_train).offset(end);
%     
% 
%     %% Analyze stim-driven response
%     %  and choose appropriate ipsi CA1 channel for further analysis
%     resp_stim = sunlab.eeg.analyze_stimresp2(data_raw, cfg);
% 
%     figs.stimresp = sunlab.eeg.plot_stimresp2( ...
%       [cfg.expid,': Stimulus-driven response'], ...
%       resp_stim);
%     
% 
%     %% Save output in multiple files
% 
%     datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
%     if ~exist(datapath,'dir')
%       mkdir(datapath)
%     end        
%     fname = fullfile(datapath,'resp_stim');
%     disp(['Saving results to "',fname,'" ...']);    
%     save(fname, '-struct', 'resp_stim');
%     
%     % Save plots as fig and jpg
%     figpath = fullfile(datapath,'figs');
%     if ~exist(figpath,'dir')
%       mkdir(figpath);
%     end    
%     fname = fullfile(figpath,[cfg.expid,'_oPD']);
%     disp(['Saving plot to "',figpath,'" ...']);
%     print(figs.stimresp, '-djpeg', '-r300', fname);
% 
%     
%     %%
%     disp(' ');
%     
%   end
% 
% end