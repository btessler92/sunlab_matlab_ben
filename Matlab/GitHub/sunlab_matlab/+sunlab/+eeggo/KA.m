function cfgs = eeggo(blockpaths)
%% EEGGO.m
%   eeggo()
%   eeggo(blockpath)
% Process EEG

persistent lastdir;

VERSION = 'v3.2 2021.4.19';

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

% cfgs = cell(1,numel(blockpaths));
% for ii = 1:numel(blockpaths)
%   try
%     cfgs{ii} = processBlock(blockpaths{ii});
%   catch ME
%     getReport(ME)
%   end
% end

disp('All done.');


%%
  function cfg = processBlock(blkpath, tdtmat)
%   function cfg = processBlock(blkpath)

    figs = struct();
    lastdir = fileparts(blkpath);
    disp(['Processing "',fullfile(blkpath,tdtmat),'" ...']);
    
    %% Load existing config
    
    cfg = sunlab.expcfg.KA();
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
    
    EEG = cfg.tdt.raweeg_stream;
    CHANNEL = cfg.tdt.ipsi_CA1_channel;

    mouse   = data_raw.info.mouse;
    expdate = data_raw.info.blockname(end-12:end-2);
    cfg.expid = [mouse,'_D',expdate];
    
    fs = data_raw.streams.(EEG).fs; 
    cfg.filt.fs__hz        = fs;
    cfg.bands.fs__hz       = fs;
    cfg.hfo.ripple.fs__hz  = fs;
    cfg.hfo.fastrip.fs__hz = fs;
    cfg.power.fs__hz       = fs;

    cfg.hfo.hist.binrange__sec = [0 ceil(size(data_raw.streams.(EEG).data,2)/fs)];


    %% Stim response removal

    data_filt = struct();
    data_filt.DESCRIPTION   = 'TDT filtered data with additional remove_stimartefact()';
    data_filt.README        = cfg.tdt.README;
    data_filt.cfg           = cfg.tdt;
    data_filt.blockpath     = cfg.blockpath;
    data_filt.info          = data_raw.info;
    data_filt.time_ranges   = data_raw.time_ranges;
    data_filt.epocs         = data_raw.epocs;
    data_filt.streams.(EEG) = data_raw.streams.(EEG);
    
    % Add photometry channels
    SFIELDS   = fieldnames(data_raw.streams);
    smask.isb = find(contains(SFIELDS,'Isb'));
    smask.gca = find(contains(SFIELDS,'GCa'));
    smask.rca = find(contains(SFIELDS,'RCa'));
    cfg.photom.filt.lowpass       = 1;
    cfg.photom.isbadj.lowpass     = 0.2;
    cfg.photom.isbadj.offset__sec = 10;
    
    if ~isempty(smask.gca)
      pdat = data_raw.streams.(SFIELDS{smask.gca});
      pfs  = pdat.fs;
      if ~isempty(smask.isb)
        cfg.photom.isbadj.offset = round(cfg.photom.isbadj.offset__sec*pfs);
        lp_isb = lowpass(data_raw.streams.(SFIELDS{smask.isb}).data, ...
          cfg.photom.isbadj.lowpass, pfs, 'ImpulseResponse', 'iir');
        lp_gca = lowpass(data_raw.streams.(SFIELDS{smask.gca}).data, ...
          cfg.photom.isbadj.lowpass, pfs, 'ImpulseResponse', 'iir');
        B = lp_gca(cfg.photom.isbadj.offset:end) / ...
          [lp_isb(cfg.photom.isbadj.offset:end); ones(size(lp_isb(cfg.photom.isbadj.offset:end)))];
        pdat.data = pdat.data - lp_isb*B(1) - B(2) + median(pdat.data);
      end
      pdat.data = lowpass(pdat.data, cfg.photom.filt.lowpass, pfs, ...
        'ImpulseResponse', 'iir');
      data_filt.streams.(SFIELDS{smask.gca}) = pdat;
    end

    if ~isempty(smask.rca)
      pdat = data_raw.streams.(SFIELDS{smask.rca});
      pfs  = pdat.fs;
      if ~isempty(smask.isb)
        cfg.photom.isbadj.offset = round(cfg.photom.isbadj.offset__sec*pfs);
        lp_isb = lowpass(data_raw.streams.(SFIELDS{smask.isb}).data, ...
          cfg.photom.isbadj.lowpass, pfs, 'ImpulseResponse', 'iir');
        lp_rca = lowpass(data_raw.streams.(SFIELDS{smask.rca}).data, ...
          cfg.photom.isbadj.lowpass, pfs, 'ImpulseResponse', 'iir');
        B = lp_rca(cfg.photom.isbadj.offset:end) / ...
          [lp_isb(cfg.photom.isbadj.offset:end); ones(size(lp_isb(cfg.photom.isbadj.offset:end)))];
        pdat.data = pdat.data - lp_isb*B(1) - B(2) + median(pdat.data);
      end
      pdat.data = lowpass(pdat.data, cfg.photom.filt.lowpass, pfs, ...
        'ImpulseResponse', 'iir');
      data_filt.streams.(SFIELDS{smask.rca}) = pdat;
    end
    
    data_filt.ipsi_CA1_channel = CHANNEL;

    % Apply filter:
    %   - Line noise notch filter: 60 Hz, 120 Hz, 180 Hz, etc.
    [data_filt.streams.(EEG).data, data_filt.streams.(EEG).cfg] = ...
        sunlab.eeg.filter_eeg_v4(data_raw.streams.(EEG).data, cfg.filt);
      
%     figs.eegfilt = sunlab.eeg.plot_eegfilt_summary( ...
%       [cfg.blockname,': EEG Bands Amplitude Spectrum'], ...
%       {'Raw','Filt'}, ...
%       {data_raw.streams.(EEG).data, data_filt.streams.(EEG).data}, ...
%       cfg.filt);

    
    %% Split EEG bands

%     eegbands_raw = struct();
%     eegbands_raw.DESCRIPTION  = 'EEG bands of raw EEG as read in from TDTbin2mat()';
%     eegbands_raw.README       = struct();
%     eegbands_raw.README.epocs = cfg.tdt.README.epocs;
%     eegbands_raw.README.data  = 'EEG bands from bandpass_eeg() as specified in cfg';
%     eegbands_raw.README.cfg   = 'Configuration used for bandpass_eeg()';
%     eegbands_raw.info   = data_raw.info;
%     eegbands_raw.epocs  = data_raw.epocs;
%     eegbands_raw.ipsi_CA1_channel = CHANNEL;

    eegbands_filt = struct();
    eegbands_filt.DESCRIPTION  = 'EEG bands of stim-response removed and filtered data from filter_eeg()';
    eegbands_filt.README       = struct();
    eegbands_filt.README.epocs = cfg.tdt.README.epocs;
    eegbands_filt.README.data  = 'EEG bands from bandpass_eeg() as specified in cfg';
    eegbands_filt.README.cfg   = 'Configuration used for bandpass_eeg()';
    eegbands_filt.info   = data_raw.info;
    eegbands_filt.epocs  = data_raw.epocs;
    eegbands_filt.ipsi_CA1_channel = CHANNEL;

%     [eegbands_raw.data, eegbands_raw.cfg] = ...
%         sunlab.eeg.bandpass_eeg_v4(data_raw.streams.(EEG).data(CHANNEL,:), cfg.bands);
    [eegbands_filt.data, eegbands_filt.cfg] = ...
        sunlab.eeg.bandpass_eeg_v4(data_filt.streams.(EEG).data(CHANNEL,:),  cfg.bands);

    figs.eegbands = sunlab.eeg.plot_eegbands( ...
      [cfg.blockname,': EEG Bands Amplitude Spectrum (Ch',num2str(CHANNEL),')'], ...
      {'Filtered EEG'}, eegbands_filt.data, eegbands_filt.cfg);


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
        eegbands_filt.data.ripple,  cfg.hfo.ripple);
    hfo.fastrip = sunlab.eeg.detect_HFO_v3( ...
        eegbands_filt.data.fastrip, cfg.hfo.fastrip);

    % eliminate overlap
    [hfo.ripple, hfo.fastrip, hfo.cfg_overlap] = ...
        sunlab.eeg.detect_HFOoverlap(hfo.ripple, hfo.fastrip);

    % compute histogram
    hfo.ripple  = sunlab.eeg.count_HFO(hfo.ripple,  cfg.hfo.hist);
    hfo.fastrip = sunlab.eeg.count_HFO(hfo.fastrip, cfg.hfo.hist);

    figs.hfo = sunlab.eeg.plot_hfo(...
      [cfg.blockname,': HFO extraction results (Ch',num2str(CHANNEL),')'], ...
      [], eegbands_filt.data, ...
      hfo.ripple, hfo.fastrip, [0 inf]);


%     %% Calculate EEG power
%     eegpower = struct();
%     eegpower.DESCRIPTION  = 'Power time-course of each EEG bands and for detected HFOs';
%     eegpower.README       = struct();
%     eegpower.README.cfg_eegbands = 'Configruation used for obtaining EEG bands with bandpass_eeg()';
%     eegpower.README.cfg_hfo      = 'Configruation used for detection HFOs with detect_HFO()';
%     eegpower.README.cfg          = 'Configruation used for computing EEG power with compute_eegpower()';
%     eegpower.README.bands        = 'Power time-course of each EEG band from bandpass_eeg()';
%     eegpower.README.ripple       = 'Power time-course of Ripple HFOs from detect_HFO()';
%     eegpower.README.fastrip      = 'Power time-course of Fast Ripple HFOs from detect_HFO()';
%     eegpower.info                = data_raw.info;
%     eegpower.ipsi_CA1_channel    = CHANNEL;
% 
%     eegpower.cfg_eegbands = eegbands_filt.cfg;
%     eegpower.cfg_hfo      = cfg.hfo;
% 
%     [eegpower.bands, eegpower.cfg] = ...
%         sunlab.eeg.compute_eegpower(eegbands_filt.data, cfg.power);

%     % HFO only power
%     eegpower.ripple = sunlab.eeg.compute_HFOeegpower( ...
%       eegbands_filt.data.ripple / eegpower.cfg.normbase.ripple, ...
%       hfo.ripple, cfg.power);
% 
%     eegpower.fastrip = sunlab.eeg.compute_HFOeegpower( ...
%       eegbands_filt.data.fastrip / eegpower.cfg.normbase.fastrip, ...
%       hfo.fastrip, cfg.power);

    % stimtime = cfg.tdt.stim_off__sec - cfg.tdt.stim_on__sec;
    % figs.power = sunlab.eeg.plot_eegpower( ...
    %   [cfg.blockname,': EEG power with HFO (Ch',num2str(CHANNEL),')'], ...
    %   eegpower, [cfg.tdt.stim_on__sec-stimtime/3 cfg.tdt.stim_off__sec+stimtime/2]);


    %% Save output in multiple files

    datapath = fullfile(cfg.blockpath,['matlab_eeggo_',cfg.blockname]);
    if ~exist(datapath,'dir')
      mkdir(datapath)
    end    
    
    disp(['Saving data to "',datapath,'" ...']);

    save(fullfile(datapath,'eeggo_config'),'-struct','cfg');
    save(fullfile(datapath,'hfo'),'-struct','hfo');

    wh = whos('data_filt');
    if wh.bytes / 2^20 > 2
      save(fullfile(datapath,'data_filt'),'-v7.3','-struct','data_filt');
    else
      save(fullfile(datapath,'data_filt'),'-struct','data_filt');
    end
    
    wh = whos('eegbands_filt');
    if wh.bytes / 2^20 > 2
      save(fullfile(datapath,'eegbands_filt'),'-v7.3','-struct','eegbands_filt');
    else
      save(fullfile(datapath,'eegbands_filt'),'-struct','eegbands_filt');
    end
    
%     wh = whos('eegpower');
%     if wh.bytes / 2^20 > 2
%       save(fullfile(datapath,'eegpower'),'-v7.3','-struct','eegpower');
%     else
%       save(fullfile(datapath,'eegpower'),'-struct','eegpower');
%     end


    %% Save plots as fig and jpg

    figpath = fullfile(datapath,'figs');
    if ~exist(figpath,'dir')
      mkdir(figpath);
    end

    disp(['Saving data to "',figpath,'" ...']);

%     savefig(figs.hfo, fullfile(figpath,'HFO_Extraction'), 'compact');
    print(figs.eegbands, '-djpeg', '-r300', fullfile(figpath,'EEG_HFO_Bands'));
    print(figs.hfo,      '-djpeg', '-r300', fullfile(figpath,'HFO_Extraction'));
    close(figs.eegbands);
    close(figs.hfo);
    
    %%
    disp(' ');
    
  end

end