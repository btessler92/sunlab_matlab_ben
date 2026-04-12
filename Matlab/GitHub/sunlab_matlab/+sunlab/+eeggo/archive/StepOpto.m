function cfgs = StepOpto(blockpaths)
%% EEGGO.m
%   eeggo()
%   eeggo(blockpath)
% Process EEG

persistent lastdir;

VERSION = 'v3.0 2021.9.27';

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
  if isfile(blockpaths{ii})
    tdtmat = struct();
    [blockpaths{ii}, tdtmat.name] = fileparts(blockpaths{ii});
  else
    tdtmat = dir(fullfile(blockpaths{ii},'*.mat'));
  end
  for jj = 1:numel(tdtmat)
    try
      cfgs{cc} = processBlock(blockpaths{ii}, tdtmat(jj).name);
      cc = cc + 1;
%       close all;
    catch ME
      getReport(ME)
    end
  end
end

disp('All done.');


%%
  function cfg = processBlock(blkpath, tdtmat)

    figs = struct();
    lastdir = fileparts(blkpath);
    disp(['Processing "',fullfile(blkpath,tdtmat),'" ...']);
    
    %% Load existing config
    
    cfg = sunlab.expcfg.StepOpto();
    cfg.VERSION = VERSION;
    cfg.blockpath = blkpath;    
    [~,cfg.blockname] = fileparts(tdtmat);    
   
    
    %% Load TDT data

    data_raw = load(fullfile(blkpath,tdtmat));    
    if isfield(data_raw.info,'bank') && ~isempty(data_raw.info.bank)
      cfg.tdt.raweeg_stream(end) = data_raw.info.bank;
      cfg.tdt.filteredeeg_stream(end) = data_raw.info.bank;
      cfg.blockname = data_raw.info.blockname;
    else
      data_raw.info.mouse = strtok(data_raw.info.blockname,'-_');
    end
    
    mouse = data_raw.info.mouse;
    if strcmp(mouse,'Calib') || strcmp(mouse,'ContW') || strcmp(mouse,'Pulse')
      mouse = data_raw.info.blockname(7:end-14);
      pdur  = 1000*max(data_raw.epocs.Pls_.offset - data_raw.epocs.Pls_.onset);
      margin = max(10,0.1*pdur);
      cfg.eegsnip__ms = [-margin, pdur+margin];
      cfg.eegsnip__ms = round(cfg.eegsnip__ms / 10) * 10;
      cfg.photomsnip__ms = cfg.eegsnip__ms;
    end
    expdate = data_raw.info.blockname(end-12:end-2);
    cfg.expid = [mouse,'_D',expdate];
    
    if isfield(data_raw.info,'bank') && ~isempty(data_raw.info.bank)
      cfg.EEG = ['EEG',data_raw.info.bank];
    elseif isfield(data_raw.streams,'EEG1')
      cfg.EEG = 'EEG1';
    elseif isfield(data_raw.streams,'EEGA')
      cfg.EEG = 'EEGA';
    else
      cfg.EEG = 'PM01';  
    end
    
    expcfgfile = fullfile(blkpath,[cfg.blockname,'_expcfg.ini']);
    if exist(expcfgfile,'file')
      cfgdat = sunlab.utils.ini2struct(expcfgfile);
      cfg.expcfg = cfgdat.expcfg;
    else
      cfg.expcfg.Recording = cfg.blockname;
      cfg.expcfg.Mouse     = mouse;
      if contains(mouse,'Lx') || contains(mouse,'Dx')
        toks = split(mouse,'-');
        cfg.expcfg.LightSource = toks{1};
        cfg.expcfg.DriverPort  = toks{2}(end) - '0';
      elseif ~startsWith(mouse,'OP')
        cfg.expcfg.Mouse = ['OP',mouse];
      end
    end
    P = PropPane(cfg.expcfg, 'Experiment Configuration');
    
    if ~P.isok, return; end
    cfg.expcfg = P.Params;
    sunlab.utils.struct2ini(expcfgfile, struct('expcfg',cfg.expcfg));
    
    
    %% Analyze stim-driven response
    %  and choose appropriate ipsi CA1 channel for further analysis
    power_step = sunlab.eeg.analyze_powerstepping(data_raw, cfg);

    expdesc = sprintf('(%s-Drv%d, Power = %.2f mW @ %d %%)', ...
        cfg.expcfg.LightSource, ...
        cfg.expcfg.DriverPort, ...
        cfg.expcfg.MeasuredPower__mW, ...
        round(cfg.expcfg.MeasuredPower__percent));

    figs.pstep = sunlab.eeg.plot_stepopto( ...
      {[cfg.expid,': Power Stepping Response'], expdesc}, ...
      power_step);
    

    %% Save output in multiple files

    datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
    if ~exist(datapath,'dir')
      mkdir(datapath)
    end    
    
    disp(['Saving data to "',datapath,'" ...']);   
    save(fullfile(datapath,'power_step'), '-struct', 'power_step');
    
    figpath = fullfile(datapath,'figs');
    if ~exist(figpath,'dir')
      mkdir(figpath);
    end
    
    disp(['Saving data to "',figpath,'" ...']);
    print(figs.pstep(1), '-djpeg', '-r300', fullfile(figpath,[cfg.expid,'_oPD_Stepping']));
    if numel(figs.pstep) > 1
      print(figs.pstep(2), '-djpeg', '-r300', fullfile(figpath,[cfg.expid,'_oPD_Stepping_ph']));
    end

    
    %%
    disp(' ');
    
  end

end