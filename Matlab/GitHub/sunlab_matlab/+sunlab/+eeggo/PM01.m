function cfgs = PM01(blockpaths)
%% EEGGO.m
%   eeggo()
%   eeggo(blockpath)
% Process EEG

persistent lastdir;

VERSION = 'v1.0 2021.1.14';

%% Preparation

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

cfgs = {};
cc   = 1;
for ii = 1:numel(blockpaths)
  try
    tdtmat = dir(fullfile(blockpaths{ii},'*.mat'));
    for jj = 1:numel(tdtmat)
      cfgs{cc} = processBlock(blockpaths{ii}, tdtmat(jj).name);
      cc = cc + 1;
    end
  catch ME
    getReport(ME)
  end
end

disp('All done.');


%%
  function cfg = processBlock(blkpath, tdtmat)

    figs = struct();
    lastdir = fileparts(blkpath);
    disp(['Processing "',fullfile(blkpath,tdtmat),'" ...']);
    
    %% Load existing config
    
    cfg = sunlab.expcfg.PM01();
    cfg.VERSION = VERSION;
    cfg.blockpath = blkpath;    
    [~,cfg.blockname] = fileparts(tdtmat);

    
    %% Load TDT data

    data_raw = load(fullfile(blkpath,tdtmat));    
    if isfield(data_raw.info,'bank')
      cfg.tdt.raweeg_stream(end) = data_raw.info.bank;
      cfg.tdt.filteredeeg_stream(end) = data_raw.info.bank;
      cfg.blockname = data_raw.info.blockname;
    else
      data_raw.info.mouse = strtok(data_raw.info.blockname,'-_');
    end
    EEG  = cfg.tdt.powermeter_stream;
    STIM = cfg.tdt.stim_wave;
    
    mouse   = data_raw.info.mouse;
    expdate = data_raw.info.blockname(end-12:end-2);
    cfg.expid = [mouse,'_D',expdate];
    
    fs = data_raw.streams.(EEG).fs; 

    %% Analyze stim-driven response
    %  and choose appropriate ipsi CA1 channel for further analysis
    resp_stim = sunlab.eeg.analyze_stimresp( ...
      data_raw.streams.(EEG), data_raw.epocs.(cfg.tdt.stim_train), ...
      data_raw.epocs.(cfg.tdt.stim_pulse), cfg.stimresp.snipsamples__ms);
    resp_stim.blockpath = cfg.blockpath;

    CHANNEL = resp_stim.ipsi_CA1_channel;
    cfg.tdt.ipsi_CA1_channel = CHANNEL;
    fprintf('Selecting Channel %d for analysis ...\n',CHANNEL);

    figs.stimresp = sunlab.eeg.plot_stimresp( ...
      [cfg.expid,': Stimulus-driven response'], ...
      resp_stim);

    
    %% Save output in multiple files

    datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
    if ~exist(datapath,'dir')
      mkdir(datapath)
    end    
    
    disp(['Saving data to "',datapath,'" ...']);
    
    save(fullfile(datapath,'eeggo_config'),'-struct','cfg');
    % save(fullfile(savepath,'data_trong'),'-struct','data_trong');
    save(fullfile(datapath,'resp_stim'),'-struct','resp_stim');


    %% Save plots as fig and jpg

    figpath = fullfile(datapath,'figs');
    if ~exist(figpath,'dir')
      mkdir(figpath);
    end
    
    disp(['Saving data to "',figpath,'" ...']);

    % Save fig files for later use
    print(figs.stimresp,   '-djpeg', '-r300', fullfile(figpath,[cfg.expid,'_Stim_Response']));

    % savefig(figs.eegspec,    fullfile(figpath,'Spectrogram'),            'compact');

    % Save jpg files for quick view
    % print(figs.eegspec,    '-djpeg', '-r300', fullfile(figpath,'Spectrogram'));

    %%
    disp(' ');
    
  end

end