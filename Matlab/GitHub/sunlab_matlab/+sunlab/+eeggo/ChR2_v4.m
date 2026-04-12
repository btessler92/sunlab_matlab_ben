function cfgs = ChR2(blockpaths)
%% EEGGO.m
%   eeggo()
%   eeggo(blockpath)
% Process EEG

persistent lastdir;

VERSION = 'v4.12 2021.5.21';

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
for bb = 1:numel(blockpaths)
  tdtmat = dir(fullfile(blockpaths{bb},'*.mat'));
  for jj = 1:numel(tdtmat)
    try 
      cfgs{cc} = processBlock(blockpaths{bb}, tdtmat(jj).name);
      cc = cc + 1;
    catch ME
      getReport(ME)
    end
    close all;
  end
end

disp('All done.');


%%
  function cfg = processBlock(blkpath, tdtmat)

    figs = struct();
    lastdir = fileparts(blkpath);
    disp(['Processing "',fullfile(blkpath,tdtmat),'" ...']);
    
    %% Load existing config
    
    cfg = sunlab.expcfg.ChR2();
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
    EEG  = cfg.tdt.raweeg_stream;
    STIM = cfg.tdt.stim_wave;
    
    mouse   = data_raw.info.mouse;
    expdate = data_raw.info.blockname(end-12:end-2);
    cfg.expid = [mouse,'_D',expdate];
    
    fs = sunlab.tdt.getTDTfs(data_raw.streams.(EEG).fs); 
    cfg.cleanline.fs__hz    = fs;
    cfg.rmstimresp.fs__hz   = fs;
    cfg.filt.fs__hz         = fs;
    cfg.bands.fs__hz        = fs;
    cfg.hfo.ripple.fs__hz   = fs;
    cfg.hfo.fastrip.fs__hz  = fs;
    cfg.power.fs__hz        = fs;

    if fs > 2000
      cfg.cleanline.fftpad  = 1;
    end
    
    cfg.cleanline.stimidx      = round(data_raw.epocs.Pls_.onset * fs);

    cfg.rmstimresp.snipsamples = round(fs * cfg.rmstimresp.snipsamples__ms / 1000);
    cfg.rmstimresp.idxoffset   = round(fs * cfg.rmstimresp.idxoffset__ms   / 1000);
    cfg.hfo.hist.binrange__sec = [0 ceil(size(data_raw.streams.(EEG).data,2)/fs)];

    cfg.tdt.stim_on__sec         = data_raw.epocs.(cfg.tdt.stim_train).onset(1);
    cfg.tdt.stim_off__sec        = data_raw.epocs.(cfg.tdt.stim_train).offset(end);
    cfg.hfo.ripple.reftime__sec  = [0 cfg.tdt.stim_on__sec];
    cfg.hfo.fastrip.reftime__sec = [0 cfg.tdt.stim_on__sec];


    %% Analyze stim-driven response
    %  and choose appropriate ipsi CA1 channel for further analysis
    resp_stim = sunlab.eeg.analyze_stimresp( ...
      data_raw.streams.(EEG), data_raw.epocs.(cfg.tdt.stim_train), ...
      data_raw.epocs.(cfg.tdt.stim_pulse), cfg.rmstimresp.snipsamples__ms);
    resp_stim.blockpath = cfg.blockpath;

    CHANNEL = resp_stim.ipsi_CA1_channel;
    cfg.tdt.ipsi_CA1_channel = CHANNEL;
    fprintf('Selecting Channel %d for analysis ...\n',CHANNEL);

    figs.stimresp = sunlab.eeg.plot_stimresp( ...
      [cfg.expid,': Stimulus-driven response'], ...
      resp_stim);
    

    %% Remove line noise
    % Use cleanline algorithm from EEGLAB/Chronux
    % https://github.com/sccn/cleanline
    
    data_filt = struct();
    data_filt.DESCRIPTION   = 'Filtered data with cleanline()';
    data_filt.README        = cfg.tdt.README;
    data_filt.cfg           = cfg.tdt;
    data_filt.blockpath     = cfg.blockpath;
    data_filt.info          = data_raw.info;
    data_filt.time_ranges   = data_raw.time_ranges;
    data_filt.epocs         = data_raw.epocs;
    data_filt.streams.(EEG) = data_raw.streams.(EEG);
    data_filt.ipsi_CA1_channel = CHANNEL;
    
    % Clean lines
    [data_filt.streams.(EEG).data, data_filt.streams.(EEG).cfg_cleanline] = ...
        sunlab.eeg.cleanline(data_raw.streams.(EEG).data, cfg.cleanline);    
    
    % High pass
    [data_filt.streams.(EEG).data, data_filt.streams.(EEG).cfg_filt] = ...
        sunlab.eeg.filter_eeg(data_filt.streams.(EEG).data, cfg.filt);
      
      
    %% Plot to verify cleaning output
    figs.cleanline = figure; 
    nCh   = size(data_filt.streams.(EEG).data,1);
    tiles = tiledlayout(nCh,1);
    tt1 = 0:size(data_raw.streams.(EEG).data,2)-1;
    tt1 = tt1 / fs;
    tt2 = 0:size(data_filt.streams.(EEG).data,2)-1;
    tt2 = tt2 / fs;
    for ii = 1:nCh
      nexttile
      plot(tt1, 1e6*data_raw.streams.(EEG).data(ii,:));
      hold on
      plot(tt2, 1e6*data_filt.streams.(EEG).data(ii,:));
      hold off
      ylabel('uV');
      if ii == 1
        legend('Raw EEG','Cleaned EEG');
      end
      if ii == nCh
        xlabel('time (s)');
      end
      title(sprintf('Ch%d (iter=%d)',ii, data_filt.streams.(EEG).cfg_cleanline.enditer(ii)));
    end

    title(tiles,sprintf('%s: Line Noise Cleaning', cfg.expid), 'interpreter', 'none');
    pos = figs.cleanline.Position;
    pos(3) = 2*pos(3);
    pos(2) = pos(2) - pos(4) * 0.25*(nCh-1);
    pos(4) = pos(4) * (1 + 0.25*(nCh-1));
    figs.cleanline.Position = pos;

    
    %% Stim response removal

    data_filt_rmstim = struct();
    data_filt_rmstim.DESCRIPTION   = 'TDT filtered data with additional remove_stimartefact()';
    data_filt_rmstim.README        = cfg.tdt.README;
    data_filt_rmstim.cfg           = cfg.tdt;
    data_filt_rmstim.blockpath     = cfg.blockpath;
    data_filt_rmstim.info          = data_filt.info;
    data_filt_rmstim.time_ranges   = data_filt.time_ranges;
    data_filt_rmstim.epocs         = data_filt.epocs;
    data_filt_rmstim.streams.(EEG) = data_filt.streams.(EEG);
    data_filt_rmstim.ipsi_CA1_channel = CHANNEL;

    stimcfg = struct();
    stimcfg.onindex = round(data_filt.epocs.Pls_.onset*fs);
    stimcfg.group   = round(24*mod(data_filt.epocs.Pls_.onset*fs,1));
    stimcfg.group   = mod(stimcfg.group, 24);
    cfg.rmstimresp.snipsamples = min(cfg.rmstimresp.snipsamples, min(diff(stimcfg.onindex)));
    [data_filt_rmstim.streams.(EEG).data, data_filt_rmstim.streams.(EEG).cfg_rmstim] = ...
        sunlab.eeg.remove_stimresp( ...
          data_filt.streams.(EEG).data(CHANNEL,:), stimcfg, cfg.rmstimresp);

    sm = zeros(size(data_filt_rmstim.streams.(EEG).data),'single');
    for ii = 1:size(data_filt_rmstim.streams.(EEG).data,1)
      sm(ii,:) = smooth(data_filt_rmstim.streams.(EEG).data(ii,:),round(fs/20),'lowess')';
    end
    data_filt_rmstim.streams.(EEG).data = data_filt_rmstim.streams.(EEG).data - sm;
        
    figs.rmstimresp = sunlab.eeg.plot_rmstimresp(...
      [cfg.expid,': Stim response removal results (Ch',num2str(CHANNEL),')'], ...
      data_filt.streams.(EEG).data(CHANNEL,:), ...
      data_filt_rmstim.streams.(EEG).data, data_filt_rmstim.streams.(EEG).cfg_rmstim);
    
    
    %% Split EEG bands

    eegbands_filt = struct();
    eegbands_filt.DESCRIPTION  = 'EEG bands of raw EEG as read in from TDTbin2mat()';
    eegbands_filt.README       = struct();
    eegbands_filt.README.epocs = cfg.tdt.README.epocs;
    eegbands_filt.README.data  = 'EEG bands from bandpass_eeg() as specified in cfg';
    eegbands_filt.README.cfg   = 'Configuration used for bandpass_eeg()';
    eegbands_filt.info   = data_raw.info;
    eegbands_filt.epocs  = data_raw.epocs;
    eegbands_filt.ipsi_CA1_channel = CHANNEL;

    eegbands_filt_rmstim = struct();
    eegbands_filt_rmstim.DESCRIPTION  = 'EEG bands of stim-response removed and filtered data from filter_eeg()';
    eegbands_filt_rmstim.README       = struct();
    eegbands_filt_rmstim.README.epocs = cfg.tdt.README.epocs;
    eegbands_filt_rmstim.README.data  = 'EEG bands from bandpass_eeg() as specified in cfg';
    eegbands_filt_rmstim.README.cfg   = 'Configuration used for bandpass_eeg()';
    eegbands_filt_rmstim.info   = data_raw.info;
    eegbands_filt_rmstim.epocs  = data_raw.epocs;
    eegbands_filt_rmstim.ipsi_CA1_channel = CHANNEL;

    [eegbands_filt.data, eegbands_filt.cfg] = ...
        sunlab.eeg.bandpass_eeg_v4(data_filt.streams.(EEG).data(CHANNEL,:), cfg.bands);
    [eegbands_filt_rmstim.data, eegbands_filt_rmstim.cfg] = ...
        sunlab.eeg.bandpass_eeg_v4(data_filt_rmstim.streams.(EEG).data, cfg.bands);

    figs.eegbands = sunlab.eeg.plot_eegbands( ...
      [cfg.blockname,': EEG Bands Amplitude Spectrum (Ch',num2str(CHANNEL),')'], ...
      {'Filtered EEG', 'RmStim EEG'}, ...
      {eegbands_filt.data, eegbands_filt_rmstim.data}, ...
      eegbands_filt_rmstim.cfg);


    %% Extract HFO

    hfo_filt = struct();
    hfo_filt.DESCRIPTION = 'HFO data from detect_HFO(), on signal with stim-response removed and filtered';
    hfo_filt.README = struct();            
    hfo_filt.README.cfg_eegbands = 'Configruation used for obtaining EEG bands with bandpass_eeg()';
    hfo_filt.README.cfg_overlap  = 'Configruation used for detecting overlapping HFOs with detect_HFOoverlap()';
    hfo_filt.README.ripple       = 'Identified Ripple HFOs';
    hfo_filt.README.fastrip      = 'Identified Fast Ripple HFOs';
    hfo_filt.info                = data_raw.info;
    hfo_filt.ipsi_CA1_channel    = CHANNEL;
    
    hfo_filt_rmstim = struct();
    hfo_filt_rmstim.DESCRIPTION = 'HFO data from detect_HFO(), on signal with stim-response removed and filtered';
    hfo_filt_rmstim.README = struct();            
    hfo_filt_rmstim.README.cfg_eegbands = 'Configruation used for obtaining EEG bands with bandpass_eeg()';
    hfo_filt_rmstim.README.cfg_overlap  = 'Configruation used for detecting overlapping HFOs with detect_HFOoverlap()';
    hfo_filt_rmstim.README.ripple       = 'Identified Ripple HFOs';
    hfo_filt_rmstim.README.fastrip      = 'Identified Fast Ripple HFOs';
    hfo_filt_rmstim.info                = data_raw.info;
    hfo_filt_rmstim.ipsi_CA1_channel    = CHANNEL;

    hfo_filt.ripple  = sunlab.eeg.detect_HFO_v3( ...
        eegbands_filt.data.ripple,  cfg.hfo.ripple);
    hfo_filt.fastrip = sunlab.eeg.detect_HFO_v3( ...
        eegbands_filt.data.fastrip, cfg.hfo.fastrip);
    
    hfo_filt_rmstim.ripple  = sunlab.eeg.detect_HFO_v3( ...
        eegbands_filt_rmstim.data.ripple,  cfg.hfo.ripple);
    hfo_filt_rmstim.fastrip = sunlab.eeg.detect_HFO_v3( ...
        eegbands_filt_rmstim.data.fastrip, cfg.hfo.fastrip);

    % eliminate overlap
    [hfo_filt.ripple, hfo_filt.fastrip, hfo_filt.cfg_overlap] = ...
        sunlab.eeg.detect_HFOoverlap(hfo_filt.ripple, hfo_filt.fastrip);
    [hfo_filt_rmstim.ripple, hfo_filt_rmstim.fastrip, hfo_filt_rmstim.cfg_overlap] = ...
        sunlab.eeg.detect_HFOoverlap(hfo_filt_rmstim.ripple, hfo_filt_rmstim.fastrip);

    % compute histogram
    hfo_filt.ripple  = sunlab.eeg.count_HFO(hfo_filt.ripple,  cfg.hfo.hist);
    hfo_filt.fastrip = sunlab.eeg.count_HFO(hfo_filt.fastrip, cfg.hfo.hist);
    hfo_filt_rmstim.ripple  = sunlab.eeg.count_HFO(hfo_filt_rmstim.ripple,  cfg.hfo.hist);
    hfo_filt_rmstim.fastrip = sunlab.eeg.count_HFO(hfo_filt_rmstim.fastrip, cfg.hfo.hist);

    stimtime = cfg.tdt.stim_off__sec - cfg.tdt.stim_on__sec;
    figs.hfo = sunlab.eeg.plot_hfo(...
      [cfg.expid,': HFO extraction results (Ch',num2str(CHANNEL),')'], ...
      eegbands_filt.data, eegbands_filt_rmstim.data, ...
      hfo_filt_rmstim.ripple, hfo_filt_rmstim.fastrip, [cfg.tdt.stim_on__sec-stimtime/3 cfg.tdt.stim_off__sec+stimtime/2]);

    
    %% Save output in multiple files

    datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
    if ~exist(datapath,'dir')
      mkdir(datapath)
    end    
    
    disp(['Saving data to "',datapath,'" ...']);
    
    save(fullfile(datapath,'eeggo_config'),  '-struct', 'cfg');
    save(fullfile(datapath,'resp_stim'),     '-struct', 'resp_stim');
    save(fullfile(datapath,'data_filt'),     '-struct', 'data_filt');
    save(fullfile(datapath,'hfo_filt'),      '-struct', 'hfo_filt');
%     save(fullfile(datapath,'eegpower_filt'), '-struct', 'eegpower_filt');

    save(fullfile(datapath,'data_filt_rmstim'),     '-struct', 'data_filt_rmstim');
    save(fullfile(datapath,'hfo_filt_rmstim'),      '-struct', 'hfo_filt_rmstim');
%     save(fullfile(datapath,'eegpower_filt_rmstim'), '-struct', 'eegpower_filt_rmstim');
 
    eggbands_filt.data.base = [];          % save disk space
    eegbands_filt_rmstim.data.base = [];
    save(fullfile(datapath,'eegbands_filt'), '-struct', 'eegbands_filt');
    save(fullfile(datapath,'eegbands_filt_rmstim'), '-struct', 'eegbands_filt_rmstim');


    %% Save plots as fig and jpg

    figpath = fullfile(datapath,'figs');
    if ~exist(figpath,'dir')
      mkdir(figpath);
    end
    
    disp(['Saving data to "',figpath,'" ...']);

    % Save jpg files for quick view
    print(figs.stimresp,   '-djpeg', '-r300', fullfile(figpath,[cfg.expid,'_Stim_Response']));
    print(figs.cleanline,  '-djpeg', '-r300', fullfile(figpath,'Line_Noise_Removal'));
    print(figs.rmstimresp, '-djpeg', '-r300', fullfile(figpath,'Stim_Response_Removal'));
    print(figs.eegbands,   '-djpeg', '-r300', fullfile(figpath,'EEG_HFO_Bands'));
    print(figs.hfo,        '-djpeg', '-r300', fullfile(figpath,'HFO_Extraction'));
    % print(figs.eegspec,    '-djpeg', '-r300', fullfile(figpath,'Spectrogram'));

    %%
    disp(' ');
    
  end

end