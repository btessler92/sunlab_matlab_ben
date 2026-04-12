function [hfopower, cfg] = compute_HFOeegpower(eeg, hfo, cfg)
% compute_HFOeegpower.m
%   [pow, cfg] = compute_HFOeegpower(eeg, hfo, cfg)
% Computes a moving average power on for HFO segment only. Valid HFO
% segments of the eeg signal are extracted from hfo struct (detect_HFO()).
%
% Field of the configuration cfg struct:
%   fs__hz - Sampling frequency of the data
%   window__sec - Moving average window in seconds

cfg.VERSION = 'compute_HFOeegpower(), v1.0, 2020.10.16';
cfg.README  = get_CFG_README();
cfg.navg = round(cfg.window__sec * cfg.fs__hz);

hfopower = struct();
hfopower.README = get_HFO_README();

ridx = arrayfun(@(x,y) x:y, hfo.segments.starti, hfo.segments.endi, 'UniformOutput', false);
ridx = cat(2, ridx{:});
hfopower.allseg = zeros(size(eeg), 'like', eeg);
hfopower.allseg(:,ridx) = eeg(:,ridx);
hfopower.allseg = sunlab.eeg.movpower(hfopower.allseg, cfg.navg);

if ismember('overlap',hfo.segments.Properties.VariableNames)
  isolate_starti = hfo.segments.starti(~hfo.segments.overlap);
  isolate_endi   = hfo.segments.endi(~hfo.segments.overlap);
  ridx = arrayfun(@(x,y) x:y, isolate_starti, isolate_endi, 'UniformOutput', false);
  ridx = cat(2, ridx{:});
  hfopower.isolate = zeros(size(eeg), 'like', eeg);
  hfopower.isolate(:,ridx) = eeg(:,ridx);
  hfopower.isolate = sunlab.eeg.movpower(hfopower.isolate, cfg.navg);
end

  function readme = get_CFG_README()
    readme = struct();
    readme.fs__hz      = 'Sampling frequency of the data';
    readme.window__sec = 'Moving average window in seconds';
    readme.navg        = 'Number of samples for the moving average windows';
  end

  function readme = get_HFO_README()
    readme = struct();
    readme.allseg  = 'Power of all valid HFO segments';
    readme.isolate = 'Power of non-overlapping HFO segments only';
  end

end