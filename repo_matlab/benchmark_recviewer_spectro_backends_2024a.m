function results = benchmark_recviewer_spectro_backends_2024a(reps)
% Benchmark RecViewer-style spectrogram backends on the local 016A sample.

  if nargin < 1
    reps = 1;
  end

  repo_root = configure_headless_2024a();
  matfile_path = get_default_local_016A_matfile_2024a(repo_root);
  expdat = sunlab.szdb.SunLabExcelDb4.loadExperiment(matfile_path);

  sfields = fieldnames(expdat.streams);
  eegid = sfields(startsWith(sfields, 'EEG'));
  assert(~isempty(eegid), 'No EEG stream found in %s', matfile_path);
  eegid = eegid{1};

  rqdata = startsWith(sfields, {'Raw','EEG','GC','RC','IG','IR','Wav','Lux'});
  expdat = sunlab.tdt.getstreamdata(expdat, sfields(rqdata));

  eeg = double(expdat.streams.(eegid).data);
  fs = double(expdat.streams.(eegid).fs);
  cfg = get_recviewer_cfg(expdat.time_ranges(1));

  runners = { ...
    struct('name', "current_loop_spectrogram", ...
      'fn', @() run_current_loop_pipeline(eeg, fs, cfg)); ...
    struct('name', "vectorized_stft_meanpower", ...
      'fn', @() run_multichannel_pipeline(eeg, fs, cfg, "stft_multichannel_meanpower", [])); ...
    struct('name', "vectorized_stft_meanpower_overview_512", ...
      'fn', @() run_multichannel_pipeline(eeg, fs, cfg, "stft_multichannel_meanpower_overview", 512)); ...
    struct('name', "merged_signal_stft_overview_512", ...
      'fn', @() run_merged_signal_pipeline(eeg, fs, cfg, "stft", 512)); ...
    struct('name', "merged_signal_manual_fft_gpu_overview_512", ...
      'fn', @() run_gpu_pipeline(eeg, fs, cfg, 512)) ...
    };

  times = nan(reps, numel(runners));
  meta = cell(1, numel(runners));

  for rep = 1:reps
    for ii = 1:numel(runners)
      t0 = tic;
      try
        S = runners{ii}.fn();
        times(rep, ii) = toc(t0);
        meta{ii} = summarize_spectro(S);
      catch err
        times(rep, ii) = nan;
        meta{ii} = struct('error', string(err.message));
      end
    end
  end

  variant_names = strings(1, numel(runners));
  for ii = 1:numel(runners)
    variant_names(ii) = runners{ii}.name;
  end

  results = struct();
  results.reps = reps;
  results.matfile_path = string(matfile_path);
  results.n_chan = size(eeg, 1);
  results.n_samples = size(eeg, 2);
  results.fs = fs;
  results.duration_sec = size(eeg, 2) / fs;
  results.variant_names = variant_names;
  results.times_sec = times;
  results.meta = meta;
  results.mean_sec = mean(times, 1, 'omitnan');

  print_results(results);
end

function cfg = get_recviewer_cfg(toffset)
  cfg = struct( ...
    'spwin__s', 2/3, ...
    'spovl__pc', 0, ...
    'movwin__s', 1, ...
    'getnew', false, ...
    'chan', 0, ...
    'merged', true, ...
    'maxfreq', 250, ...
    'wfilt2', [3 2], ...
    'toffset__s', double(toffset));
end

function spectro = run_current_loop_pipeline(eeg, fs, cfg)
  nChan = size(eeg, 1);
  sbase = cell(1, nChan);
  for cc = 1:nChan
    sbase{cc} = sunlab.eeg.getEEGSpectro(eeg(cc, :), fs, cfg);
    sbase{cc} = crop_and_cast(sbase{cc}, cfg);
  end

  spectro = sbase{1};
  FF = fieldnames(spectro);
  for ff = 1:numel(FF)
    for cc = 2:nChan
      spectro.(FF{ff}) = spectro.(FF{ff}) + sbase{cc}.(FF{ff});
    end
    spectro.(FF{ff}) = spectro.(FF{ff}) / nChan;
  end

  spectro = normalize_and_filter(spectro, cfg);
end

function spectro = run_multichannel_pipeline(eeg, fs, cfg, backend, target_fs)
  cfg.backend = backend;
  cfg.merge_mode = "meanpower";
  if ~isempty(target_fs)
    cfg.target_fs = target_fs;
  end
  spectro = sunlab.eeg.getEEGSpectroMulti(eeg, fs, cfg);
  spectro = crop_and_cast(spectro, cfg);
  spectro = normalize_and_filter(spectro, cfg);
end

function spectro = run_merged_signal_pipeline(eeg, fs, cfg, backend, target_fs)
  merged = mean(eeg, 1, 'omitnan');
  cfg.backend = backend;
  if ~isempty(target_fs)
    cfg.target_fs = target_fs;
  end
  spectro = sunlab.eeg.getEEGSpectro(merged, fs, cfg);
  spectro = crop_and_cast(spectro, cfg);
  spectro = normalize_and_filter(spectro, cfg);
end

function spectro = run_gpu_pipeline(eeg, fs, cfg, target_fs)
  assert(gpuDeviceCount("available") > 0, 'GPU backend skipped: no GPU available.');
  merged = mean(eeg, 1, 'omitnan');
  cfg.backend = "manual_fft_gpu";
  cfg.target_fs = target_fs;
  cfg.usegpu = true;
  spectro = sunlab.eeg.getEEGSpectro(merged, fs, cfg);
  spectro = crop_and_cast(spectro, cfg);
  spectro = normalize_and_filter(spectro, cfg);
end

function spectro = crop_and_cast(spectro, cfg)
  if isfield(cfg, 'maxfreq')
    fmask = spectro.spectroF <= cfg.maxfreq;
    spectro.spectroF = spectro.spectroF(fmask);
    spectro.spectroP = spectro.spectroP(fmask, :);
  end
  spectroT = spectro.spectroT;
  spectro = structfun(@single, spectro, 'UniformOutput', false);
  spectro.spectroT = spectroT;
end

function spectro = normalize_and_filter(spectro, cfg)
  spectro.spectroP = spectro.spectroP - mean(spectro.spectroP, 2);
  if isfield(cfg, 'wfilt2') && ~isempty(cfg.wfilt2)
    spectro.spectroP = wiener2(spectro.spectroP, cfg.wfilt2);
  end
end

function meta = summarize_spectro(S)
  meta = struct();
  meta.n_freq = size(S.spectroP, 1);
  meta.n_time = size(S.spectroP, 2);
  meta.freq_max = double(max(S.spectroF));
  meta.time_span_sec = double(S.spectroT(end) - S.spectroT(1));
end

function print_results(results)
  fprintf('RecViewer spectrogram backend benchmark target: %s\n', results.matfile_path);
  fprintf('Channels: %d | Samples: %d | fs: %.3f Hz | Duration: %.1f s\n', ...
    results.n_chan, results.n_samples, results.fs, results.duration_sec);
  fprintf('Repetitions: %d\n\n', results.reps);

  fprintf('%-40s %10s %10s\n', 'Variant', 'mean(s)', 'speedup');
  fprintf('%s\n', repmat('-', 1, 66));
  base = results.mean_sec(1);
  for ii = 1:numel(results.variant_names)
    t = results.mean_sec(ii);
    speedup = base / t;
    if isnan(t)
      fprintf('%-40s %10s %10s\n', results.variant_names(ii), 'n/a', 'n/a');
    else
      fprintf('%-40s %10.3f %10.2fx\n', results.variant_names(ii), t, speedup);
    end
  end

  fprintf('\nVariant details:\n');
  for ii = 1:numel(results.variant_names)
    meta = results.meta{ii};
    if isfield(meta, 'error')
      fprintf('- %s: %s\n', results.variant_names(ii), meta.error);
    else
      fprintf('- %s: %d freq bins x %d time bins, max freq %.1f Hz, span %.1f s\n', ...
        results.variant_names(ii), meta.n_freq, meta.n_time, meta.freq_max, meta.time_span_sec);
    end
  end
end
