function [hfopower, cfg] = compute_HFOeegpower_multichan(eeg, hfo, cfg)
% compute_HFOeegpower_multichan.m
%   [pow, cfg] = compute_HFOeegpower_multichan(eeg, hfo, cfg)
% Computes a moving average power on for HFO segment only. Valid HFO
% segments of the eeg signal are extracted from hfo struct (detect_HFO()).
%
% Field of the configuration cfg struct:
%   fs__hz - Sampling frequency of the data
%   window__sec - Moving average window in seconds

hfopower_ = {};
for ii = 1:size(eeg,1)
  hfopower_{ii} = sunlab.eeg.compute_HFOeegpower(eeg(ii,:), hfo{ii}, cfg);
end

if ~isempty(hfopower_)
  hfopower = hfopower_{1};
  hfopower.allseg  = cat(1, hfopower_{:}.allseg);
  if isfield(hfopower_{1},'isolate')
    hfopower.isolate = cat(1, hfopower_{:}.isolate);
  end
else
  hfopower = [];
end
