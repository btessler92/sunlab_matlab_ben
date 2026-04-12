function pow = movpower(eeg, navg)
% movpower.m
%   pow = movpower(eeg, navg)
% Computes the signal power with a moving average of navg samples.

pow = movmean(eeg.^2, navg, 2);

end