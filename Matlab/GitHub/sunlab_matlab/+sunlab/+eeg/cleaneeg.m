function cleandat = cleaneeg(eegdat, cfg_)
%% Clean EEG recording of line noise and apply bandpass filter
%   cleandat = cleaneeg(eegdat, cfg)
%  Calls cleanline (EEGLAG/Chronux plugin) to remove line noise, then
%  Apply zero-phase butterworth bandpass filter.
%
% Input:
%  eegdat - eeg data struct()
%   .data    -  Channel x Samples eeg data
%   .fs      -  Sampling frequency in Hz
%
%  cfg    - configuration struct()
%   .butter_order  -  Butterworth bandpass filter order (default: 4, mimic TDT's 3-650Hz filter)
%   .banpdass__hz  -  [start end] of the passband in Hz (default: [8 1300], mimic TDT's 3-650Hz filter)
%   .linefreq__hz  -  Line noise frequenct in Hz (default: 60, all harmonics within bandpass range filtered)
%
% Output:
%   cleandat - eeg data struct() as eegat input
%     .data   -  Channel x Samples of cleanline'd and bandpass-filtered eeg data
%     .fs     -  Sampling frequency in Hz
%     .cfg    -  configuration information

  VERSION = 'v2.3, 2024.3.12';

  cfg = struct('banpdass__hz', [4 650], 'linefreq__hz', 60);
  
  % Handpicked values
  cfg.SlidingWinLength = 2;
  cfg.SlidingWinStep   = 2;
  cfg.Bandwidth        = 2;
  cfg.LineAlpha        = 0.1;
  cfg.PaddingFactor    = 0;

  % User override
  if exist('cfg_','var')
    FF = fieldnames(cfg_);
    for ff = 1:numel(FF), cfg.(FF{ff}) = cfg_.(FF{ff}); end
  end
  maxLineFreq = ceil(cfg.banpdass__hz(2) / cfg.linefreq__hz);
  cfg.LineFrequencies  = cfg.linefreq__hz * (1:maxLineFreq);

  % Resolve frequences t0 0.01 Hz
  % cfg.PaddingFactor    = 0;nextpow2(100 / cfg.SlidingWinLength);
  % cfg.PaddingFactor    = max(cfg.PaddingFactor, 5);
  cfg
  
  % Update EEG data structure to be compatible for cleanline
  cleandat         = eegdat;
  cleandat.srate   = eegdat.fs;
  cleandat.nbchan  = size(eegdat.data,1);
  cleandat.pnts    = size(eegdat.data,2);
  cleandat.trials  = 1;
  cleandat.icawinv = [];
  cleandat.icaact  = [];
  cleandat.name    = ['cleaneeg_',cleandat.name];

  % Don't process empty channels to save time
  nonzero1 = sum(abs(cleandat.data),2) ~= 0;
  
  % Zero-phase high-pass filtering
  % - Use ZPK -> SOS filter so that low-cut does not produce NaNs
  [filtZ1,filtP1,filtK1] = butter(4, cfg.banpdass__hz(1)/(eegdat.fs/2), 'high');
  [filtS1,filtG1] = zp2sos(filtZ1,filtP1,filtK1);
  cleandat.data(nonzero1,:) = filtfilt(filtS1,filtG1,cleandat.data(nonzero1,:)')'; 

  % % % PCA
  % % [pc_coeff, pc_score] = pca(cleandat.data');
  % % cleandat.data = pc_score';
  
  % Exclude excessive signals from cleanline to reduce cleaning artefacts
  SD_THRESHOLD = 1;
  sddat = quantile(abs(cleandat.data),0.975,2);
  nonzero2 = sddat ~= 0;
  zdat  = cleandat.data(nonzero2,:) ./ sddat(nonzero2);
  czdat = max(min(zdat,SD_THRESHOLD),-SD_THRESHOLD);
  exdat = zdat - czdat;
  all_data = cleandat.data;
  cleandat.data = czdat;

  % Execute cleanline
  % warning off
  % [cleandat.data, zapline_cfg, zapline_out] = clean_data_with_zapline_plus(cleandat.data,round(cleandat.fs),'noisefreqs',cfg.LineFrequencies([1 3]),'adaptiveNremove',0,'fixedNremove',1,'detailedFreqBoundsUpper',[-0.2 0.2],'detailedFreqBoundsLower',[-1 1],'adaptiveSigma',0,'plotResults',0);
  % warning on
  % % npreclean = round(10 * cleandat.fs * cfg.SlidingWinLength);
  % % preclean  = cleandat;
  % % preclean.data = preclean.data(:,1:npreclean);
  % % [~, Sorig, Sclean, f, amps, freqs_pre, ~] = cleanline('EEG',preclean,'ScanForLines',1,'LineFrequencies',cfg.LineFrequencies,'SlidingWinLength',cfg.SlidingWinLength,'Bandwidth',cfg.Bandwidth);
  % % cfg.LineFrequencies = freqs_pre{1}{1};
  
  [cleandat, Sorig, Sclean, f, amps, freqs, cleanline_cfg] = cleanline( ...
    'EEG',              cleandat, ...
    'ScanForLines',     1, ...
    'LineAlpha',        cfg.LineAlpha, ...
    'LineFrequencies',  cfg.LineFrequencies, ...
    'SlidingWinLength', cfg.SlidingWinLength, ...
    'SlidingWinStep',   cfg.SlidingWinStep, ...
    'PaddingFactor',    cfg.PaddingFactor, ...
    'Bandwidth',        cfg.Bandwidth, ...
    'MultiChan',        true, ...
    'ComputeSpectralPower', false ...
  );

  cleandat.data = cleandat.data + exdat;
  cleandat.data = cleandat.data .* sddat(nonzero2);
  all_data(nonzero2,:) = cleandat.data;
  cleandat.data = all_data;
  cleanline_cfg.VERSION = VERSION;
  
  cleandat = rmfield(cleandat, {'srate','nbchan','pnts','trials','icawinv','icaact'});
  cfg.cleanline_cfg = rmfield(cleanline_cfg,'EEG');
  % cfg.cleanline_cfg.zapline = zapline_cfg;  

  % % % iPCA
  % % cleandat.data = pc_coeff * cleandat.data;
  

  % Zero-phase hi-pass filtering
  % - Use ZPK -> SOS filter so that low-cut does not produce NaNs
  [filtZ2,filtP2,filtK2] = butter(4, cfg.banpdass__hz(2)/(eegdat.fs/2), 'low');
  [filtS2,filtG2] = zp2sos(filtZ2,filtP2,filtK2);
  cleandat.data(nonzero1,:) = filtfilt(filtS2,filtG2,cleandat.data(nonzero1,:)')';
  
  % Keep a record of the configuration
  cleandat.cleaneeg_cfg  = cfg;

end