function cfg = PowerStep(matpath, cfg_)
%% PowerStep.m
%   out = PowerStep(matpath, cfg)
% Apply PowerStep analysis on tdtmat file

  VERSION = 'v4.14 2024.2.6';
  RECINFO_FIELDS  = {'Recording','Mouse','ExpProtocol','StimProtocol','ExpNotes','ReviewTag'};
  OPTOINFO_FIELDS = {'LightSource','DriverPort','MaxPower__mA','MeasuredPower__percent','MeasuredPower_as_displayed__mW','PowerMode','PulsePeriod__ms','PulseDutyCycle__percent'};

  %% Calling without input
  if ~exist('matpath','var')
    [matpath, cfg] = sunlab.eeggo.batch_process(@sunlab.eeggo.PowerStep);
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
  cfg = sunlab.eeggocfg.PowerStep();
  cfg.VERSION = VERSION;
  cfg.blockpath = blkpath;    
  [~,cfg.blockname] = fileparts(tdtmat);
  if exist('cfg_','var')
    customcfg = fieldnames(cfg_);
    for ff = 1:numel(customcfg)
      cfg.(customcfg{ff}) = cfg_.(customcfg{ff});
    end
  end

  if ~isfield(cfg,'popupmode')
    cfg.popupmode = 'all';
  end
  
  figs = struct();
  disp(['Processing "',fullfile(blkpath,tdtmat),'" ...']);

  %% Load TDT data
  if isstruct(matpath)
    data_raw = matpath;
  else
    data_raw = load(fullfile(blkpath,tdtmat));    
    sfields  = fieldnames(data_raw.streams);
    rqdata   = startsWith(sfields, {'EEG','GC','RC','IG','IR','Wav','Lux'});
    data_raw = sunlab.tdt.getstreamdata(data_raw, sfields(rqdata));
  end
  cfg.matpath = matpath;
  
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
  cfg.expid = ['EXP_',mouse,'_D',expdate];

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
  cfg.expcfg = getExpCfg(expcfgfile, cfg);
  if ~isstruct(cfg.expcfg), cfg = cfg.expcfg; return; end
  
  % tidy up and save
  cfg.eegsnip__ms    = [cfg.expcfg.PowerStepConfig.EEG_Snip_Start__ms,        cfg.expcfg.PowerStepConfig.EEG_Snip_End__ms];
  cfg.photomsnip__ms = [cfg.expcfg.PowerStepConfig.Photometry_Snip_Start__ms, cfg.expcfg.PowerStepConfig.Photometry_Snip_End__ms];
  cfg.expcfg = rmfield(cfg.expcfg, 'PowerStepConfig');
  sunlab.utils.struct2ini(expcfgfile, cfg.expcfg);

  %% Common signal removal
  if cfg.rm_commonsig
    rm_common  = sunlab.eeggo.RemoveCommon(data_raw, ...
      struct('ExcludePC1', 1, 'blkpath', blkpath, 'save_output', false));
    EEG = fieldnames(rm_common.cleandata);
    for ff = 1:numel(EEG)
      data_raw.streams.(EEG{ff}).data = ...
        [rm_common.cleandata.(EEG{ff}); 
         rm_common.commonsig.(EEG{ff})];
      data_raw.streams.(EEG{ff}).rmcommon = true;
    end            
  end

  %% Analyze stim-driven response
  %  and choose appropriate ipsi CA1 channel for further analysis
  cfg.expcfg.OptostimInfo = renameStructField(cfg.expcfg.OptostimInfo, 'MeasuredPower_as_displayed__mW', 'MeasuredPower__mW');
  power_step = sunlab.eeg.analyze_powerstepping(data_raw, cfg);

  expdesc = sprintf('(%s-Drv%d, Power = %.2f mW @ %d %%)', ...
      cfg.expcfg.OptostimInfo.LightSource, ...
      cfg.expcfg.OptostimInfo.DriverPort, ...
      cfg.expcfg.OptostimInfo.MeasuredPower__mW, ...
      round(cfg.expcfg.OptostimInfo.MeasuredPower__percent));

  figs.pstep = sunlab.eeg.plot_powerstep( ...
    {[cfg.expid,': Power Stepping Response'], expdesc}, ...
    power_step);


  %% Save output in multiple files

  datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
  if ~exist(datapath,'dir')
    mkdir(datapath)
  end    

  disp(['Saving data to "',datapath,'" ...']);   
  save(fullfile(datapath,'power_step'), '-struct', 'power_step');

  %%
  disp(' ');
   
  
  function expcfg = getExpCfg(expcfgfile, cfg)

    if exist(expcfgfile,'file')
      expcfg_ = sunlab.utils.ini2struct(expcfgfile);
      if ~isfield(expcfg_,'OptostimInfo')  % convert legacy format
        expcfg = struct();
        expcfg.ExpInfo      = sunlab.utils.extractStruct(expcfg_.expcfg, RECINFO_FIELDS);
        expcfg.OptostimInfo = sunlab.utils.extractStruct(expcfg_.expcfg, OPTOINFO_FIELDS);      
        expcfg.ExpInfo.StimProtocol = 'PowerStep';
        expcfg.OptostimInfo.MeasuredPower_as_displayed__mW = expcfg_.expcfg.MeasuredPower__mW;
        expcfg.OptostimInfo.PowerMode = 'Continuous';
      else
        expcfg = expcfg_;
        if strcmp(cfg.popupmode,'new_only'), return; end
      end
    else
      expcfg = cfg.expcfg;
      expcfg.ExpInfo.Recording    = cfg.blockname;
      expcfg.ExpInfo.Mouse        = mouse;
      expcfg.ExpInfo.ExpProtocol  = data_raw.info.Experiment;
      if isfield(data_raw,'notes')
        expcfg.ExpInfo.ExpNotes   = data_raw.notes;
      end    
      if contains(mouse,'Lx') || contains(mouse,'Dx')
        toks = split(mouse,'-');
        expcfg.OptostimInfo.LightSource = toks{1};
        expcfg.OptostimInfo.DriverPort  = toks{2}(end) - '0';
      elseif ~startsWith(mouse,lettersPattern)
        expcfg.ExpInfo.Mouse = ['OP',mouse];
      end
    end

    if ~isfield(expcfg.ExpInfo,'ExpNotes')
      expcfg.ExpInfo.ExpNotes = '-';
    end

    % New: Channel labels
    % FIXME: This is legacy, Read from Mouse / Recording database
    if ~isfield(expcfg,'ChannelLabel') || isempty(expcfg.ChannelLabel)
      sfields = fieldnames(data_raw.streams);
      eegid = sfields(startsWith(sfields,'EEG'));
      if isempty(eegid)
        ch_name  = strings(0);
        ch_label = {};
      else
        eegid = eegid{1};
        nchan = size(data_raw.streams.(eegid).data,1);        
        ch_name = "Ch" + (1:nchan);
        switch nchan
          case 12
            ch_label = {"iCA1","cCA1","iDG","cDG","iEC","cEC","iTH","cTH","iMC","cMC","",""}; 
          case 10
            ch_label = {"L.CA1","R.CA1","L.DG","R.DG","L.vHip","R.vHip","L.BLA","R.BLA","",""};
          case 6
            ch_label = {"iCA1","cCA1","iDG","cDG","CB",""}; 
          case 2
            ch_label = {"iCA1","cCA1"}; 
          case 1
            ch_label = {"iCA1"}; 
          otherwise
            ch_label = num2cell(ch_name);
        end
      end

      % Photometry
      gcamp = sfields(startsWith(sfields,'GC'));
      rcamp = sfields(startsWith(sfields,'RC'));    

      % Dual-hemisphere photometry hacks
      gca_name = ["GCa","GCa2"];
      rca_name = ["RCa","RCa2"];
      if numel(gcamp) == 2 && numel(rcamp) == 1
        if contains(rcamp{1},'2')
          rca_name = rca_name(2);
        end
      end
      if numel(rcamp) == 2 && numel(gcamp) == 1
        if contains(gcamp{1},'2')
          gca_name = gca_name(2);
        end
      end
      gca_name  = gca_name(1:numel(gcamp));
      rca_name  = rca_name(1:numel(rcamp));
      gca_label = repmat({""},size(gca_name));
      rca_label = repmat({""},size(rca_name));

      Channels = table(ch_label{:}, gca_label{:}, rca_label{:}, ...
        'VariableNames', [ch_name, gca_name, rca_name]);

      % Overwrite with recdat content
      Channels = convertvars(Channels,@isstring,'cellstr');
      if ~isempty(Channels)
        expcfg.ChannelLabel = table2struct(Channels);
      end
    end

    % PowerStep options
    expcfg.PowerStepConfig = struct();
    expcfg.PowerStepConfig.Common_Signal_Removal     = cfg.rm_commonsig;
    expcfg.PowerStepConfig.Estimate_Klorig_Threshold = cfg.est_threshold;
    expcfg.PowerStepConfig.EEG_Snip_Start__ms        = cfg.eegsnip__ms(1);
    expcfg.PowerStepConfig.EEG_Snip_End__ms          = cfg.eegsnip__ms(2);
    expcfg.PowerStepConfig.Photometry_Snip_Start__ms = cfg.photomsnip__ms(1);
    expcfg.PowerStepConfig.Photometry_Snip_End__ms   = cfg.photomsnip__ms(2);
    
    if strcmp(cfg.popupmode,'default_new')
      expcfg.OptostimInfo.LightSource = extract(expcfg.OptostimInfo.LightSource, alphanumericsPattern);      
      expcfg.OptostimInfo.LightSource = expcfg.OptostimInfo.LightSource{1};
    else
      % drop-down menu
      expcfg.OptostimInfo.LightSource = [cfg.LIGHT_SRC,  extract(expcfg.OptostimInfo.LightSource, alphanumericsPattern)];
      expcfg.OptostimInfo.PowerMode   = [cfg.POWER_MODE, expcfg.OptostimInfo.PowerMode];
      P = PropPane(expcfg, 'Experiment Configuration');

      if ~P.isok, expcfg = 'Cancelled'; return; end
      expcfg = P.Params;    
    end
  end
end