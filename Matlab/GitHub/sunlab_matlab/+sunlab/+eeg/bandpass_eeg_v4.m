function [sigout, cfg] = bandpass_eeg(sigin, cfg)
%% bandpass_eeg.m
%   [sigout, cfg] = bandpass_eeg(sigin, cfg)
% Re-filter sigin EEG into specified signal bands.
% Gaussian filter (gausswin()) is used.
%
% Filtering is configured in the cfg struct wth fields:
%   band__hz.bname - Subtruct specifying the bandpass frequency range for each
%                   output EEG band. Corresponding filtered band is labelled
%                   by bname in sigout.
%
% Recommended starting values:
%   cfg.band__hz.theta   = 8;
%   cfg.band__hz.beta    = [12  40];
%   cfg.band__hz.ripple  = [80  200];
%   cfg.band__hz.fastrip = [250 500];

cfg.VERSION = 'bandpass_eeg(), v4.0, 2021.3.25';
cfg.README = getREADME();

%% FFT filter
%   0. Generate filter windows
%   1. Hamming window
%   2. Take FFT
%   3. Apply filters
%   4. Inverse FFT
%   5. Inverse Hamming

nsamp  = size(sigin,2);
ffilt  = struct();
sigout = struct();
BB     = fieldnames(cfg.band__hz);
for bb = 1:numel(BB)
  [cfg.fgau.(BB{bb}), ffilt.(BB{bb})] = ...
    filtcfg(cfg.band__hz.(BB{bb}), cfg.fs__hz, nsamp);
  sigout.(BB{bb}) = sigin;
end

hwin = hamming(nsamp)';
for cc = 1:size(sigin,1)
  fsig = fft(sigin(cc,:) .* hwin);
  for bb = 1:numel(BB)
    fsig_ = fsig .* ffilt.(BB{bb});
    fsig_ = ifft(fsig_);
    sigout.(BB{bb})(cc,:) = fsig_ ./ hwin;  
  end
end
sigout.base = sigin;



%%
% % % BB      = fieldnames(cfg.band__hz);
% % % fgau_   = cell(size(BB));
% % % sigout  = cell(size(BB));
% % % if numel(BB) > 3 && numel(sigin) > 2^25
% % %   parfor bb = 1:numel(BB)
% % %     [sigout{bb}, fgau_{bb}] = filtsig(sigin, cfg.band__hz.(BB{bb}), cfg.fs__hz);
% % %   end  
% % % else
% % %   for bb = 1:numel(BB)
% % %     [sigout{bb}, fgau_{bb}] = filtsig(sigin, cfg.band__hz.(BB{bb}), cfg.fs__hz);
% % %   end
% % % end  
% % % cfg.fgau = cell2struct(fgau_,  BB);
% % % sigout   = cell2struct(sigout, BB);
% % % sigout.base = sigin;

  %% Self-describing cfg structure
  function readme = getREADME()
    readme = struct();
    readme.band__hz   = 'Subtruct specifying the bandpass frequency range for each output EEG band';
    readme.fir1.a     = 'Feedback filter coefficients';
    readme.fir1.b     = 'Feedforward filter coefficients';
    readme.fir1.n     = 'Automatically assigned filter order';
  end

end

function [fcfg, ffilt] = filtcfg(fband, fs, nsamp)

  order = 2*round(fs/fband(1)) + 1;
  if numel(fband) == 1
    fcfg = designfilt('lowpassfir', ...
      'FilterOrder',     order, ...
      'CutOffFrequency', fband, ...
      'SampleRate',      fs);
  else    
    fcfg = designfilt('bandpassfir', ...
      'FilterOrder',      order, ...
      'CutOffFrequency1', fband(1), ...
      'CutOffFrequency2', fband(2), ...
      'SampleRate',       fs);    
  end

  % FFT of gaussian window
  ffilt = fft(fcfg.Coefficients, nsamp);
  ffilt = ffilt / max(abs(ffilt));
  ffilt = abs(ffilt).^2;  % zero-phase modification
  
end
