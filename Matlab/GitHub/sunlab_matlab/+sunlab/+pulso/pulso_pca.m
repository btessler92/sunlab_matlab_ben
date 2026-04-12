function [out, raw] = pulso_pca(streamdat, mode, cfg)
%% Calculate Pullsogram PCA
%   out = pulso_pca(streamdat, mode, cfg)
%
% Required cfg fields:
%   cfg.eeg_channel
%   cfg.pulse.onset__sec
%   cfg.pulse.offset__sec
%   cfg.pulse.length__ms
%   cfg.burst.onset__sec
%   cfg.burst.offset__sec
%   cfg.burst.seizure
%
% Spectrogram mode extrat cfg fields:
%   cfg.spectro.window__sec
%   cfg.spectro.overlap__pc
%   cfg.spectro.maxfreq__hz
%
% Optional cfg fields:
%   cfg.pca_window__sec
%   cfg.smooth_eeg__ms
%   cfg.smooth_pulso__sec
%   cfg.paroxymal_offset__sec

VERSION = 'v1.0, 2022.5.16';

cfg.pulse.fs__Hz = 1 / median(diff(cfg.pulse.onset__sec));

% Optional config
if ~isfield(cfg,'smooth_eeg__ms')
  cfg.smooth_span_eeg = 1;
else
  cfg.smooth_span_eeg = 2*round(cfg.smooth_eeg__ms * streamdat.fs / 1000 / 2) + 1;
end
if ~isfield(cfg,'smooth_pulso__sec')
  cfg.smooth_span_pulso = 1;
  cfg.smooth_span_pca   = 1;
else
  cfg.smooth_span_pulso = 2*round(cfg.smooth_pulso__sec * cfg.pulse.fs__Hz / 2) + 1;
  cfg.smooth_span_pca   = 2*round(cfg.smooth_span_pulso/8) + 1;
end
if ~isfield(cfg,'pca_window__sec')
  cfg.pca_window__sec = [-120 120];
end
if ~isfield(cfg,'paroxymal_offset__sec')
  cfg.paroxymal_offset__sec = 2;
end

%% Calculate pulsogram
eegdat        = struct();
eegdat.fs     = streamdat.fs;
eegdat.data   = 1e6*streamdat.data(cfg.eeg_channel,:);

% Smooth eeg
if cfg.smooth_span_eeg > 1
  eegdat.data = smoothdata(eegdat.data,2,'sgolay',cfg.smooth_span_eeg);
end

out = struct();
out.mode = string(mode);
out.cfg  = cfg;
out.base = [];
switch out.mode
  case "pulsogram"
    pulso = sunlab.eeg.pulsogram(eegdat, cfg.pulse.onset__sec - cfg.pulse.pre_pulse__ms/1000, cfg.pulse.length__ms);
    pulso.pulseT__ms = pulso.pulseT__ms - cfg.pulse.pre_pulse__ms;
    raw = pulso;
    tmask = pulso.pulseT__ms >= cfg.pca_pulse_win__ms(1) & pulso.pulseT__ms <= cfg.pca_pulse_win__ms(2);
    pulso.psnip = pulso.psnip(tmask,:);
    out.base.pulse_msq = mean(pulso.psnip.^2,1);
    out.base.pulse_msq_stim = mean(out.base.pulse_msq(:,pulso.stim),2);
    out.base.reg    = sqrt((out.base.pulse_msq + out.base.pulse_msq_stim) / 2);
    out.base.data   = pulso.psnip ./ out.base.reg;
    out.base.xx     = pulso.pulseOn__sec;
    out.base.yy     = pulso.pulseT__ms(tmask);
    out.base.xlabel = "pulseOn__sec";
    out.base.ylabel = "pulseT__ms";

  case "power_pulsogram"
    eegdat.data = hilbert(eegdat.data);
    eegdat.data = 20*log10(abs(eegdat.data));
    pulso = sunlab.eeg.pulsogram(eegdat, cfg.pulse.onset__sec - cfg.pulse.pre_pulse__ms/1000, cfg.pulse.length__ms);
    pulso.pulseT__ms = pulso.pulseT__ms - cfg.pulse.pre_pulse__ms;
    raw = pulso.psnip;
    tmask = pulso.pulseT__ms >= cfg.pca_pulse_win__ms(1) & pulso.pulseT__ms <= cfg.pca_pulse_win__ms(2);
    pulso.psnip = pulso.psnip(tmask,:);
    out.base.pulse_mean = mean(pulso.psnip,1);
    out.base.data   = pulso.psnip - out.base.pulse_mean;
    out.base.xx     = pulso.pulseOn__sec;
    out.base.yy     = pulso.pulseT__ms(tmask);
    out.base.xlabel = "pulseOn__sec";
    out.base.ylabel = "pulseT__ms";
    
  case "spectrogram"
    scfg = struct('spwin__s',cfg.spectro.window__sec,'spovl__pc',cfg.spectro.overlap__pc/100);
    spectro = sunlab.eeg.getEEGSpectro(eegdat.data, eegdat.fs, scfg);
    raw = spectro.spectro;
    fmask = spectro.spectroF >= cfg.pca_frequency_win__Hz(1) & spectro.spectroF <= cfg.pca_frequency_win__Hz(2);
    spectro.spectroP = spectro.spectroP(fmask,:);    
    out.base.spectroF_mean = mean(spectro.spectroP,2);
    out.base.data   = spectro.spectroP - out.base.spectroF_mean;
    out.base.spectroT_mean = mean(out.base.data,1);
    out.base.data   = out.base.data - out.base.spectroT_mean;
    out.base.xx     = spectro.spectroT;
    out.base.yy     = spectro.spectroF(fmask);
    out.base.xlabel = "spectroT__sec";
    out.base.ylabel = "spectroF__hz";
    out.base.scfg   = scfg;
    
    cfg.pulse.fs = 1 / mean(diff(spectro.spectroT));
    if isfield(cfg,'smooth_pulso__sec')
      cfg.smooth_span_pulso = round(cfg.smooth_pulso__sec * cfg.pulse.fs);
      cfg.smooth_span_pca   = round(cfg.smooth_span_pulso/4);
    end
    
    if isfield(cfg.spectro,'maxfreq__hz') && cfg.spectro.maxfreq__hz ~= 0
      fmask = out.base.yy <= cfg.spectro.maxfreq__hz;
      out.base.yy   = out.base.yy(fmask);
      out.base.data = out.base.data(fmask,:);
    end

  otherwise
    return;
end

% smooth pulsogram
if cfg.smooth_span_pulso > 1
  out.base.data_unsmoothed = out.base.data;
  out.base.data = smoothdata(out.base.data,2,'sgolay',cfg.smooth_span_pulso);
%   for ii = 1:size(out.base.data,1)
%     out.base.data(ii,:) = smooth(out.base.data(ii,:),cfg.smooth_span_pulso,'sgolay');
%   end  
end

% pca window
tmask = out.base.xx >= cfg.burst.onset__sec(1)   +cfg.pca_window__sec(1) & ...
        out.base.xx <= cfg.burst.offset__sec(end)+cfg.pca_window__sec(2);
out.base.xx   = out.base.xx(tmask);
out.base.data = out.base.data(:,tmask); 
out.base.reg  = out.base.reg(tmask);
out.base.pulse_msq  = out.base.pulse_msq(tmask);
if cfg.smooth_span_pulso > 1
  out.base.data_unsmoothed = out.base.data_unsmoothed(:,tmask); 
end


% z-score base
out.base.rms  = sqrt(mean(out.base.data(:).^2));
out.base.data = out.base.data / out.base.rms;

% contrasts
%   stimon vs stimoff
%   seizure vs noseizure
out.nEpoch = numel(cfg.burst.onset__sec);
out.time_base__sec  = out.base.xx;
out.contrast.stimon = zeros(size(out.base.xx));
for ii = 1:out.nEpoch
  bmask = out.base.xx >= cfg.burst.onset__sec(ii)  & ...
          out.base.xx <= cfg.burst.offset__sec(ii);
  out.contrast.stimon(bmask) = ii;
end
% out.contrast.seizure     = ismember(out.contrast.stimon, find(cfg.burst.seizure));
% out.contrast.non_seizure = out.contrast.stimon > 0 & ~out.contrast.seizure;
% out.contrast.naive       = out.contrast.stimon == 1 & out.contrast.seizure;
% out.contrast.breakthru   = out.contrast.stimon ~= 1 & out.contrast.seizure;


%% PCA
[out.PCA.coeff, out.PCA.score, out.PCA.latent] = pca(out.base.data','Centered',false);
out.PCA.yy = out.base.yy;
out.PCA.xx = out.base.xx;
out.PCA.xlabel = out.base.xlabel;
out.PCA.ylabel = out.base.ylabel;

% smoothed scores
if cfg.smooth_span_pca > 1
  out.PCA.score_unsmoothed = out.PCA.score;
  out.PCA.score = smoothdata(out.PCA.score,1,'sgolay',cfg.smooth_span_pca);
%   for ii = 1:size(out.PCA.score,2)
%     out.PCA.score(:,ii) = smooth(out.PCA.score(:,ii),cfg.smooth_span_pca,'sgolay');
%   end
end



%% PCA of single epochs

out.epPCA = cell(out.nEpoch,1);
for ii = 1:out.nEpoch
  ep_mask  = out.contrast.stimon == ii;
  [out.epPCA{ii}.coeff, out.epPCA{ii}.score, out.epPCA{ii}.latent] = pca(out.base.data(:,ep_mask)','Centered',false);
  out.epPCA{ii}.yy = out.base.yy;
  out.epPCA{ii}.xx = out.base.xx(ep_mask);
  out.epPCA{ii}.xlabel = out.base.xlabel;
  out.epPCA{ii}.ylabel = out.base.ylabel;
end
out.epPCA = cat(1, out.epPCA{:});


% To Paroxysmal point
if isfield(cfg,'szlist')
  out.epPCAP = cell(out.nEpoch,1);
  for ii = 1:out.nEpoch
    szidx = find(cfg.szlist.Epoch == ii);
    if ~isempty(szidx)
      ep_mask  = out.contrast.stimon == ii & out.base.xx <= cfg.szlist.ParoxysmalStart__sec(szidx)+2;
      [out.epPCAP{ii}.coeff, out.epPCAP{ii}.score, out.epPCAP{ii}.latent] = ...
        pca(out.base.data(:,ep_mask)','Centered',false);
      out.epPCAP{ii}.xx = out.base.xx(ep_mask);
    else
      out.epPCAP{ii}.coeff  = [];
      out.epPCAP{ii}.score  = [];
      out.epPCAP{ii}.latent = [];
      out.epPCAP{ii}.xx     = [];
    end
    out.epPCAP{ii}.yy = out.base.yy;
    out.epPCAP{ii}.xlabel = out.base.xlabel;
    out.epPCAP{ii}.ylabel = out.base.ylabel;
  end
  out.epPCAP = cat(1, out.epPCAP{:});
end


out.README = getREADME();


%%
function README = getREADME()
  README.DESCRIPTION          = ['Pulsogram PCA decompositions: ',VERSION];
  README.mode                 = 'Pulsogram extract mode';
  README.nEpoch               = 'Number of epochs in the recording';
  README.time_base__sec       = 'Timestamp for the x-axis pulsogram/pca data';
    
  README.base.DESCRIPTION     = 'Base pulsogram/spectrogram for PCA analysis';
  README.base.data            = 'Z-scored pulsogram/spectrogram data';
  README.base.data_unsmoothed = 'Original unsmooth pulsogram/spectrogram data';
  README.base.xx              = 'Timestamp along the x-axis';
  README.base.yy              = 'Timestamp or Frequency along the y-axis';
  README.base.xlabel          = 'x-axis label';
  README.base.ylabel          = 'y-axis label';
  README.base.rms             = 'RMS of the entire pulsogram';
  README.base.pulse_msq       = 'Mean squared of each y-strip of the pulsogram';
  README.base.pulse_msq_stim  = 'Mean squared of all the y-strips during stimulation';
  README.base.reg             = 'Regularation scaler for each pulsogram y-strip';
  
  README.PCA.DESCRIPTION      = 'PCA decompositions of the entire pulsogram/spectrogram';
  README.PCA.coeff            = 'PCA coefficients';
  README.PCA.score            = 'PCA scores';
  README.PCA.score_unsmoothed = 'Unsmoothed PCA scores';
  README.PCA.latent           = 'Power of each PC';
  README.PCA.yy               = 'Timestamp or Frequency along the y-axis';
  README.PCA.xx               = 'Timestamp along the x-axis';
  README.PCA.xlabel           = 'x-axis label';
  README.PCA.ylabel           = 'y-axis label';
  
  README.epPCA                = 'PCA decomposition for each epoch separately. Content the same as PCA.';  
  README.epPCAP               = 'PCA decomposition for each epoch separately only up to the Paroxysmal point + grace period. Content the same as PCA.'; 
  
  README.cfg.DESCRIPTION            = 'Configruation settings';
  README.cfg.eeg_channel            = 'EEG channel to process';
  README.cfg.smooth_eeg__ms         = 'Smoothing span for pulsogram y-axis (ms)';
  README.cfg.smooth_pulso__sec      = 'Smoothing span for pulsogram x-axis (sec)';
  README.cfg.smooth_span_eeg        = 'Smoothing span for pulsogram y-axis (#samples)';
  README.cfg.smooth_span_pulso      = 'Smoothing span for pulsogram x-axis (#samples)';
  README.cfg.pca_window__sec        = '[start end] pulsogram x-axis window wrt to each epoch for PCA analysis (sec)';
  README.cfg.pca_pulse_win__ms      = '[start end] pulsogram y-axis window for PCA analysis (ms)';
  README.cfg.pca_frequency_win__Hz  = '[start end] spectrogram y-axis window for PCA analysis (Hz)';
  README.cfg.smooth_span_pca        = 'Smoothing span for PCA scores (#samples)';
  README.cfg.paroxymal_offset__sec  = 'Grace time after the paroxysmal point to be included in analysis (sec)';

  README.cfg.pulse.DESCRIPTION      = 'Stimulus pulse information';
  README.cfg.pulse.pre_pulse__ms    = 'Amount of pre-pulse time for pulsogram extraction (ms)';
  README.cfg.pulse.offset_adjust__ms = 'EEG response offset adjustment (ms)';
  README.cfg.pulse.length__ms       = 'Duration of stimulus pulse (ms)';
  README.cfg.pulse.onset__sec       = 'Start of each stimulus pulse wrt to recording (sec)';
  README.cfg.pulse.offset__sec      = 'End of each stimulus pulse wrt to recording (sec)';
  README.cfg.pulse.fs__Hz           = 'Pulse frequency (Hz)';
    
  README.cfg.burst.DESCRIPTION      = 'Stimulation epoch (burst) information';
  README.cfg.burst.onset__sec       = 'Start of each stiumulation epoch wrt to recording (sec)';
  README.cfg.burst.offset__sec      = 'End of each stimulation epoch wrt to recording (sec)';
  README.cfg.burst.seizure          = 'TRUE if the seizure was marked for the corresponding epoch';

  README.contrast.DESCRIPTION       = 'base.xx indexing arrays';
  README.contrast.stimon            = 'Epoch number at each base.xx';
  
end

end
