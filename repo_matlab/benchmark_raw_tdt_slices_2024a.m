function results = benchmark_raw_tdt_slices_2024a(block_name, slice_minutes)
% Benchmark raw TDT loading and spectrogram backends on multiple slice sizes.

  if nargin < 1 || block_name == ""
    block_name = "016A019B020C022D-260324-174051";
  end
  if nargin < 2 || isempty(slice_minutes)
    slice_minutes = [15 120];
  end

  repo_root = configure_headless_2024a();
  blkdir = fullfile(repo_root, 'RUData', 'KA_expt_RU', char(block_name));
  assert(isfolder(blkdir), 'Block folder not found: %s', blkdir);

  t0 = tic;
  [thead, ~] = sunlab.tdt.tdtsplit(blkdir, Inf);
  header_time = toc(t0);
  block_duration_sec = thead.stopTime - thead.startTime;

  store_names = filter_eeg_raw_store_names(thead);
  assert(~isempty(store_names), 'No Raw*/EEG* stream stores found in %s', blkdir);

  results = struct();
  results.block_name = string(block_name);
  results.block_dir = string(blkdir);
  results.header_time_sec = header_time;
  results.block_duration_sec = block_duration_sec;
  results.slice_minutes = slice_minutes(:)';
  results.slice_results = cell(1, numel(slice_minutes));

  for ii = 1:numel(slice_minutes)
    slice_sec = 60 * slice_minutes(ii);
    time_range = [0; min(block_duration_sec, slice_sec)];
    results.slice_results{ii} = benchmark_one_slice(blkdir, thead, store_names, time_range);
  end

  print_results(results);
end

function result = benchmark_one_slice(blkdir, thead, store_names, time_range)
  t0 = tic;
  [~, tdat] = sunlab.tdt.tdt2mat(blkdir, 'HEADERS', thead, 'STORE', {});
  headers_only_time = toc(t0);

  tdat.tdtheader = thead;
  tdat.info.blockdir = blkdir;
  tdat.time_ranges = double(time_range);
  for ii = 1:numel(store_names)
    tdat.streams.(store_names{ii}).getstreamdata = ...
      sprintf('Deferred load for %s', store_names{ii});
  end

  t0 = tic;
  tdat = sunlab.tdt.getstreamdata(tdat, store_names);
  stream_load_time = toc(t0);

  sfields = fieldnames(tdat.streams);
  eegid = sfields(startsWith(sfields, 'EEG'));
  assert(~isempty(eegid), 'No EEG stream found after raw load for %s', blkdir);
  eegid = eegid{1};
  eeg = double(tdat.streams.(eegid).data);
  fs = double(tdat.streams.(eegid).fs);
  cfg = get_recviewer_cfg(tdat.time_ranges(1));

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

  variant_names = strings(1, numel(runners));
  times = nan(1, numel(runners));
  meta = cell(1, numel(runners));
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

  result = struct();
  result.time_range_sec = double(time_range(:)');
  result.headers_only_time_sec = headers_only_time;
  result.stream_load_time_sec = stream_load_time;
  result.eeg_shape = size(eeg);
  result.fs = fs;
  result.duration_sec = size(eeg, 2) / fs;
  result.variant_names = variant_names;
  result.variant_times_sec = times;
  result.meta = meta;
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

function store_names = filter_eeg_raw_store_names(thead)
  store_names = fieldnames(thead.stores);
  mask = startsWith(store_names, {'Raw','EEG'});
  store_names = store_names(mask);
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

function print_results(results)
  fprintf('Raw TDT slice benchmark target: %s\n', results.block_dir);
  fprintf('Header discovery time: %.3f s\n', results.header_time_sec);
  fprintf('Estimated block duration: %.1f s (%.2f h)\n\n', ...
    results.block_duration_sec, results.block_duration_sec / 3600);

  for ii = 1:numel(results.slice_results)
    slice = results.slice_results{ii};
    fprintf('Slice %d: %.1f min requested | actual %.1f s loaded\n', ...
      ii, results.slice_minutes(ii), slice.duration_sec);
    fprintf('  headers_only: %.3f s\n', slice.headers_only_time_sec);
    fprintf('  eeg_raw_stream_load: %.3f s\n', slice.stream_load_time_sec);
    fprintf('  eeg shape: %d channels x %d samples @ %.3f Hz\n', ...
      slice.eeg_shape(1), slice.eeg_shape(2), slice.fs);
    fprintf('  spectrogram variants:\n');
    base = slice.variant_times_sec(1);
    for jj = 1:numel(slice.variant_names)
      t = slice.variant_times_sec(jj);
      if isnan(t)
        fprintf('    - %s: n/a\n', slice.variant_names(jj));
      else
        fprintf('    - %s: %.3f s (%.2fx)\n', ...
          slice.variant_names(jj), t, base / t);
      end
    end
    fprintf('\n');
  end
end
