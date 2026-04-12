function [powbands, cfg] = compute_eegpower(eegbands, cfg)
% compute_eegpower.m
%   pow = compute_eegpower(eegbands, cfg)
% Computes a moving average power on each field of the eegbands struct.
%
% Field of the configuration cfg struct:
%   fs__hz      - Sampling frequency of the data
%   window__sec - Moving average window in seconds
%   normalized  - True to normalize power by SD

cfg.VERSION = 'compute_eegpower(), v2.0, 2020.10.29';
cfg.README = getREADME();

hampel_samples = round(cfg.hampelwin__ms / 1000 * cfg.fs__hz);

cfg.navg = round(cfg.window__sec * cfg.fs__hz);
FF = fieldnames(eegbands);
for ff = 1:numel(FF)
  if cfg.normalized
    cfg.normbase.(FF{ff}) = std(eegbands.(FF{ff}), [], 2);
  else
    cfg.normbase.(FF{ff}) = 1;
  end  
  eeg = eegbands.(FF{ff})/cfg.normbase.(FF{ff});
  if hampel_samples
    eeg = hampel(eeg, hampel_samples);
  end
%   powbands.(FF{ff}) = smooth(eeg.^2, cfg.navg, 'lowess');
  powbands.(FF{ff}) = sunlab.eeg.movpower(eeg, cfg.navg);
end

  function readme = getREADME()
    readme = struct();
    readme.fs__hz      = 'Sampling frequency of the data';
    readme.window__sec = 'Moving average window in seconds';
    readme.normalized  = 'Normalize power by SD of the EEG';
    readme.navg        = 'Number of samples for the moving average windows';
    readme.normbase    = 'Denominator of normalization (SD or 1)';
  end

end