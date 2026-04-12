function [sigout, cfg] = bandpass_eeg(sigin, cfg)
%% bandpass_eeg.m
%   [sigout, cfg] = bandpass_eeg(sigin, cfg)
% Re-filter sigin EEG into specified signal bands.
% fir1() filter is used with an automatically selected filter order.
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

cfg.VERSION = 'bandpass_eeg(), v2.2, 2021.3.26';
cfg.README = getREADME();
cfg.rippledb = 10;

% fs2 = cfg.fs__hz/2;

BB      = fieldnames(cfg.band__hz);
fir1_   = cell(size(BB));
sigout  = cell(size(BB));
if numel(BB) > 3 && numel(sigin) < 2^25
  parfor bb = 1:numel(BB)
    [sigout{bb}, fir1_{bb}] = filtsig(sigin, cfg.band__hz.(BB{bb}), cfg.fs__hz);
  %   fir1_{bb}.n = 1 / cfg.band__hz.(BB{bb})(1) * cfg.fs__hz;
  %   fir1_{bb}.n = 2*floor(fir1_{bb}.n/sqrt(2));
  %   [fir1_{bb}.b, fir1_{bb}.a] = ...
  %       fir1(fir1_{bb}.n,cfg.band__hz.(BB{bb})/fs2);
  %   sigout{bb} = sigin;
  %   for ii = 1:size(sigin,1)
  %     sigout{bb}(ii,:) = filtfilt(fir1_{bb}.b, fir1_{bb}.a, double(sigin(ii,:)));
  %     if isnan(sigout{bb}(ii,1))
  %       warning('bandpass_eeg:: Problem applying filter. Try lowering the filter order or increase the bandpass range.');
  %     end
  %   end
  end  
else
  for bb = 1:numel(BB)
    [sigout{bb}, fir1_{bb}] = filtsig(sigin, cfg.band__hz.(BB{bb}), cfg.fs__hz);
  end
end  
cfg.fir1 = cell2struct(fir1_,  BB);
sigout   = cell2struct(sigout, BB);
sigout.base = sigin;

  %% Self-describing cfg structure
  function readme = getREADME()
    readme = struct();
    readme.band__hz   = 'Subtruct specifying the bandpass frequency range for each output EEG band';
    readme.fir1.a     = 'Feedback filter coefficients';
    readme.fir1.b     = 'Feedforward filter coefficients';
    readme.fir1.n     = 'Automatically assigned filter order';
  end

end

function [sigo, fcfg] = filtsig(sigin, fband, fs)
  minn   = round(0.05 * fs); % FIXME: magic number here
  fcfg.n = fs / fband(1);
  fcfg.n = max(minn,2*floor(fcfg.n)); 
  [fcfg.b, fcfg.a] = ...
      fir1(fcfg.n,fband/(fs/2));
  sigo = sigin;
  for ii = 1:size(sigin,1)
    sigo(ii,:) = filtfilt(fcfg.b, fcfg.a, double(sigin(ii,:)));
    if isnan(sigo(ii,1))
      warning('bandpass_eeg:: Problem applying filter. Try lowering the filter order or increase the bandpass range.');
    end
  end
end