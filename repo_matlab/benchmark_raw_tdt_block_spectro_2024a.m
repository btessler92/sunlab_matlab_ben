function results = benchmark_raw_tdt_block_spectro_2024a(block_name, reps)
% Benchmark raw TDT load plus spectrogram backends on a block folder.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2
    reps = 1;
  end

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  stage_names = ["tdtsplit_headers", "tdt2mat_headers_only", "getstreamdata_eeg_raw"];
  stage_times = nan(reps, numel(stage_names));
  backend_results = cell(1, reps);

  for rep = 1:reps
    t0 = tic;
    [thead, tseg] = sunlab.tdt.tdtsplit(blkdir, Inf);
    stage_times(rep, 1) = toc(t0);

    t0 = tic;
    [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
    stage_times(rep, 2) = toc(t0);

    tdat.tdtheader = thead;
    tdat.info.blockdir = blkdir;
    if ~isfield(tdat, 'time_ranges') || isempty(tdat.time_ranges)
      if isequal(tseg, [0 0])
        tdat.time_ranges = [0; Inf];
      else
        tdat.time_ranges = tseg(1, :)';
      end
    end

    store_names = filter_eeg_raw_store_names(thead);
    if isempty(store_names)
      error('No Raw*/EEG* stream stores found in %s', blkdir);
    end

    for ii = 1:numel(store_names)
      tdat.streams.(store_names{ii}).getstreamdata = ...
        sprintf('Deferred load for %s', store_names{ii});
    end

    t0 = tic;
    tdat = sunlab.tdt.getstreamdata(tdat, store_names);
    stage_times(rep, 3) = toc(t0);

    backend_results{rep} = benchmark_loaded_block_spectro(tdat, blkdir);
  end

  results = struct();
  results.reps = reps;
  results.block_name = string(block_name);
  results.block_dir = string(blkdir);
  results.stage_names = stage_names;
  results.stage_times_sec = stage_times;
  results.stage_mean_sec = mean(stage_times, 1, 'omitnan');
  results.backend_results = backend_results;

  print_stage_results(results);
  print_backend_results(results.backend_results{1});
end

function store_names = filter_eeg_raw_store_names(thead)
  store_names = fieldnames(thead.stores);
  mask = startsWith(store_names, {'Raw','EEG'});
  store_names = store_names(mask);
end

function results = benchmark_loaded_block_spectro(tdat, blkdir)
  sfields = fieldnames(tdat.streams);
  eegid = sfields(startsWith(sfields, 'EEG'));
  assert(~isempty(eegid), 'No EEG stream found after raw load for %s', blkdir);
  eegid = eegid{1};

  eeg = double(tdat.streams.(eegid).data);
  fs = double(tdat.streams.(eegid).fs);
  cfg = struct( ...
    'spwin__s', 2/3, ...
    'spovl__pc', 0, ...
    'movwin__s', 1, ...
    'getnew', false, ...
    'chan', 0, ...
    'merged', true, ...
    'maxfreq', 250, ...
    'wfilt2', [3 2], ...
    'toffset__s', double(tdat.time_ranges(1)));

  runners = { ...
    struct('name', "current_loop_spectrogram", ...
      'fn', @() run_current_loop_pipeline(eeg, fs, cfg)); ...
    struct('name', "vectorized_stft_meanpower", ...
      'fn', @() run_multichannel_pipeline(eeg, fs, cfg, "stft_multichannel_meanpower", [])); ...
    struct('name', "vectorized_stft_meanpower_overview_512", ...
      'fn', @() run_multichannel_pipeline(eeg, fs, cfg, "stft_multichannel_meanpower_overview", 512)); ...
    struct('name', "merged_signal_stft_overview_512", ...
      'fn', @() run_merged_signal_pipeline(eeg, fs, cfg, "stft", 512)) ...
    };

  times = nan(1, numel(runners));
  meta = cell(1, numel(runners));
  variant_names = strings(1, numel(runners));

  for ii = 1:numel(runners)
    variant_names(ii) = runners{ii}.name;
    t0 = tic;
    try
      S = runners{ii}.fn();
      times(ii) = toc(t0);
      meta{ii} = summarize_spectro(S);
    catch err
      times(ii) = nan;
      meta{ii} = struct('error', string(err.message));
    end
  end

  results = struct();
  results.variant_names = variant_names;
  results.times_sec = times;
  results.mean_sec = times;
  results.meta = meta;
  results.n_chan = size(eeg, 1);
  results.n_samples = size(eeg, 2);
  results.fs = fs;
  results.duration_sec = size(eeg, 2) / fs;
  results.time_range = tdat.time_ranges;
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

function print_stage_results(results)
  fprintf('Raw TDT block benchmark target: %s\n', results.block_dir);
  fprintf('%-24s %10s\n', 'Stage', 'mean(s)');
  fprintf('%s\n', repmat('-', 1, 38));
  for ii = 1:numel(results.stage_names)
    fprintf('%-24s %10.3f\n', results.stage_names(ii), results.stage_mean_sec(ii));
  end
  fprintf('%s\n', repmat('-', 1, 38));
  fprintf('%-24s %10.3f\n\n', 'total_pre_spectro', sum(results.stage_mean_sec, 'omitnan'));
end

function print_backend_results(results)
  fprintf('Loaded EEG shape: %d channels x %d samples | fs %.3f Hz | duration %.1f s\n', ...
    results.n_chan, results.n_samples, results.fs, results.duration_sec);
  fprintf('%-40s %10s %10s\n', 'Variant', 'time(s)', 'speedup');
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
end
