function [S, cfg] = getEEGSpectroMulti(eeg, fs, cfg_)
% getEEGSpectroMulti Compute a merged multichannel spectrogram.
%
% Input eeg is channel x sample. The output matches getEEGSpectro fields
% but merges multichannel power in one pass.

  cfg = struct( ...
    'spwin__s', 1/3, ...
    'spovl__pc', 75, ...
    'movwin__s', 1, ...
    'toffset__s', 0, ...
    'backend', "stft_multichannel_meanpower", ...
    'target_fs', [], ...
    'merge_mode', "meanpower");

  if exist('cfg_', 'var')
    cfields = fieldnames(cfg_);
    for ii = 1:numel(cfields)
      cfg.(cfields{ii}) = cfg_.(cfields{ii});
    end
  end

  backend = string(cfg.backend);
  merge_mode = string(cfg.merge_mode);
  eeg = double(eeg);
  if isempty(eeg)
    S = [];
    return;
  end

  [eeg, fs] = maybeResampleMulti(eeg, fs, cfg);
  x = eeg.';

  spWin = max(8, round(cfg.spwin__s * fs));
  spFFT = 2^ceil(log2(spWin));
  spWinOv1 = round(spWin * cfg.spovl__pc/100);

  switch backend
    case {"stft_multichannel_meanpower", "stft_multichannel_meanpower_overview"}
      win = hamming(spWin, 'periodic');
      [X, F, T] = stft(x, fs, ...
        'Window', win, ...
        'OverlapLength', spWinOv1, ...
        'FFTLength', spFFT, ...
        'FrequencyRange', 'onesided');
      P = abs(X).^2;
      switch merge_mode
        case "meanpower"
          P = mean(P, 3, 'omitnan');
        case "maxpower"
          P = max(P, [], 3);
        otherwise
          error('sunlab:eeg:getEEGSpectroMulti:UnknownMergeMode', ...
            'Unsupported multichannel merge mode: %s', merge_mode);
      end
    otherwise
      error('sunlab:eeg:getEEGSpectroMulti:UnknownBackend', ...
        'Unsupported multichannel backend: %s', backend);
  end

  S = struct();
  S.spectroF = F;
  S.spectroT = T + cfg.toffset__s;
  S.spectroP = 10*log10(P + eps('single'));
end

function [eeg, fs] = maybeResampleMulti(eeg, fs, cfg)
  if ~isfield(cfg, 'target_fs') || isempty(cfg.target_fs) || ~isfinite(cfg.target_fs)
    return;
  end

  target_fs = double(cfg.target_fs);
  if target_fs <= 0 || fs <= target_fs
    return;
  end

  [p, q] = rat(target_fs / fs, 1e-6);
  eeg = resample(eeg.', p, q).';
  fs = target_fs;
end
