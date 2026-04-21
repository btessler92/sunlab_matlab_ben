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

  cfg = struct( ...
    'spwin__s', 1/3, ...
    'spovl__pc', 75, ...
    'movwin__s', 1, ...
    'toffset__s', 0, ...
    'backend', "spectrogram", ...
    'target_fs', [], ...
    'usegpu', false);

  if exist('cfg_', 'var')
    cfields = fieldnames(cfg_);
    for ii = 1:numel(cfields)
      cfg.(cfields{ii}) = cfg_.(cfields{ii});
    end
  end

  backend = string(cfg.backend);
  [eeg, fs] = maybeResample(eeg, fs, cfg);
  eeg = double(eeg(:));

  spWin = max(8, round(cfg.spwin__s * fs));
  spFFT = 2^ceil(log2(spWin));
  spWinOv1 = round(spWin * cfg.spovl__pc/100);

  switch backend
    case "spectrogram"
      [F, T, P] = computeSpectrogramBuiltin(eeg, fs, spWin, spWinOv1, spFFT);
    case "stft"
      [F, T, P] = computeSpectrogramStft(eeg, fs, spWin, spWinOv1, spFFT);
    case {"manual_fft", "manual_fft_gpu"}
      usegpu = backend == "manual_fft_gpu" || logical(cfg.usegpu);
      [F, T, P] = computeSpectrogramManualFFT(eeg, fs, spWin, spWinOv1, spFFT, usegpu);
    otherwise
      error('sunlab:eeg:getEEGSpectro:UnknownBackend', ...
        'Unsupported spectrogram backend: %s', backend);
  end

  S = struct();
  S.spectroF = F;
  S.spectroT = T + cfg.toffset__s;
  S.spectroP = 10*log10(P + eps('single'));
end

function [eeg, fs] = maybeResample(eeg, fs, cfg)
  if ~isfield(cfg, 'target_fs') || isempty(cfg.target_fs) || ~isfinite(cfg.target_fs)
    return;
  end

  target_fs = double(cfg.target_fs);
  if target_fs <= 0 || fs <= target_fs
    return;
  end

  [p, q] = rat(target_fs / fs, 1e-6);
  eeg = resample(double(eeg(:)), p, q);
  fs = target_fs;
end

function [F, T, P] = computeSpectrogramBuiltin(eeg, fs, spWin, spWinOv1, spFFT)
  [~, F, T, P] = spectrogram(eeg, spWin, spWinOv1, spFFT, fs, 'yaxis');
end

function [F, T, P] = computeSpectrogramStft(eeg, fs, spWin, spWinOv1, spFFT)
  win = hamming(spWin, 'periodic');
  [S, F, T] = stft(eeg, fs, ...
    'Window', win, ...
    'OverlapLength', spWinOv1, ...
    'FFTLength', spFFT, ...
    'FrequencyRange', 'onesided');
  P = abs(S).^2;
end

function [F, T, P] = computeSpectrogramManualFFT(eeg, fs, spWin, spWinOv1, spFFT, usegpu)
  step = max(1, spWin - spWinOv1);
  if numel(eeg) < spWin
    eeg(end+1:spWin, 1) = 0;
  end

  starts = 1:step:(numel(eeg) - spWin + 1);
  nFrame = numel(starts);
  idx = starts + (0:(spWin - 1))';
  frames = eeg(idx);
  frames = reshape(frames, spWin, nFrame);
  frames = frames .* hamming(spWin, 'periodic');

  if usegpu
    assert(gpuDeviceCount("available") > 0, ...
      'No supported GPU is available for manual_fft_gpu backend.');
    frames = gpuArray(frames);
  end

  X = fft(frames, spFFT, 1);
  X = X(1:(floor(spFFT / 2) + 1), :);
  P = abs(X).^2;

  if isa(P, 'gpuArray')
    P = gather(P);
  end

  F = (0:(floor(spFFT / 2)))' * (fs / spFFT);
  T = ((starts - 1) + (spWin / 2)) / fs;
end
