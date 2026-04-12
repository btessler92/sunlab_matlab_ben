function epochs = epochgo(blockpath, sztable)

% TODO:  HYP/LVF typing
% TODO:  Individual seizure spectrogram EEG review

persistent lastdir;

cfg.VERSION = 'v1.0 2020.11.23';

cfg.epochrange__sec   = [-15 45];
cfg.pulserange__ms    = [-50 100];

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
cfg.blockname = string(blockname);

%% Load EEG data

datapath = fullfile(blockpath,'matlab_eeggo');

disp(['Loading data from "',datapath,'" ...']);

data_raw = load(fullfile(datapath,'data_tdtraw'));
data_raw.streams.Raw1.data = data_raw.streams.Raw1.data(data_raw.README.ipsi_CA1_channel,:);

data_rmstim = load(fullfile(datapath,'data_rmstim_filt'));
eegbands    = load(fullfile(datapath,'eegbands_rmstim_filt'));
eegpower    = load(fullfile(datapath,'eegpower_hfo'));
hfo         = load(fullfile(datapath,'hfo'));


%% Read epoch-aligned data
eptable = table();
eptable.Onset__sec    = data_rmstim.epocs.Brst.onset;
eptable.TDTBlock(:)   = cfg.blockname;
eptable.EpochNumber   = (1:height(eptable))';
eptable = eptable(:,[2 3 1]);

eptable.Duration__sec     = data_rmstim.epocs.Brst.offset - data_rmstim.epocs.Brst.onset;
eptable.PulseWidth__ms(:) = 1000*median(data_rmstim.epocs.Pls_.offset-data_rmstim.epocs.Pls_.onset);
eptable.PulseFreq__hz(:)  = 1/mode(diff(data_rmstim.epocs.Pls_.onset));

fs = data_rmstim.streams.Raw1.fs;
cfg.fs__hz = fs;

eegtt = (0:size(data_rmstim.streams.Raw1.data,2)-1) / fs;
cfg.epochidx = round(fs * cfg.epochrange__sec);
epochidx = cfg.epochidx(1):cfg.epochidx(2);
cfg.epochTS__sec = epochidx / fs;

histT = hfo.ripple.histT__sec;
cfg.ehistidx = round(cfg.epochrange__sec / hfo.ripple.hist_cfg.binsize__sec);
histidx = cfg.ehistidx(1):cfg.ehistidx(2);

eptable.EEGfs__hz(:) = fs;
eptable.HistBinsize__sec(:) = hfo.ripple.hist_cfg.binsize__sec;
eptable.EEGidx0(:)   = find(epochidx==0);
eptable.Histidx0(:)  = find(histidx==0);

% Extraction power and EEG
epoch0 = zeros(height(eptable),1);
ehist0 = zeros(height(eptable),1);
for ii = 1:height(eptable)
  [~, epoch0(ii)] = min(abs(eegtt - eptable.Onset__sec(ii)));
  [~, ehist0(ii)]  = min(abs(histT - eptable.Onset__sec(ii)));
end

[XX,YY] = meshgrid(epochidx, epoch0);
XY = XX + YY;

Teeg = table();
Teeg.EEG_raw           = data_raw.streams.Raw1.data(XY);
Teeg.EEG_rmstim        = data_rmstim.streams.Raw1.data(XY);
Teeg.Power_baseband    = eegpower.bands.base(XY);
Teeg.Power_rippleband  = eegpower.bands.ripple(XY);
Teeg.Power_fripband    = eegpower.bands.fastrip(XY);
Teeg.Power_baseband    = eegpower.bands.base(XY);
Teeg.Power_ripple_all  = eegpower.ripple.allseg(XY);
Teeg.Power_ripple_nono = eegpower.ripple.isolate(XY);
Teeg.Power_frip_all    = eegpower.fastrip.allseg(XY);
Teeg.Power_frip_nono   = eegpower.fastrip.isolate(XY);
eptable.EEG = Teeg;

% Extract HFO histogram
[XX,YY] = meshgrid(histidx, ehist0);
XY = XX + YY;
Thist = table();
Thist.ripple_all  = hfo.ripple.hist(XY);
Thist.ripple_nono = hfo.ripple.isolate_hist(XY);
Thist.frip_all    = hfo.fastrip.hist(XY);
Thist.frip_nono   = hfo.fastrip.isolate_hist(XY);
eptable.HFOhist   = Thist;

%% Read pulse-aligned data
pstable = table();
pstable.Onset__sec     = data_rmstim.epocs.Pls_.onset;
pstable.TDTBlock(:)    = cfg.blockname;
pstable.EpochNumber(:) = 0.0;
pstable.PulseNumber(:) = 0;
pstable = pstable(:,[2 3 4 1]);

% t2p = diff(data_filt_rmstim.epocs.Pls_.onset);
% pstable.Time2PrevPulse__sec(2:end)   = t2p;
% pstable.Time2NextPulse__sec(1:end-1) = t2p;
% pstable.Time2PrevPulse__sec(1)       = Inf;
% pstable.Time2PrevPulse__sec(end)     = Inf;

for bb = 1:numel(data_rmstim.epocs.Brst.onset)
  pmask = (data_rmstim.epocs.Pls_.onset >= data_rmstim.epocs.Brst.onset(bb));
  pstable.EpochNumber = pstable.EpochNumber + pmask;
  pstable.PulseNumber(pmask) = (1:sum(pmask))';
end

pstable.PulseWidth__ms(:) = 1000*(data_rmstim.epocs.Pls_.offset-data_rmstim.epocs.Pls_.onset);

% eegtt = (0:size(data_filt_rmstim.streams.Raw1.data,2)-1) / fs;
cfg.pulseidx = round(fs * cfg.pulserange__ms/1000);
pulseidx = cfg.pulseidx(1):cfg.pulseidx(2);
cfg.pulseTS__ms = 1000 * pulseidx / fs;

pstable.EEGfs__hz(:) = fs;
pstable.EEGidx0(:)   = find(epochidx==0);

pulse0 = round(pstable.Onset__sec * fs);
% for ii = 1:height(P)
%   [~, pulse0(ii)] = min(abs(eegtt - P.Onset__sec(ii)));
% end
[XX,YY] = meshgrid(pulseidx, pulse0);
XY = XX + YY;
Peeg = table();
Peeg.EEG_raw          = data_raw.streams.Raw1.data(XY);
Peeg.EEG_rmstim       = data_rmstim.streams.Raw1.data(XY);
Peeg.Power_baseband   = (eegbands.data.base(XY)    / eegpower.cfg.normbase.base)    .^2;
Peeg.Power_rippleband = (eegbands.data.ripple(XY)  / eegpower.cfg.normbase.ripple)  .^2;
Peeg.Power_fripband   = (eegbands.data.fastrip(XY) / eegpower.cfg.normbase.fastrip) .^2;
pstable.EEG = Peeg;

Phfo = table();
emptythfo   = repmat({hfo.ripple.segments([],:)}, height(pstable), 1);
Phfo.ripple = emptythfo;
Phfo.frip   = emptythfo;
for ii = 1:height(pstable)
  tmask = XY(ii,:);
  
  [~,idx] = intersect(hfo.ripple.segments.starti, tmask);
  if ~isempty(~idx)
    Phfo.ripple{ii}  = hfo.ripple.segments(idx,:);
    Phfo.ripple{ii}.start__sec = Phfo.ripple{ii}.start__sec - pstable.Onset__sec(ii);
    Phfo.ripple{ii}.end__sec   = Phfo.ripple{ii}.end__sec   - pstable.Onset__sec(ii);
  end
  
  [~,idx] = intersect(hfo.fastrip.segments.starti, tmask);
  if ~isempty(~idx)
    Phfo.frip{ii} = hfo.fastrip.segments(idx,:);
    Phfo.frip{ii}.start__sec = Phfo.frip{ii}.start__sec - pstable.Onset__sec(ii);
    Phfo.frip{ii}.end__sec   = Phfo.frip{ii}.end__sec   - pstable.Onset__sec(ii);
  end
end
pstable.HFOlist = Phfo;


%%
epochs = struct('eptable', eptable, 'pstable', pstable, 'cfg', cfg);
epochs.README = getREADME();

epochs.eptable.hasSeizures(:)       = false;
epochs.eptable.SeizureType(:)       = "";
epochs.eptable.SeizureOnset__sec(:) = nan;
epochs.pstable.inSeizureEpoch(:)    = false;
epochs.pstable.SeizureType(:)       = "";
epochs.pstable.Time2SeizureOnset__sec(:) = nan;
epochs.cfg.seizureEpochs    = [];
epochs.cfg.nonSeizureEpochs = 1:height(epochs.eptable);


%% If sztable is available
if ~exist('sztable','var')
  % Look for file
  if exist(fullfile(datapath,'sztable.mat'), 'file')
    sztable = load(fullfile(datapath,'sztable'));
    sztable = sztable.sztable;
  else
    sztable = table();
  end
end

if ~isempty(sztable)
   
  szEpochs = unique(sztable.Epoch)';
  for ii = 1:height(sztable)
    if ii > 1 && sztable.Epoch(ii) == sztable.Epoch(ii-1)
      continue;   % skip repeated epochs
    end
    eidx = epochs.eptable.EpochNumber == sztable.Epoch(ii);
    epochs.eptable.hasSeizures(eidx)  = true;
    epochs.eptable.SeizureType(eidx)  = sztable.SeizureType(ii);
    epochs.eptable.SeizureOnset__sec(eidx) = sztable.EpochOffset__sec(ii);
        
    pidx = epochs.pstable.EpochNumber == sztable.Epoch(ii);
    epochs.pstable.inSeizureEpoch(pidx) = true;
    epochs.pstable.SeizureType(pidx)    = sztable.SeizureType(ii);
    epochs.pstable.Time2SeizureOnset__sec(pidx) = ...
      epochs.pstable.Onset__sec(pidx) - sztable.StartTime__sec(ii);
  end
  epochs.cfg.seizureEpochs    = szEpochs;
  epochs.cfg.nonSeizureEpochs = setdiff(epochs.cfg.nonSeizureEpochs, szEpochs);
  
end

%% save data
save(fullfile(datapath,'epochTable'),'-struct','epochs');

figTitle   = [blockname,': Epoch summary (n=',num2str(height(epochs.eptable)),')'];
figs.epoch = sunlab.eeg.plot_epochsz_summary(figTitle, epochs.eptable, epochs.cfg);

figTitle   = [blockname,': Stim Pulse summary (n=',num2str(height(epochs.pstable)),')'];
figs.pulse = sunlab.eeg.plot_pulse_summary(figTitle, epochs.pstable, epochs.cfg);

savefig(figs.epoch, fullfile(datapath,'figs','Epoch_Summary'), 'compact');
savefig(figs.pulse, fullfile(datapath,'figs','Pulse_Summary'), 'compact');
print(figs.epoch, '-djpeg', '-r300', fullfile(datapath,'figs','Epoch_Summary'));
print(figs.pulse, '-djpeg', '-r300', fullfile(datapath,'figs','Pulse_Summary'));


  %% Self description
  function readme = getREADME()
    readme = struct();
    readme.cfg.blockname        = 'TDT block bame';
    readme.cfg.fs__hz           = 'Sampling rate for EEG and Power data (Hz)';
    readme.cfg.epochrange__sec  = 'Time segment to extract EEG data relative to epoch onset (sec)';
    readme.cfg.epochidx         = 'Relative EEG [start end] segment indices about epoch onset';
    readme.cfg.ehistidx         = 'Relative HFO histogram [start end] indices about epoch onset';
    readme.cfg.pulserange__ms   = 'Time segment to extract EEG data relative to stim pulse onset (ms)';
    readme.cfg.pulseidx         = 'Relative EEG [start end] segment indices about pulse onset';
    readme.cfg.seizureEpochs    = 'Epochs with recorded seizures';
    readme.cfg.nonSeizureEpochs = 'Epochs with no recorded seizures';
    
    readme.eptable.README         = 'Epoch aligned data';
    readme.eptable.TDTBlock       = 'TDT block bame';
    readme.eptable.EpochNumber    = 'Epoch number in sequential order';
    readme.eptable.Onset__sec     = 'Epoch onset from start of recording (sec)';
    readme.eptable.Duration__sec  = 'Duration of stim train (sec)';
    readme.eptable.PulseWidth__ms = 'Stim pulse duration (ms)';
    readme.eptable.PulseFreq__hz  = 'Frequency of stim pulses (Hz)';
    readme.eptable.hasSeizures    = 'True if seizures are detected within this Epoch';
    readme.eptable.SeizuresType   = 'Type of the first seizure detected in the Epoch';
    readme.eptable.EEGfs__hz      = 'Sampling rate for EEG and Power data (Hz)';
    readme.eptable.HistBinsize__sec = 'Binsize of HFO histogram counts (sec)';
    readme.eptable.EEGidx0        = 'Index of t=0 for EEG and Power data';
    readme.eptable.Histidx0       = 'Index of t=0 for HFO histogram';
    readme.eptable.EEG.EEG_raw           = 'Filtered EEG signal';
    readme.eptable.EEG.EEG_rmstim        = 'Filtered EEG signal with stim artefact remove';
    readme.eptable.EEG.Power_baseband    = 'Power of EEG band 3-80 Hz';
    readme.eptable.EEG.Power_rippleband  = 'Power of Ripple band 80-200 Hz'; 
    readme.eptable.EEG.Power_fripband    = 'Power of Fast Ripple band 250-500 Hz';
    readme.eptable.EEG.Power_ripple_all  = 'Power of identified Ripple segments';
    readme.eptable.EEG.Power_ripple_nono = 'Power of non-overlapping Ripple segments';
    readme.eptable.EEG.Power_frip_all    = 'Power of identified Fast Ripple segments';
    readme.eptable.EEG.Power_frip_nono   = 'Power of non-overlapping Fast Ripple segments';
    readme.eptable.HFOhist.ripple_all    = 'Histogram counts of identified Ripple segments';
    readme.eptable.HFOhist.ripple_nono   = 'Histogram counts of non-overlapping Ripple segments';
    readme.eptable.HFOhist.frip_all      = 'Histogram counts of identified Fast Ripple segments';
    readme.eptable.HFOhist.frip_nono     = 'Histogram counts of non-overlapping Fast Ripple segments';
    
    readme.pstable.README         = 'Stim pulse aligned data';
    readme.pstable.TDTBlock       = 'TDT block bame';
    readme.pstable.EpochNumber    = 'Epoch number in sequential order';
    readme.pstable.PulseNumber    = 'Pulse number in sequential order within corresponding epoch';
    readme.pstable.Onset__sec     = 'Pulse onset from start of recording (sec)';
    readme.pstable.PulseWidth__ms = 'Stim pulse duration (ms)';
    readme.pstable.inSeizureEpoch = 'True if pulse is within an epoch with a seizure';
    readme.pstable.SeizuresType   = 'Type of the first seizure detected in the Epoch';
    readme.pstable.Time2SeizureOnset__sec = 'Time from start of pulse to start of seizure (sec)';
    readme.pstable.EEGfs__hz      = 'Sampling rate for EEG and Power data (Hz)';
    readme.pstable.EEGidx0        = 'Index of t=0 for EEG and Power data';
    readme.pstable.EEG.EEG_raw           = 'Filtered EEG signal';
    readme.pstable.EEG.EEG_rmstim        = 'Filtered EEG signal with stim artefact remove';
    readme.pstable.EEG.Power_baseband    = 'Power of EEG band 3-80 Hz';
    readme.pstable.EEG.Power_rippleband  = 'Power of Ripple band 80-200 Hz'; 
    readme.pstable.EEG.Power_fripband    = 'Power of Fast Ripple band 250-500 Hz';
    readme.pstable.HFOlist.ripple = 'List of identified Ripple segments';
    readme.pstable.HFOlist.frip   = 'List of identified Fast Ripple segments';
    
  end


end