function [S, cfg] = getEEGSpectro(eeg, fs, cfg_)
%   spectro = getEEGSpectro(eeg, fs, cfg)
%
% Input:
%   eeg   - eeg signal 
%   fs    - sample rate in hz
%   cfg   - struct with following fields:
%     spwin__s   - segment window size for spectrogram(), in seconds
%     spovl__pc  - fraction of overlap between segments (0-100%)
%     movwin__s  - additional movmean() window to smooth power lines in seconds
%     toffset__s - start time offset in seconds
%
% Output:
%

  % default configuration
  cfg = struct('spwin__s', 1/3, 'spovl__pc', 75, 'movwin__s', 1, 'toffset__s', 0);
  
  % user override
  if exist('cfg_','var')
    cfields = fieldnames(cfg_);
    for ii = 1:numel(cfields)
      cfg.(cfields{ii}) = cfg_.(cfields{ii});
    end
  end

  % calculated values
  spWin    = round(cfg.spwin__s * fs);
  spFFT    = 2^ceil(log2(spWin));
  spWinOv1 = round(spWin * cfg.spovl__pc/100);
  
  S = struct();
  [~,S.spectroF,S.spectroT,S.spectroP] = ...
    spectrogram(double(eeg),spWin,spWinOv1,spFFT,fs,'yaxis'); 
  S.spectroT = S.spectroT + cfg.toffset__s;  
  
  % convert to db
  S.spectroP = 10*log10(S.spectroP+eps);  
  
