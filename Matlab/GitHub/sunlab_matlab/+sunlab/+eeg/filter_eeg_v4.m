function [sigout, cfg] = filter_eeg(sigin, cfg)
%% filter_eeg.m
%   [sigout, cfg] = filter_eeg(sigin, cfg)
% Apply general noise filters on the sigin EEG.
%
% Filtering is configured in the cfg struct wth fields:
%   fs__hz        - Sampling rate of the input signal
%   highpass__hz  - Frequency of highpass cutoff (butter())
%   lineF0__hz    - Fundamental frequency of the line noise
%   lineBw0__hz   - Fundamental frequency line notch filter bandwidth (butter())
%                   Actual bandwidth is adjusted for higher harmonics
%   lineHarmonics - Number of harmonics (include F0) to filter out.
%   lineFiltOrder - Filter order for line-noise.
%   hampelwin__ms - Window for applyign the hampel outlier filter
%   compressSDthresh - Dynamic range compression sd theshold
%   compressMinSD__V - Minimum SD value to use for threshold 
%                      (so that we don't reject real spikes)
%   compressRatio    - Dynamic range compression ratio
%
% Recommended starting values:
%   cfg.highpass__hz   = 3;
%   cfg.lineF0__hz     = 60;
%   cfg.lineBw0__hz    = 0.4;
%   cfg.lineHarmonics  = 7;
%   cfg.lineFiltOrder  = 4;
%   cfg.compressSDthresh = 10;
%   cfg.compressMinSD__V = 0.0001;
%   cfg.compressRatio    = 1/10;
%
% Additional cfg struct fields in output:
%   dfilt.hp   - Highpass butter() filter in dfilt format
%   dfilt.line - Cell array of line noise notch filters. Each cell contains
%                a filter for each harmonic in dfilt format.

cfg.VERSION = 'filter_eeg(), v4.0, 2021.3.26';
cfg.README = getREADME();

% Perform filter in FFT space:
% 0. Hampel filter and compress
% 1. Apply hamming window
% 2. Take FFT
% 3. Apply filters (FFT FIR coefficients)
%     a. Highpass
%        i.    designfilt('highpassfir')
%        ii.   sgolay
%     b. Notches
%        iii.  designfilt('bandstopfir')
% 4. Inverse FFT
% 5. Inverse window

%% Configure filters

nsamp = size(sigin,2);
ffilt = ones(1,nsamp);

cfg.dfilt.hp = [];
if isfield(cfg, 'highpass')
  order = 2*round(cfg.fs__hz/cfg.highpass.cutoff__hz) + 1;
  cfg.dfilt.hp = designfilt('highpassfir', ...
    'FilterOrder',     order, ...
    'CutoffFrequency', cfg.highpass.cutoff__hz, ...
    'SampleRate',      cfg.fs__hz);
  F = fft(cfg.dfilt.hp.Coefficients, nsamp);
  F     = F / max(abs(F));
  ffilt = ffilt .* F;
  clear F;
end


cfg.dfilt.line = {};
if isfield(cfg, 'line')

  cfg.line.stop__hz = sunlab.eeg.find_linenoiseF0( ...
    sigin, cfg.fs__hz, cfg.line.f0__hz*(1:cfg.line.harmonics));
  
    
  for ii = 1:cfg.line.harmonics
    stopF = cfg.line.stop__hz(ii);
    order = 2*round(cfg.fs__hz / (cfg.line.bw0__hz/2)) + 1;
    cfg.dfilt.line{ii} = designfilt('bandstopfir', ...
      'FilterOrder',      order, ...
      'CutoffFrequency1', stopF - cfg.line.bw0__hz/2, ...
      'CutoffFrequency2', stopF + cfg.line.bw0__hz/2, ...
      'SampleRate',       cfg.fs__hz);
    F     = fft(cfg.dfilt.line{ii}.Coefficients, nsamp);
    F     = F / max(abs(F));
    ffilt = ffilt .* F;
    
  end
  clear F;
end

% Make it a zero-phase filter
ffilt = abs(ffilt).^2;

%% Hampel and Compress (suppress noise spikes)
sigout = sigin;

% Apply hampel filter
if isfield(cfg, 'hampelwin__ms')
  hwin = round(cfg.hampelwin__ms/1000*cfg.fs__hz);
  if hwin > 0
    for hh = 1:size(sigout,1)
      sigout(hh,:) = hampel(sigout(hh,:), hwin, 5);
    end
  end
end


% Apply dynamic range compression
if isfield(cfg,'compress')  
  cfg.sigmean = mean(sigout, 2);
  cfg.sigsd   = std(sigout, [], 2);
  cfg.sigsd   = max(cfg.sigsd, cfg.compress.minsd__V);
  zsig    = (sigout - cfg.sigmean) ./ cfg.sigsd;
  sigsign = sign(zsig);
  zsig    = abs(zsig);
  zmask   = zsig > cfg.compress.sdthresh;
  zsig(zmask) = ...
    cfg.compress.ratio * (zsig(zmask) - cfg.compress.sdthresh) + cfg.compress.sdthresh;
  sigout = cfg.sigmean + (zsig .* sigsign) .* cfg.sigsd;
  clear sigsign zsig zmask;
end



%% Apply fft filtering

hwin = hamming(size(sigout,2))';
for cc = 1:size(sigout,1)
  fsig = fft(sigout(cc,:) .* hwin);
  fsig = fsig .* ffilt;
  fsig = ifft(fsig);
  sigout(cc,:) = fsig ./ hwin;  
end


  %% Self-describing cfg structure
  function readme = getREADME()
    readme = struct();
    readme.fs__hz            = 'Sampling rate of the input signal';    
    readme.highpass.cutoff__hz = 'Frequency of highpass cutoff';
    readme.line.f0__hz       = 'Fundamental frequency of the line noise';
    readme.line.bw0__hz      = 'Fundamental frequency line notch filter bandwidth ';
    readme.line.harmonics    = 'Number of harmonics (include F0) to filter out';
    readme.hampewin__ms      = 'Hampel de-spiking filter window';
    readme.compress.sdthresh = 'Std dev threshold above which the signal will be attenuated.';
    readme.compress.minsd__V = 'Minimum attenuation threshold in voltage.';
    readme.compress.ratio    = 'Attenuation scaler';
    readme.dfilt.hp          = 'designfilt(''highpassfir'') filter';
    readme.dfilt.line        = 'Cell array of (designfilt(''bandstopfir'')) line noise notch filters. Each cell contains a filter for each harmonic in dfilt format.';
    readme.sigmean           = 'Mean voltage level of the signal';
    readme.sigsd             = 'Standard deviation level used for attentuation';
  end


end