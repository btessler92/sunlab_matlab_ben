function cfgs = ChR2(blockpaths)
%% ChR2.m
%   sunlab.eeggo.ChR2()
%   sunlab.eeggo.eeggo(blockpath)
% Process EEG

persistent lastdir;

VERSION = 'v2.6 2020.12.31';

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
  function cfg = processBlock(blkpath)
    cfg = sunlab.expcfg.ChR2();
    cfg.VERSION = VERSION;
    % FIXME: config option selector, edit 

    figs = struct();

    lastdir = fileparts(blkpath);

    cfg.blockpath = blkpath;
    [~,cfg.blockname] = fileparts(cfg.blockpath);
    disp(['Processing "',cfg.blockpath,'" ...']);


    %% Load TDT data
    STIM = cfg.tdt.stim_wave;
    EEG  = cfg.tdt.raweeg_stream;

    datapath = fullfile(cfg.blockpath,'matlab_eeggo');
    data_raw = load(fullfile(datapath,'data_tdtraw'));

    fs = data_raw.streams.(EEG).fs; 
    cfg.rmstimresp.fs__hz  = fs;
    cfg.filt.fs__hz        = fs;
    cfg.bands.fs__hz       = fs;
    cfg.hfo.ripple.fs__hz  = fs;
    cfg.hfo.fastrip.fs__hz = fs;
    cfg.power.fs__hz       = fs;

    cfg.filt.lineF0__hz = sunlab.eeg.find_linenoiseF0( ...
      data_raw.streams.(EEG).data, fs, cfg.filt.lineF0__hz);

    cfg.rmstimresp.snipsamples = round(fs * cfg.rmstimresp.snipsamples__ms / 1000);
    cfg.rmstimresp.idxoffset   = round(fs * cfg.rmstimresp.idxoffset__ms   / 1000);
    cfg.rmstimresp.smoothout   = cfg.rmstimresp.smoothout_3052hz*3052 / fs;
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

%     if numel(resp_stim.eegTrain.varofmean) > 1
      figs.stimresp = sunlab.eeg.plot_stimresp( ...
        [cfg.blockname,': Stimulus-driven response'], ...
        resp_stim);
%     end


    %% Stim response removal

    data_rmstim_filt = struct();
    data_rmstim_filt.DESCRIPTION   = 'TDT filtered data with additional remove_stimartefact()';
    data_rmstim_filt.README        = cfg.tdt.README;
    data_rmstim_filt.cfg           = cfg.tdt;
    data_rmstim_filt.blockpath     = cfg.blockpath;
    data_rmstim_filt.info          = data_raw.info;
    data_rmstim_filt.epocs         = data_raw.epocs;
    data_rmstim_filt.streams.(EEG) = data_raw.streams.(EEG);
    data_rmstim_filt.ipsi_CA1_channel = CHANNEL;

    % Resample data_raw.streams.(STIM).data to be the same as EEG
    % FIXME: processing below require integer sampling rate ratios
    stimwav = data_raw.streams.(STIM).data;
    if abs(size(data_raw.streams.(STIM).data,2) / size(data_raw.streams.(EEG).data,2) - 1) > 0.1
          % guard against rounding errors in fs
      if data_raw.streams.(STIM).fs > fs
        stimwav = downsample(stimwav,round(data_raw.streams.(STIM).fs/fs));
        cfg.rmstimresp.warning = sprintf( ...
          'Sampling rate of stim pulse (%.1f Hz) reduced to match EEG (%.1f Hz).', ...
          data_raw.streams.(STIM).fs, fs);
        warning(cfg.rmstimresp.warning);
      elseif data_raw.streams.(STIM).fs < fs
        stimwav = interp(double(stimwav),round(fs/data_raw.streams.(STIM).fs));
        stimwav = round(single(stimwav));
        cfg.rmstimresp.warning = sprintf( ...
          'Sampling rate of stim pulse (%.1f Hz) increased to match EEG (%.1f Hz).', ...
          data_raw.streams.(STIM).fs, fs);
        warning(cfg.rmstimresp.warning);
      end
    end

    % FIXME: if strong line noise, maybe pre-filter them
    % otherwise no filter, because it will produce artefacts when stim response is strong
    cfg.prefilt = struct();
    cfg.prefilt.highpass__hz = cfg.filt.highpass__hz;
    cfg.prefilt.fs__hz       = cfg.filt.fs__hz;
    [data_rmstim_filt.streams.(EEG).data, data_rmstim_filt.streams.(EEG).cfg_prefilt] = ...
        sunlab.eeg.filter_eeg(data_raw.streams.(EEG).data(CHANNEL,:), cfg.prefilt);    
    
    [data_rmstim_filt.streams.(EEG).data, data_rmstim_filt.streams.(EEG).cfg_rmstim] = ...
        sunlab.eeg.remove_stimresp( ...
          data_rmstim_filt.streams.(EEG).data, stimwav, cfg.rmstimresp);

    % Apply filter after stim removal to minimize spillover of stim response when filtering
    %   - Line noise notch filter: 60 Hz, 120 Hz, 180 Hz, etc.
    [data_rmstim_filt.streams.(EEG).data, data_rmstim_filt.streams.(EEG).cfg_postfilt] = ...
        sunlab.eeg.filter_eeg(data_rmstim_filt.streams.(EEG).data, cfg.filt);

    figs.rmstimresp = sunlab.eeg.plot_rmstimresp(...
      [cfg.blockname,': Stim response removal results (Ch',num2str(CHANNEL),')'], ...
      data_raw.streams.(EEG).data(CHANNEL,:), ...
      data_rmstim_filt.streams.(EEG).data, data_rmstim_filt.streams.(EEG).cfg_rmstim);


    %% Split EEG bands

    eegbands_raw = struct();
    eegbands_raw.DESCRIPTION  = 'EEG bands of raw EEG as read in from TDTbin2mat()';
    eegbands_raw.README       = struct();
    eegbands_raw.README.epocs = cfg.tdt.README.epocs;
    eegbands_raw.README.data  = 'EEG bands from bandpass_eeg() as specified in cfg';
    eegbands_raw.README.cfg   = 'Configuration used for bandpass_eeg()';
    eegbands_raw.info   = data_raw.info;
    eegbands_raw.epocs  = data_raw.epocs;
    eegbands_raw.ipsi_CA1_channel = CHANNEL;

    eegbands_rmstim_filt = struct();
    eegbands_rmstim_filt.DESCRIPTION  = 'EEG bands of stim-response removed and filtered data from filter_eeg()';
    eegbands_rmstim_filt.README       = struct();
    eegbands_rmstim_filt.README.epocs = cfg.tdt.README.epocs;
    eegbands_rmstim_filt.README.data  = 'EEG bands from bandpass_eeg() as specified in cfg';
    eegbands_rmstim_filt.README.cfg   = 'Configuration used for bandpass_eeg()';
    eegbands_rmstim_filt.info   = data_raw.info;
    eegbands_rmstim_filt.epocs  = data_raw.epocs;
    eegbands_rmstim_filt.ipsi_CA1_channel = CHANNEL;

    [eegbands_raw.data, eegbands_raw.cfg] = ...
        sunlab.eeg.bandpass_eeg(data_raw.streams.(EEG).data(CHANNEL,:), cfg.bands);
    [eegbands_rmstim_filt.data, eegbands_rmstim_filt.cfg] = ...
        sunlab.eeg.bandpass_eeg(data_rmstim_filt.streams.(EEG).data,  cfg.bands);

%     figs.eegbands = sunlab.eeg.plot_eegbands( ...
%       [cfg.blockname,': EEG Bands Amplitude Spectrum (Ch',num2str(CHANNEL),')'], ...
%       eegbands_raw.data, ...
%       eegbands_rmstim_filt.data, eegbands_rmstim_filt.cfg);


    %% Extract HFO

    hfo = struct();
    hfo.DESCRIPTION = 'HFO data from detect_HFO(), on signal with stim-response removed and filtered';
    hfo.README = struct();            
    hfo.README.cfg_eegbands = 'Configruation used for obtaining EEG bands with bandpass_eeg()';
    hfo.README.cfg_overlap  = 'Configruation used for detecting overlapping HFOs with detect_HFOoverlap()';
    hfo.README.ripple       = 'Identified Ripple HFOs';
    hfo.README.fastrip      = 'Identified Fast Ripple HFOs';
    hfo.info                = data_raw.info;
    hfo.ipsi_CA1_channel    = CHANNEL;

    hfo.ripple  = sunlab.eeg.detect_HFO_v3( ...
        eegbands_rmstim_filt.data.ripple,  cfg.hfo.ripple);
    hfo.fastrip = sunlab.eeg.detect_HFO_v3( ...
        eegbands_rmstim_filt.data.fastrip, cfg.hfo.fastrip);

    % eliminate overlap
    [hfo.ripple, hfo.fastrip, hfo.cfg_overlap] = ...
        sunlab.eeg.detect_HFOoverlap(hfo.ripple, hfo.fastrip);

    % compute histogram
    hfo.ripple  = sunlab.eeg.count_HFO(hfo.ripple,  cfg.hfo.hist);
    hfo.fastrip = sunlab.eeg.count_HFO(hfo.fastrip, cfg.hfo.hist);

    stimtime = cfg.tdt.stim_off__sec - cfg.tdt.stim_on__sec;
    figs.hfo = sunlab.eeg.plot_hfo(...
      [cfg.blockname,': HFO extraction results (Ch',num2str(CHANNEL),')'], ...
      eegbands_raw.data, eegbands_rmstim_filt.data, ...
      hfo.ripple, hfo.fastrip, [cfg.tdt.stim_on__sec-stimtime/3 cfg.tdt.stim_off__sec+stimtime/2]);


    %% Calculate EEG power
    eegpower = struct();
    eegpower.DESCRIPTION  = 'Power time-course of each EEG bands and for detected HFOs';
    eegpower.README       = struct();
    eegpower.README.cfg_eegbands = 'Configruation used for obtaining EEG bands with bandpass_eeg()';
    eegpower.README.cfg_hfo      = 'Configruation used for detection HFOs with detect_HFO()';
    eegpower.README.cfg          = 'Configruation used for computing EEG power with compute_eegpower()';
    eegpower.README.bands        = 'Power time-course of each EEG band from bandpass_eeg()';
    eegpower.README.ripple       = 'Power time-course of Ripple HFOs from detect_HFO()';
    eegpower.README.fastrip      = 'Power time-course of Fast Ripple HFOs from detect_HFO()';
    eegpower.info                = data_raw.info;
    eegpower.ipsi_CA1_channel    = CHANNEL;

    eegpower.cfg_eegbands = eegbands_rmstim_filt.cfg;
    eegpower.cfg_hfo      = cfg.hfo;

    [eegpower.bands, eegpower.cfg] = ...
        sunlab.eeg.compute_eegpower(eegbands_rmstim_filt.data, cfg.power);

    % HFO only power
    eegpower.ripple = sunlab.eeg.compute_HFOeegpower( ...
      eegbands_rmstim_filt.data.ripple / eegpower.cfg.normbase.ripple, ...
      hfo.ripple, cfg.power);

    eegpower.fastrip = sunlab.eeg.compute_HFOeegpower( ...
      eegbands_rmstim_filt.data.fastrip / eegpower.cfg.normbase.fastrip, ...
      hfo.fastrip, cfg.power);

    % stimtime = cfg.tdt.stim_off__sec - cfg.tdt.stim_on__sec;
    % figs.power = sunlab.eeg.plot_eegpower( ...
    %   [cfg.blockname,': EEG power with HFO (Ch',num2str(CHANNEL),')'], ...
    %   eegpower, [cfg.tdt.stim_on__sec-stimtime/3 cfg.tdt.stim_off__sec+stimtime/2]);


    %% Trong-era processing
    % data_trong = data_raw;
    % data_trong.DESCRIPTION = 'Base data for Trong-era EEG analysis';
    % data_trong.streams = struct();
    % data_trong.streams.Wav1 = data_raw.streams.Wav1;
    % data_trong.streams.EEG1 = data_raw.streams.EEG1;
    % data_trong.streams.EEG1.data = data_raw.streams.EEG1.data(CHANNEL,:);
    % data_trong = TDTdigitalfilter(data_trong, 'EEG1', [0 120], 'NOTCH', [10,20,30,40,50,60]);
    % data_trong.streams.EEG1.data = single(data_trong.streams.EEG1.data);
    % 
    % sunlab.eeg.TH_TDTfft(data_trong.streams.EEG1, 1, ...
    %   'FIGTITLE', [cfg.blockname,': FFT Spectrogram Ch',num2str(CHANNEL),' (Trong processing)'], ...
    %   'FREQ', [0, 50], 'NUMAVG', 20, 'SPECPLOT', 1);
    % figs.trspec = gcf;
    % 
    % sunlab.eeg.TH_TDTfft(data_rmstim_filt.streams.Raw1, 1, ...
    %   'FIGTITLE', [cfg.blockname,': FFT Spectrogram Ch',num2str(CHANNEL),' (EEGGO Stim response removal)'], ...
    %   'FREQ', [0, 50], 'NUMAVG', 20, 'SPECPLOT', 1);
    % figs.eegspec = gcf;
    % 
    % figs.treegstim = sunlab.eeg.plot_trong_epocplot( ...
    %   {cfg.blockname,['EEG Data with Burst Events Ch',num2str(CHANNEL),' (Trong processing)']}, ...
    %   data_trong.streams.EEG1, data_trong.epocs.Pls_);
    % 
    % figs.eegstim = sunlab.eeg.plot_trong_epocplot( ...
    %   {cfg.blockname,['EEG Data with Burst Events Ch',num2str(CHANNEL),' (EEGGO Stim response removal)']}, ...
    %   data_rmstim_filt.streams.Raw1, data_raw.epocs.Pls_);


    %% Save output in multiple files

    disp(['Saving data to "',datapath,'" ...']);

    save(fullfile(datapath,'eeggo_config'),'-struct','cfg');
    % save(fullfile(savepath,'data_trong'),'-struct','data_trong');
    save(fullfile(datapath,'data_rmstim_filt'),'-struct','data_rmstim_filt');
    save(fullfile(datapath,'resp_stim'),'-struct','resp_stim');
    % save(fullfile(savepath,'eegbands_tdtraw'),'-struct','eegbands_raw');
    save(fullfile(datapath,'eegbands_rmstim_filt'),'-struct','eegbands_rmstim_filt');
    save(fullfile(datapath,'hfo'),'-struct','hfo');
    save(fullfile(datapath,'eegpower_hfo'),'-struct','eegpower');


    %% Save plots as fig and jpg

    figpath = fullfile(datapath,'figs');
    if ~exist(figpath,'dir')
      mkdir(figpath);
    end

    disp(['Saving data to "',figpath,'" ...']);

    % Save fig files for later use
%     if isfield(figs,'stimresp')
      savefig(figs.stimresp,   fullfile(figpath,'Stim_Response'),  'compact');
      print(figs.stimresp,   '-djpeg', '-r300', fullfile(figpath,'Stim_Reponse'));
%     end

    savefig(figs.rmstimresp, fullfile(figpath,'Stim_Response_Removal'),  'compact');
    % savefig(figs.eegbands,   fullfile(figpath,'EEG_HFO_Bands'),          'compact');
    savefig(figs.hfo,        fullfile(figpath,'HFO_Extraction'),         'compact');
    % savefig(figs.power,      fullfile(figpath,'EEG_HFO_Power'),          'compact');
    % savefig(figs.trspec,     fullfile(figpath,'Spectrogram_Trong'),      'compact');
    % savefig(figs.eegspec,    fullfile(figpath,'Spectrogram'),            'compact');
    % savefig(figs.treegstim,  fullfile(figpath,'EEG_Stim_Trong'),         'compact');
    % savefig(figs.eegstim,    fullfile(figpath,'EEG_Stim'),               'compact');

    % Save jpg files for quick view
    print(figs.rmstimresp, '-djpeg', '-r300', fullfile(figpath,'Stim_Response_Removal'));
    % print(figs.eegbands,   '-djpeg', '-r300', fullfile(figpath,'EEG_HFO_Bands'));
    print(figs.hfo,        '-djpeg', '-r300', fullfile(figpath,'HFO_Extraction'));
    % print(figs.power,      '-djpeg', '-r300', fullfile(figpath,'EEG_HFO_Power'));
    % print(figs.trspec,     '-djpeg', '-r300', fullfile(figpath,'Spectrogram_Trong'));
    % print(figs.eegspec,    '-djpeg', '-r300', fullfile(figpath,'Spectrogram'));
    % print(figs.treegstim,  '-djpeg', '-r300', fullfile(figpath,'EEG_Stim_Trong'));
    % print(figs.eegstim,    '-djpeg', '-r300', fullfile(figpath,'EEG_Stim'));

    %%
    disp(' ');
    
  end

end