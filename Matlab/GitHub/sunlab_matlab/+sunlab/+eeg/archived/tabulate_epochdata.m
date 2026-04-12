function epochs = tabulate_epochdata(blockpath)

persistent lastdir;

VERSION = 'v0.1 2020.10.23';

cfg.epochrange__sec = [-15 45];

%% Preparation
if ~exist('lastdir','var')
  lastdir = '.';
end

% Ask for data path
if ~exist('blockpath', 'var')
  blockpath = uigetdir(lastdir);
  if blockpath(1) == 0
    disp('epochgo: Cancelled by user.');
    return;
  end
end
lastdir = fileparts(blockpath);
[~,blockname] = fileparts(blockpath);


%% Load EEG data

datapath = fullfile(blockpath,'matlab_eeggo');

disp(['Loading data from "',datapath,'" ...']);

%   save(fullfile(datapath,'eeggo_config'),'-struct','cfg');
%   save(fullfile(datapath,'data_tdtraw'),'-struct','data_raw');
%   save(fullfile(datapath,'data_trong'),'-struct','data_trong');
%   save(fullfile(datapath,'eegbands_tdtraw'),'-struct','eegbands_raw');
data_filt             = load(fullfile(datapath,'data_filt'));
data_filt_rmstim      = load(fullfile(datapath,'data_filt_rmstim'));
eegpower              = load(fullfile(datapath,'eegpower_hfo'));
hfo                   = load(fullfile(datapath,'hfo'));


%% Identify Epochs
T = table();
T.Onset__sec    = data_filt_rmstim.epocs.Brst.onset;
T.TDTBlock(:)   = string(blockname);
T.EpochNumber   = (1:height(T))';
T = T(:,[2 3 1]);

T.Duration__sec    = data_filt_rmstim.epocs.Brst.offset - data_filt_rmstim.epocs.Brst.onset;
T.PulseWidth__ms(:) = 1000*median(data_filt_rmstim.epocs.Pls_.offset-data_filt_rmstim.epocs.Pls_.onset);
T.PulseFreq__hz(:)  = 1/mode(diff(data_filt_rmstim.epocs.Pls_.onset));


%% Read epoch data
fs = data_filt_rmstim.streams.Raw1.fs;
eegtt = (0:size(data_filt_rmstim.streams.Raw1.data,2)-1) / fs;
cfg.epochidx = round(fs * cfg.epochrange__sec);
epochidx = cfg.epochidx(1):cfg.epochidx(2);

histT = hfo.ripple{1}.histT__sec;
cfg.histidx = round(cfg.epochrange__sec / hfo.ripple{1}.hist_cfg.binsize__sec);
histidx = cfg.histidx(1):cfg.histidx(2);


T.EEGfs__hz(:) = fs;
T.HistBinsize__sec(:) = hfo.ripple{1}.hist_cfg.binsize__sec;
T.EEGidx0(:)   = find(epochidx==0);
T.Histidx0(:)  = find(histidx==0);
for ii = 1:height(T)
  [~, idx0] = min(abs(eegtt - T.Onset__sec(ii)));
  tmask = idx0 + epochidx;
  T.EEG_filt{ii}          = {data_filt.streams.Raw1.data(1,tmask)};
  T.EEG_filt_rmstim{ii}   = {data_filt_rmstim.streams.Raw1.data(1,tmask)};
  T.Power_baseband{ii}    = {eegpower.bands.base(1,tmask)};
  T.Power_rippleband{ii}  = {eegpower.bands.ripple(1,tmask)};
  T.Power_fripband{ii}    = {eegpower.bands.fastrip(1,tmask)};
  T.Power_baseband{ii}    = {eegpower.bands.base(1,tmask)};
  T.Power_ripple_all{ii}  = {eegpower.ripple.allseg(1,tmask)};
  T.Power_ripple_nono{ii} = {eegpower.ripple.isolate(1,tmask)};
  T.Power_frip_all{ii}    = {eegpower.fastrip.allseg(1,tmask)};
  T.Power_frip_nono{ii}   = {eegpower.fastrip.isolate(1,tmask)};

  T.HFO_ripple_all{ii}    = intersect(tmask, hfo.ripple{1}.starti) - idx0;
  T.HFO_ripple_nono{ii}   = intersect(tmask, hfo.ripple{1}.isolate_starti) - idx0;
  T.HFO_frip_all{ii}      = intersect(tmask, hfo.fastrip{1}.starti) - idx0;
  T.HFO_frip_nono{ii}     = intersect(tmask, hfo.fastrip{1}.isolate_starti) - idx0;
  
  [~, idx0] = min(abs(histT - T.Onset__sec(ii)));
  tmask = idx0 + histidx;
  T.HFOhist_ripple_all{ii}  = {hfo.ripple{1}.hist(tmask)};
  T.HFOhist_ripple_nono{ii} = {hfo.ripple{1}.isolate_hist(tmask)};
  T.HFOhist_frip_all{ii}    = {hfo.fastrip{1}.hist(tmask)};
  T.HFOhist_frip_nono{ii}   = {hfo.fastrip{1}.isolate_hist(tmask)};
  
end

%%
epochs = struct('table', T, 'cfg', cfg);
epochs.README = getREADME();

  %% Self description
  function readme = getREADME()
    readme = struct();
    readme.cfg.epochrange__sec  = 'Time segment to extract EEG data relative to epoch onset (sec)';
    readme.cfg.epochidx         = 'Relative EEG [start end] segment indices about epoch onset';
    readme.cfg.histidx          = 'Relative HFO histogram [start end] indices about epoch onset';
    readme.table.TDTBlock       = 'TDT block bame';
    readme.table.EpochNumber    = 'Epoch number in sequential order';
    readme.table.Onset__sec     = 'Epoch onset fro start of recording (sec)';
    readme.table.Duration__sec  = 'Duration of stim train (sec)';
    readme.table.PulseWidth__ms = 'Stim pulse duration (ms)';
    readme.table.PulseFreq__hz  = 'Frequency of stim pulses (Hz)';
    readme.table.EEGfs__hz      = 'Sampling rate for EEG and Power data (Hz)';
    readme.table.HistBinsize__sec    = 'Binsize of HFO histogram counts (sec)';
    readme.table.EEGidx0             = 'Index of t=0 for EEG and Power data';
    readme.table.Histidx0            = 'Index of t=0 for HFO histogram';
    readme.table.EEG_filt            = 'Filtered EEG signal';
    readme.table.EEG_filt_rmstim     = 'Filtered EEG signal with stim artefact remove';
    readme.table.Power_baseband      = 'Power of EEG band 3-80 Hz';
    readme.table.Power_rippleband    = 'Power of Ripple band 80-200 Hz'; 
    readme.table.Power_fripband      = 'Power of Fast Ripple band 250-500 Hz';
    readme.table.Power_ripple_all    = 'Power of identified Ripple segments';
    readme.table.Power_ripple_nono   = 'Power of non-overlapping Ripple segments';
    readme.table.Power_frip_all      = 'Power of identified Fast Ripple segments';
    readme.table.Power_frip_nono     = 'Power of non-overlapping Fast Ripple segments';
    readme.table.HFO_ripple_all      = 'Epoch relative start indices of identified Ripple segments';
    readme.table.HFO_ripple_nono     = 'Epoch relative start indices of non-overlapping Ripple segments';
    readme.table.HFO_frip_all        = 'Epoch relative start indices of identified Fast Ripple segments';
    readme.table.HFO_frip_nono       = 'Epoch relative start indices of non-overlapping Fast Ripple segments';
    readme.table.HFOhist_ripple_all  = 'Histogram counts of identified Ripple segments';
    readme.table.HFOhist_ripple_nono = 'Histogram counts of non-overlapping Ripple segments';
    readme.table.HFOhist_frip_all    = 'Histogram counts of identified Fast Ripple segments';
    readme.table.HFOhist_frip_nono   = 'Histogram counts of non-overlapping Fast Ripple segments';
  end


end