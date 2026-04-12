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

cfg.VERSION = 'bandpass_eeg(), v3.0, 2021.3.2';
cfg.README = getREADME();
% cfg.rippledb = 10;

% fs2 = cfg.fs__hz/2;

BB      = fieldnames(cfg.band__hz);
fgau_   = cell(size(BB));
sigout  = cell(size(BB));
if numel(BB) > 3 && numel(sigin) > 2^25
  parfor bb = 1:numel(BB)
    [sigout{bb}, fgau_{bb}] = filtsig(sigin, cfg.band__hz.(BB{bb}), cfg.fs__hz);
  end  
else
  for bb = 1:numel(BB)
    [sigout{bb}, fgau_{bb}] = filtsig(sigin, cfg.band__hz.(BB{bb}), cfg.fs__hz);
  end
end  
cfg.fgau = cell2struct(fgau_,  BB);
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
  fcfg.sd    = fs ./ (2*pi*fband);
  fcfg.L     = 2*round(8*fcfg.sd) + 1;
  fcfg.L     = max(fcfg.L);
  fcfg.alpha = (fcfg.L-1)./(2*fcfg.sd);
  fcfg.gwin1 = gausswin(fcfg.L, fcfg.alpha(1));
  fcfg.gwin1 = fcfg.gwin1 / sum(fcfg.gwin1);
  if numel(fcfg.alpha) > 1
    fcfg.gwin2 = gausswin(fcfg.L, fcfg.alpha(2));
    fcfg.gwin2 = fcfg.gwin2 / sum(fcfg.gwin2);
  else
    fcfg.gwin2 = 0;
  end
  sigo = sigin;
  for ii = 1:size(sigin,1)
    if numel(fcfg.alpha) > 1
      sigo(ii,:) = filtfilt(fcfg.gwin1, 1, double(sigin(ii,:)));
      sigo(ii,:) = sigin(ii,:) - sigo(ii,:);
      sigo(ii,:) = filtfilt(fcfg.gwin2, 1, double(sigo(ii,:)));
    else
      sigo(ii,:) = filtfilt(fcfg.gwin1, 1, double(sigin(ii,:)));
    end
  end
end