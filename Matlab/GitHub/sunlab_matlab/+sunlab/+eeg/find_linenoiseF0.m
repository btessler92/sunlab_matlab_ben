function [F0__hz, power, ff__hz] = find_linenoiseF0(eeg, fs__hz, startF__hz)
%% find_linenoiseF0.m
%   [F0__hz, power, ff__hz] = find_linenoiseF0(eeg, fs__hz, startF__hz)
% Examines the power of the [ch x time] eeg signal (sampled at fs__hz) around
% startF__hz to find the exact line noise frequency F0__hz.
%
% Returns also the power spectrum estimate (pwelch) and corresponding
% frequnecy axis (ff__hz).

power = cell(size(eeg,1),1);
for ii = 1:size(eeg,1)
  [power{ii}, ff__hz] = pwelch(double(eeg(ii,:)), 2^16, [], [], fs__hz);
  power{ii} = power{ii}(:)';
end
power = cat(1, power{:});
power = mean(power,1);

F0__hz = startF__hz;
for ii = 1:numel(startF__hz)

  % FIXME: magic 3
  fmask = ff__hz > startF__hz(ii)-3 & ff__hz < startF__hz(ii)+3;
  [~, idx] = max(power(fmask));

  ffm = ff__hz(fmask);
  F0__hz(ii) = ffm(idx);
  
end


end